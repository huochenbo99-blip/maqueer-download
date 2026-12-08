import 'package:flutter/material.dart';

import '../core/models.dart';

int currentWeek(String startDate) {
  final start = DateTime.tryParse(startDate);
  if (start == null) return 1;
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(start.year, start.month, start.day)).inDays;
  if (days < 0) return 1;
  return days ~/ 7 + 1;
}

/// 显示周的周一。校历缺失时以本周周一为基准，保证日期仍然可读。
DateTime weekMonday(String startDate, int week) {
  final start = DateTime.tryParse(startDate);
  if (start != null) {
    return DateTime(start.year, start.month, start.day).add(Duration(days: (week - 1) * 7));
  }
  final now = DateTime.now();
  final thisMonday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  return thisMonday.add(Duration(days: (week - 1) * 7));
}

String shortMonthDay(DateTime d) => '${d.month}.${d.day}';

/// 把课前提醒分钟数写成「1 小时 30 分钟」。
String reminderLeadText(int minutes) {
  if (minutes <= 0) return '上课时';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m 分钟';
  if (m == 0) return '$h 小时';
  return '$h 小时 $m 分钟';
}

String greeting() {
  final h = DateTime.now().hour;
  if (h < 6) return '夜深了';
  if (h < 11) return '早上好';
  if (h < 14) return '中午好';
  if (h < 18) return '下午好';
  return '晚上好';
}

String todayText() {
  final now = DateTime.now();
  const names = ['一', '二', '三', '四', '五', '六', '日'];
  return '${now.month}月${now.day}日 周${names[now.weekday - 1]}';
}

List<Course> coursesOfDay(List<Course> all, int weekday, int week) {
  final list = all.where((c) => c.weekday == weekday && (c.weeks.isEmpty || c.weeks.contains(week))).toList();
  list.sort((a, b) => a.periods.first.compareTo(b.periods.first));
  return list;
}

String periodsText(List<int> periods) {
  if (periods.isEmpty) return '';
  return periods.length == 1 ? '第${periods.first}节' : '第${periods.first}-${periods.last}节';
}

const coursePalette = [
  (Color(0xFFE8F3ED), Color(0xFF256B45)),
  (Color(0xFFE8EFFA), Color(0xFF2B5C9B)),
  (Color(0xFFF6EDE4), Color(0xFF8A5A2B)),
  (Color(0xFFF0EAF8), Color(0xFF5B4A8A)),
  (Color(0xFFFDEDEE), Color(0xFF9A3B44)),
  (Color(0xFFE7F4F6), Color(0xFF2C6A74)),
  (Color(0xFFF3F1E3), Color(0xFF6F651F)),
  (Color(0xFFEDEEF2), Color(0xFF4A5065)),
];

String timeAgo(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
  if (diff.inDays < 1) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return '${d.month}-${d.day}';
}
