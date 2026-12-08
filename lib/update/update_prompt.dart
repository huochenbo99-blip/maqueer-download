import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/storage.dart';
import '../legal/app_info.dart';
import 'update_service.dart';

const _autoCheckInterval = Duration(hours: 24);

/// 手动检查更新：有新版弹更新框，无新版给提示。
Future<void> checkUpdateManually(BuildContext context) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)),
          SizedBox(width: 16),
          Expanded(child: Text('正在检查更新…')),
        ],
      ),
    ),
  );
  AppRelease? release;
  String? error;
  try {
    release = await UpdateService().check();
  } catch (e) {
    error = e.toString();
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  await AppStorage.setUpdateLastCheck(DateTime.now().millisecondsSinceEpoch);
  if (!context.mounted) return;

  if (release == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('检查更新失败：$error')));
    return;
  }
  await AppStorage.setUpdateSkippedVersion('');
  if (!context.mounted) return;
  if (release.isNewer) {
    await showUpdateDialog(context, release);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已是最新版本 v${AppInfo.version}')),
    );
  }
}

/// 启动时静默检查：每天最多一次，失败不打扰。
Future<void> maybeAutoCheckUpdate(BuildContext context) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  if (now - AppStorage.updateLastCheck < _autoCheckInterval.inMilliseconds) return;
  AppRelease? release;
  try {
    release = await UpdateService().check();
  } catch (_) {
    await AppStorage.setUpdateLastCheck(now);
    return;
  }
  await AppStorage.setUpdateLastCheck(now);
  if (!context.mounted || !release.isNewer) return;
  if (AppStorage.updateSkippedVersion == release.version) return;
  await showUpdateDialog(context, release);
}

Future<void> showUpdateDialog(BuildContext context, AppRelease release) async {
  final abi = await UpdateService().deviceAbi();
  final asset = release.assetForAbi(abi);
  final sizeText = asset != null && asset.size > 0
      ? ' · ${(asset.size / 1024 / 1024).toStringAsFixed(1)} MB'
      : '';
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.system_update_alt_rounded, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text('发现新版本 v${release.version}')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('当前版本 v${AppInfo.version} → v${release.version}',
                  style: const TextStyle(fontSize: 13)),
              if (asset != null) ...[
                const SizedBox(height: 6),
                Text('安装包：${asset.name}$sizeText',
                    style: TextStyle(
                        fontSize: 12, color: Theme.of(ctx).colorScheme.outline)),
              ],
              if (release.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('更新内容', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Text(_cleanNotes(release.notes), style: const TextStyle(fontSize: 13, height: 1.55)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await AppStorage.setUpdateSkippedVersion(release.version);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('以后再说'),
        ),
        TextButton(
          onPressed: () => _launch(ctx, release.pageUrl),
          child: const Text('打开发布页'),
        ),
        FilledButton(
          onPressed: asset == null
              ? () => _launch(ctx, release.pageUrl)
              : () => _launch(ctx, asset.url),
          child: const Text('立即下载'),
        ),
      ],
    ),
  );
}

Future<void> _launch(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('无法打开链接：$url')),
    );
  }
}

String _cleanNotes(String raw) => raw
    .split('\n')
    .map((line) => line
        .replaceFirst(RegExp(r'^#+\s*'), '')
        .replaceFirst(RegExp(r'^[-*]\s*'), '• '))
    .join('\n')
    .trim();
