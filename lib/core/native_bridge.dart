import 'package:flutter/services.dart';

/// 与 Android 原生层通信：桌面小插件刷新、上课提醒调度、通知权限。
/// 非 Android 平台没有该通道，调用时静默失败。
class NativeBridge {
  static const _channel = MethodChannel('henau/native');

  static Future<void> refreshWidgets() async {
    try {
      await _channel.invokeMethod<void>('refreshWidgets');
    } catch (_) {}
  }

  /// 按当前课表和开关重新排 14 天内的课前提醒。
  static Future<void> scheduleReminders() async {
    try {
      await _channel.invokeMethod<void>('scheduleReminders');
    } catch (_) {}
  }

  /// 把考试提醒列表（JSON）下发给原生层排闹钟；传 '[]' 表示全部取消。
  static Future<void> scheduleExamReminders(String json) async {
    try {
      await _channel.invokeMethod<void>('scheduleExamReminders', {'json': json});
    } catch (_) {}
  }

  static Future<bool> notificationPermissionGranted() async {
    try {
      return await _channel.invokeMethod<bool>('notificationPermissionGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestNotificationPermission') ?? false;
    } catch (_) {
      return false;
    }
  }
}
