import 'package:flutter/services.dart';

/// 通知 Android 桌面小插件刷新课表。iOS/桌面端没有该通道，静默忽略。
class WidgetBridge {
  static const _channel = MethodChannel('henau/native');

  static Future<void> refreshTimetable() async {
    try {
      await _channel.invokeMethod<void>('refreshWidgets');
    } catch (_) {
      // 非 Android 或通道不可用时忽略
    }
  }
}
