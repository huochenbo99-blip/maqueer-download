import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 本机凭证存储：教务账号密码、校园卡密码。
///
/// Android / 鸿蒙优先走原生通道 `secureWrite/secureRead/secureDelete`：
/// 原生层先用 Android Keystore 加密，设备不支持时自动降级为
/// 应用私有目录内的 AES/GCM 加密（鸿蒙走这条）。
/// iOS / 桌面没有该通道，回退 flutter_secure_storage（Keychain 等）。
///
/// 旧版本（1.6.1 及以前）用 flutter_secure_storage 保存的凭证会在首次
/// 读取时自动迁移到原生存储，用户无感知。
class CredentialStore {
  static const _channel = MethodChannel('henau/native');
  static const _fallback = FlutterSecureStorage();
  static const _opTimeout = Duration(seconds: 4);
  static const _pluginTimeout = Duration(seconds: 3);

  /// system = 系统安全存储；appEncrypted = 本机加密存储；
  /// plugin = flutter_secure_storage（iOS）；unavailable = 不可用。
  static Future<String?> read(String key) async {
    try {
      final value =
          await _channel.invokeMethod<String>('secureRead', {'key': key}).timeout(_opTimeout);
      if (value != null && value.isNotEmpty) return value;
    } on MissingPluginException {
      return _readPlugin(key);
    } catch (_) {
      return _readPlugin(key);
    }
    return _migrateLegacy(key);
  }

  static Future<String?> write(String key, String value) async {
    try {
      final mode = await _channel
          .invokeMethod<String>('secureWrite', {'key': key, 'value': value})
          .timeout(_opTimeout);
      unawaited(_deletePlugin(key));
      return mode;
    } on MissingPluginException {
      await _fallback.write(key: key, value: value);
      return 'plugin';
    } catch (_) {
      await _fallback.write(key: key, value: value);
      return 'plugin';
    }
  }

  static Future<void> delete(String key) async {
    try {
      await _channel.invokeMethod<void>('secureDelete', {'key': key}).timeout(_opTimeout);
    } catch (_) {
      // 通道不可用时至少清理插件存储。
    }
    await _deletePlugin(key);
  }

  /// 供设置页展示当前设备的实际存储方式。
  static Future<String> mode() async {
    try {
      final value = await _channel.invokeMethod<String>('secureStatus').timeout(_opTimeout);
      return (value == 'system' || value == 'appEncrypted') ? value! : 'unavailable';
    } on MissingPluginException {
      return 'plugin';
    } catch (_) {
      return 'unavailable';
    }
  }

  /// 每个 key 只尝试一次旧版插件迁移，避免鸿蒙上插件挂起反复卡顿。
  static final Set<String> _legacyTried = <String>{};

  static Future<String?> _migrateLegacy(String key) async {
    if (!_legacyTried.add(key)) return null;
    final value = await _readPlugin(key);
    if (value == null || value.isEmpty) return null;
    try {
      await _channel.invokeMethod<String>('secureWrite', {'key': key, 'value': value}).timeout(_opTimeout);
    } catch (_) {}
    unawaited(_deletePlugin(key));
    return value;
  }

  static Future<String?> _readPlugin(String key) async {
    try {
      return await _fallback.read(key: key).timeout(_pluginTimeout);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _deletePlugin(String key) async {
    try {
      await _fallback.delete(key: key).timeout(_pluginTimeout);
    } catch (_) {}
  }
}
