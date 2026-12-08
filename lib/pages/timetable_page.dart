import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/models.dart';
import '../core/storage.dart';
import '../core/time_utils.dart';
import '../jw/jw_account_login_page.dart';
import '../jw/jw_service.dart';

const _periodTimes = <(String, String)>[
  ('08:00', '08:45'),
  ('08:55', '09:40'),
  ('10:00', '10:45'),
  ('10:55', '11:40'),
  ('14:30', '15:15'),
  ('15:25', '16:10'),
  ('16:30', '17:15'),
  ('17:25', '18:10'),
  ('19:00', '19:45'),
  ('19:55', '20:40'),
  ('20:50', '21:35'),
];

class TimetablePage extends StatefulWidget {
  final AppState state;
  const TimetablePage({super.key, required this.state});

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  int? _week;
  bool _loading = false;

  AppState get s => widget.state;

  int get _displayWeek => _week ?? currentWeek(s.calendarStart);

  Future<void> _sync() async {
    setState(() => _loading = true);
    try {
      await s.reloadTimetable();
      if (!mounted) return;
      if (s.courses.isEmpty) {
        await _showCaptchaDialog();
      }
    } on JwException catch (e) {
      if (!mounted) return;
      if (e.code == 'JW_AUTH') {
        await _promptRelogin();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('同步失败：$e')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('同步失败：$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _promptRelogin() async {
    if (!mounted) return;
    var autoReady = false;
    try {
      autoReady = AppStorage.jwAutoLogin && await AppStorage.hasJwCredentials;
    } catch (_) {}
    if (!mounted) return;
    if (!autoReady) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('教务登录已过期'),
          content: const Text('重新登录后即可刷新课表和查询成绩。开启「自动登录」后可直接免密重登。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('重新登录')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: s, auto: true)),
    );
    if (ok == true) {
      try {
        await s.reloadTimetable();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('同步失败：$e')));
        }
      }
    }
  }

  Future<void> _showCaptchaDialog() async {
    final cookieSvc = JwService(cookies: _cookies(), userAgent: AppStorage.jwUserAgent);
    Uint8List? image;
    try {
      image = await cookieSvc.captcha(DateTime.now().millisecondsSinceEpoch % 1000);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('获取验证码失败：$e')));
      }
    } finally {
      if (cookieSvc.cookieMap.isNotEmpty) {
        await AppStorage.setJwCookies(cookieSvc.cookieMap);
      }
      cookieSvc.close();
    }
    if (!mounted) return;
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('输入验证码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('个人选课结果为空，需要抓取课程课表。', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            if (image != null) Image.memory(image, height: 56),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(hintText: '4 位数字', counterText: ''),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await s.reloadTimetableWithCaptcha(controller.text.trim());
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('抓取失败：$e')));
        }
      }
    }
  }

  Map<String, String> _cookies() => AppStorage.jwCookies;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final week = _displayWeek;
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            title: const Text('课表'),
            actions: [
              if (s.jwBound)
                IconButton(
                  onPressed: _loading ? null : _sync,
                  icon: _loading
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync_rounded),
                ),
            ],
          ),
          body: !s.jwBound
              ? _NeedLogin(
                  onLogin: () async {
                    final ok = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: s)),
                    );
                    if (ok == true) {
                      try {
                        await s.reloadTimetable();
                      } catch (_) {}
                    }
                  },
                )
              : Column(
                  children: [
                    _weekBar(scheme, week),
                    if (s.courses.isEmpty)
                      Expanded(child: _EmptyTimetable(onSync: _sync))
                    else
                      Expanded(child: _ResponsiveGrid(courses: s.courses, week: week, onCourse: _showCourse)),
                  ],
                ),
        );
      },
    );
  }

  Widget _weekBar(ColorScheme scheme, int week) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: week > 1 ? () => setState(() => _week = week - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Center(
              child: Text('第 $week 周', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _week = week + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          if (_week != null)
            TextButton(
              onPressed: () => setState(() => _week = null),
              child: const Text('本周', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  void _showCourse(Course c, (Color, Color) palette) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            _row(Icons.schedule_rounded, '周${'一二三四五六日'[c.weekday - 1]} ${periodsText(c.periods)}'),
            if (c.location.isNotEmpty) _row(Icons.place_outlined, c.location),
            if (c.teacher.isNotEmpty) _row(Icons.person_outline_rounded, c.teacher),
            _row(Icons.date_range_rounded, c.weeks.isEmpty ? '全学期' : '第 ${c.weeks.first}-${c.weeks.last} 周'),
            if (c.code.isNotEmpty) _row(Icons.tag_rounded, c.code),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF8A9099)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
          ],
        ),
      );
}

/// 左侧节次+起止时间，右侧按天放课程块；不画空网格线，课程块直接显示教室。
/// 尺寸随屏幕宽高与系统字体缩放自适应。
class _ResponsiveGrid extends StatelessWidget {
  final List<Course> courses;
  final int week;
  final void Function(Course, (Color, Color)) onCourse;

  const _ResponsiveGrid({required this.courses, required this.week, required this.onCourse});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        const pagePad = 6.0;
        const cardPad = 4.0;
        const timeW = 40.0;
        const headerH = 48.0;
        const bottomPad = 10.0;
        final periodCount = _periodTimes.length;

        final usableW = constraints.maxWidth - pagePad * 2 - cardPad * 2;
        var dayW = (usableW - timeW) / 7;
        final needHorizontal = dayW < 42;
        dayW = dayW.clamp(42.0, 150.0);

        final usableH = constraints.maxHeight - bottomPad - cardPad * 2 - headerH;
        var cellH = usableH / periodCount;
        final needVertical = cellH < 36;
        cellH = cellH.clamp(36.0, 72.0);

        final grid = _buildGrid(context, scheme,
            dayW: dayW, cellH: cellH, timeW: timeW, headerH: headerH, periodCount: periodCount);

        Widget content = Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(vertical: cardPad, horizontal: cardPad),
          child: grid,
        );

        if (needHorizontal) {
          content = SingleChildScrollView(scrollDirection: Axis.horizontal, child: content);
        }
        if (needVertical) {
          content = SingleChildScrollView(child: content);
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 0, pagePad, bottomPad),
          child: Center(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: content,
            ),
          ),
        );
      },
    );
  }

  Widget _dayHeader(
    ColorScheme scheme, {
    required int weekday,
    required DateTime date,
    required bool isToday,
  }) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
      decoration: isToday
          ? BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(9),
            )
          : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            names[weekday - 1],
            style: TextStyle(
              fontSize: 12,
              fontWeight: isToday ? FontWeight.w800 : FontWeight.w700,
              color: isToday ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
          Text(
            shortMonthDay(date),
            style: TextStyle(
              fontSize: 8.8,
              height: 1.2,
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
              color: isToday ? scheme.onPrimary.withValues(alpha: .92) : scheme.outline,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(
    BuildContext context,
    ColorScheme scheme, {
    required double dayW,
    required double cellH,
    required double timeW,
    required double headerH,
    required int periodCount,
  }) {
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final monday = weekMonday(AppStorage.calendarStart, week);
    final nameSize = (dayW * 0.105).clamp(9.0, 11.5);
    final placeSize = (dayW * 0.072).clamp(7.0, 8.5);
    final gridH = cellH * periodCount;

    return Column(
      children: [
        SizedBox(
          height: headerH,
          child: Row(
            children: [
              SizedBox(width: timeW),
              for (var d = 1; d <= 7; d++)
                SizedBox(
                  width: dayW,
                  child: _dayHeader(
                    scheme,
                    weekday: d,
                    date: monday.add(Duration(days: d - 1)),
                    isToday: monday.add(Duration(days: d - 1)) == todayDate,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: gridH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧：节次 + 起止时间
              SizedBox(
                width: timeW,
                height: gridH,
                child: Column(
                  children: [
                    for (var i = 0; i < periodCount; i++)
                      SizedBox(
                        height: cellH,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${i + 1}',
                                  style: TextStyle(
                                      fontSize: 10, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                              Text(_periodTimes[i].$1,
                                  style: TextStyle(fontSize: 7.5, color: scheme.outline, height: 1.15)),
                              Text(_periodTimes[i].$2,
                                  style: TextStyle(fontSize: 7.5, color: scheme.outline, height: 1.15)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (var d = 1; d <= 7; d++)
                SizedBox(
                  width: dayW,
                  height: gridH,
                  child: Stack(
                    children: [
                      // 今天整列淡色底 + 边框，比原来更醒目
                      if (monday.add(Duration(days: d - 1)) == todayDate)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: gridH,
                          child: Container(
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: .075),
                              border: Border.all(color: scheme.primary.withValues(alpha: .22)),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                        ),
                      ...coursesOfDay(courses, d, week).map((c) {
                        final palette = coursePalette[c.color % coursePalette.length];
                        final top = (c.periods.first - 1) * cellH + 1;
                        final height = c.periods.length * cellH - 2;
                        final reserved = c.location.isNotEmpty ? placeSize * 1.5 + 1 : 0.0;
                        final maxNameLines =
                            ((height - reserved) / (nameSize * 1.3)).floor().clamp(1, 6).toInt();
                        return Positioned(
                          top: top,
                          left: 1,
                          right: 1,
                          height: height,
                          child: GestureDetector(
                            onTap: () => onCourse(c, palette),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                              decoration: BoxDecoration(
                                color: palette.$1,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    c.name,
                                    maxLines: maxNameLines,
                                    softWrap: true,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: nameSize,
                                      height: 1.2,
                                      fontWeight: FontWeight.w800,
                                      color: palette.$2,
                                    ),
                                  ),
                                  if (c.location.isNotEmpty) ...[
                                    const SizedBox(height: 1),
                                    Text(
                                      c.location,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: placeSize,
                                        height: 1.15,
                                        fontWeight: FontWeight.w400,
                                        color: palette.$2.withValues(alpha: .6),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NeedLogin extends StatelessWidget {
  final VoidCallback onLogin;
  const _NeedLogin({required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_outlined, size: 54, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            const Text('登录教务后查看课表', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('课表和成绩都来自教务系统，需要先登录一次',
                style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.outline)),
            const SizedBox(height: 20),
            FilledButton(onPressed: onLogin, child: const Text('登录教务')),
          ],
        ),
      ),
    );
  }
}

class _EmptyTimetable extends StatelessWidget {
  final Future<void> Function() onSync;
  const _EmptyTimetable({required this.onSync});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_busy_outlined, size: 50, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 14),
          const Text('还没有课表数据'),
          const SizedBox(height: 6),
          Text('点右上角同步；如果个人选课为空会要求输入验证码',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
          const SizedBox(height: 18),
          FilledButton.tonal(onPressed: onSync, child: const Text('同步课表')),
        ],
      ),
    );
  }
}
