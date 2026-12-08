import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../legal/app_info.dart';

class UpdateAsset {
  final String name;
  final String url;
  final int size;
  const UpdateAsset({required this.name, required this.url, this.size = 0});
}

class AppRelease {
  final String version;
  final String tag;
  final String notes;
  final String pageUrl;
  final List<UpdateAsset> assets;

  const AppRelease({
    required this.version,
    required this.tag,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  bool get isNewer => compareVersions(version, AppInfo.version) > 0;

  /// 根据机型 ABI 选安装包；找不到时退回通用版或第一个 APK。
  UpdateAsset? assetForAbi(String abi) {
    if (assets.isEmpty) return null;
    final lowerAbi = abi.toLowerCase();
    final preferArm64 = lowerAbi.contains('arm64') || lowerAbi.contains('aarch64');
    for (final a in assets) {
      final n = a.name.toLowerCase();
      if (preferArm64 && (n.contains('arm64') || n.contains('aarch64'))) return a;
      if (!preferArm64 && n.contains('universal')) return a;
    }
    for (final a in assets) {
      if (!a.name.toLowerCase().contains('arm64') &&
          !a.name.toLowerCase().contains('aarch64')) {
        return a;
      }
    }
    return assets.first;
  }
}

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);
  @override
  String toString() => message;
}

/// GitHub Release 更新检查。
///
/// 主通道：GitHub Releases API（releases/latest）。
/// 兜底：GitHub Pages 上的 version.json，适合 API 被限流/不可达时。
class UpdateService {
  static const _httpTimeout = Duration(seconds: 12);
  static const _native = MethodChannel('henau/native');

  final http.Client _client;
  UpdateService([http.Client? client]) : _client = client ?? http.Client();

  static Map<String, String> get _headers => {
        'Accept': 'application/json',
        'User-Agent': 'maqueer-app',
      };

  Future<String> deviceAbi() async {
    try {
      return await _native.invokeMethod<String>('abi') ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<AppRelease> check() async {
    final errors = <Object>[];
    // 国内优先：Gitee Releases（下载也走 Gitee，速度快）
    try {
      final release = await _fromGiteeApi();
      if (release != null) return release;
    } catch (e) {
      errors.add(e);
    }
    // 备用：GitHub Releases API
    try {
      final release = await _fromGithubApi();
      if (release != null) return release;
    } catch (e) {
      errors.add(e);
    }
    // 兜底：静态 version.json
    final release = await _fromManifest();
    if (release != null) return release;
    if (errors.isNotEmpty && errors.first is UpdateException) {
      throw errors.first as UpdateException;
    }
    throw const UpdateException('检查更新失败，请检查网络后重试');
  }

  Future<AppRelease?> _fromGiteeApi() async {
    final res = await _client
        .get(Uri.parse(AppInfo.giteeApiUrl), headers: _headers)
        .timeout(_httpTimeout);
    if (res.statusCode == 404) {
      throw const UpdateException('Gitee 还没有发布任何版本');
    }
    if (res.statusCode != 200) {
      throw UpdateException('Gitee 更新服务暂时不可用（HTTP ${res.statusCode}）');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = (json['tag_name'] ?? '').toString();
    if (tag.isEmpty) throw const UpdateException('Gitee 更新信息格式异常');
    final assets = <UpdateAsset>[];
    for (final raw in (json['assets'] as List?) ?? const []) {
      final a = (raw as Map).cast<String, dynamic>();
      final name = (a['name'] ?? '').toString();
      final url = (a['browser_download_url'] ??
              a['download_url'] ??
              a['url'] ??
              '')
          .toString();
      if (name.isEmpty || url.isEmpty) continue;
      assets.add(UpdateAsset(
        name: name,
        url: url,
        size: (a['size'] as num?)?.toInt() ?? 0,
      ));
    }
    return AppRelease(
      version: normalizeVersion(tag),
      tag: tag,
      notes: (json['body'] ?? '').toString(),
      pageUrl: AppInfo.giteePageUrl,
      assets: assets,
    );
  }

  Future<AppRelease?> _fromGithubApi() async {
    final res = await _client
        .get(Uri.parse(AppInfo.updateApiUrl), headers: _headers)
        .timeout(_httpTimeout);
    if (res.statusCode == 404) {
      throw const UpdateException('还没有发布任何版本');
    }
    if (res.statusCode != 200) {
      throw UpdateException('更新服务暂时不可用（HTTP ${res.statusCode}）');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = (json['tag_name'] ?? '').toString();
    if (tag.isEmpty) throw const UpdateException('更新信息格式异常');
    final assets = <UpdateAsset>[];
    for (final raw in (json['assets'] as List?) ?? const []) {
      final a = (raw as Map).cast<String, dynamic>();
      final name = (a['name'] ?? '').toString();
      final url = (a['browser_download_url'] ?? '').toString();
      if (name.isEmpty || url.isEmpty) continue;
      assets.add(UpdateAsset(name: name, url: url, size: (a['size'] as num?)?.toInt() ?? 0));
    }
    return AppRelease(
      version: normalizeVersion(tag),
      tag: tag,
      notes: (json['body'] ?? '').toString(),
      pageUrl: (json['html_url'] ?? AppInfo.updatePageUrl).toString(),
      assets: assets,
    );
  }

  Future<AppRelease?> _fromManifest() async {
    try {
      final res = await _client
          .get(Uri.parse(AppInfo.updateManifestUrl))
          .timeout(_httpTimeout);
      if (res.statusCode != 200) return null;
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final version = normalizeVersion((json['version'] ?? '').toString());
      if (version.isEmpty) return null;
      final assets = <UpdateAsset>[];
      final map = (json['assets'] as Map?)?.cast<String, dynamic>();
      if (map != null) {
        for (final entry in map.entries) {
          final raw = entry.value;
          String url = '';
          int size = 0;
          if (raw is String) {
            url = raw;
          } else if (raw is Map) {
            url = (raw['url'] ?? '').toString();
            size = (raw['size'] as num?)?.toInt() ?? 0;
          }
          if (url.isEmpty) continue;
          assets.add(UpdateAsset(name: '${entry.key}.apk', url: url, size: size));
        }
      }
      if (assets.isEmpty && (json['url'] ?? '').toString().isNotEmpty) {
        assets.add(UpdateAsset(name: 'universal.apk', url: json['url'].toString()));
      }
      return AppRelease(
        version: version,
        tag: 'v$version',
        notes: (json['notes'] ?? '').toString(),
        pageUrl: (json['page_url'] ?? AppInfo.updatePageUrl).toString(),
        assets: assets,
      );
    } catch (_) {
      return null;
    }
  }
}

String normalizeVersion(String raw) {
  var v = raw.trim();
  if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1);
  final m = RegExp(r'^\d+(\.\d+)*').firstMatch(v);
  return m?.group(0) ?? v;
}

/// 比较 a、b 两个版本号：a>b 返回 1，相等 0，小于 -1。
int compareVersions(String a, String b) {
  List<int> parts(String s) => normalizeVersion(s)
      .split('.')
      .map((e) => int.tryParse(RegExp(r'^\d+').firstMatch(e)?.group(0) ?? '0') ?? 0)
      .toList();
  final x = parts(a);
  final y = parts(b);
  final n = x.length > y.length ? x.length : y.length;
  for (var i = 0; i < n; i++) {
    final xi = i < x.length ? x[i] : 0;
    final yi = i < y.length ? y[i] : 0;
    if (xi != yi) return xi > yi ? 1 : -1;
  }
  return 0;
}
