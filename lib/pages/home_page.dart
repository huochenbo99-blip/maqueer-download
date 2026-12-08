import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/models.dart';
import '../core/native_bridge.dart';
import '../core/time_utils.dart';
import '../jw/jw_account_login_page.dart';
import 'exam_reminder_sheet.dart';
import 'exams_page.dart';
import 'grades_page.dart';

class HomePage extends StatefulWidget {
  final AppState state;
  final ValueChanged<int> onNavigate;
  const HomePage({super.key, required this.state, required this.onNavigate});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppState get s => widget.state;

  Future<void> _refresh() async {
    try {
      if (s.ecardBound) await s.refreshCard();
    } catch (_) {}
    try {
      if (s.jwBound) await s.reloadTimetable();
    } catch (_) {}
    try {
      if (s.jwBound) await s.reloadExams();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final week = currentWeek(s.calendarStart);
        final today = coursesOfDay(s.courses, DateTime.now().weekday, week);
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${greeting()}，${s.student?.name ?? '同学'}',
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(todayText(), style: TextStyle(color: scheme.outline, fontSize: 13)),
                          ],
                        ),
                      ),
                      _WeekBadge(week: week, hasCalendar: s.calendarStart.isNotEmpty),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (!s.jwBound || !s.ecardBound) ...[
                    _SetupCard(
                      state: s,
                      onEcard: () => widget.onNavigate(2),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _TodayCard(courses: today, week: week, jwBound: s.jwBound),
                  if (s.exams.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _ExamsCard(
                      state: s,
                      onOpenAll: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => ExamsPage(state: s)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _QuickActions(
                    onGrades: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => GradesPage(state: s)),
                    ),
                    onExams: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ExamsPage(state: s)),
                    ),
                    onEcard: () => widget.onNavigate(2),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WeekBadge extends StatelessWidget {
  final int week;
  final bool hasCalendar;
  const _WeekBadge({required this.week, required this.hasCalendar});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text('第 $week 周', style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
          if (!hasCalendar) Text('未同步校历', style: TextStyle(fontSize: 10, color: scheme.onPrimaryContainer.withValues(alpha: .7))),
        ],
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  final AppState state;
  final VoidCallback onEcard;
  const _SetupCard({required this.state, required this.onEcard});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final needJw = !state.jwBound;
    final needCard = !state.ecardBound;
    final title = (needJw && needCard) ? '先完成两件事' : '还差一步';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.rocket_launch_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '教务用来查课表、成绩、考试；校园卡用来查余额和付款码。两者互相独立。',
              style: TextStyle(fontSize: 13, color: scheme.outline, height: 1.5),
            ),
            const SizedBox(height: 14),
            if (!state.jwBound)
              FilledButton.tonalIcon(
                onPressed: () async {
                  final ok = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: state)),
                  );
                  if (ok == true) {
                    try {
                      await state.reloadTimetable();
                    } catch (_) {}
                  }
                },
                icon: const Icon(Icons.school_outlined),
                label: const Text('登录教务'),
              ),
            if (!state.jwBound) const SizedBox(height: 8),
            if (!state.ecardBound)
              FilledButton.tonalIcon(
                onPressed: onEcard,
                icon: const Icon(Icons.credit_card_outlined),
                label: const Text('绑定校园卡'),
              ),
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final List<dynamic> courses;
  final int week;
  final bool jwBound;
  const _TodayCard({required this.courses, required this.week, required this.jwBound});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('今日课程', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('第 $week 周', style: TextStyle(fontSize: 12, color: scheme.outline)),
              ],
            ),
            const SizedBox(height: 14),
            if (!jwBound)
              _empty(context, '登录教务后自动同步课表')
            else if (courses.isEmpty)
              _empty(context, '今天没有课，好好休息')
            else
              ...courses.asMap().entries.map((e) {
                final c = e.value;
                final palette = coursePalette[(c.color as int) % coursePalette.length];
                return Padding(
                  padding: EdgeInsets.only(bottom: e.key == courses.length - 1 ? 0 : 10),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.$1,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name as String,
                                softWrap: true,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: palette.$2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${periodsText((c.periods as List).cast<int>())} · ${c.location}',
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w400,
                                  color: palette.$2.withValues(alpha: .6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
      );
}

class _ExamsCard extends StatefulWidget {
  final AppState state;
  final VoidCallback onOpenAll;
  const _ExamsCard({required this.state, required this.onOpenAll});

  @override
  State<_ExamsCard> createState() => _ExamsCardState();
}

class _ExamsCardState extends State<_ExamsCard> {
  AppState get state => widget.state;
  bool _permGranted = true;

  @override
  void initState() {
    super.initState();
    _checkPermission();
  }

  Future<void> _checkPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final ok = await NativeBridge.notificationPermissionGranted();
    if (mounted && ok != _permGranted) setState(() => _permGranted = ok);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final upcoming = state.exams
        .where((x) => x.$2.startAt?.isAfter(now) ?? false)
        .toList();
    final shown = upcoming.take(3).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('考试安排', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton(
                  onPressed: widget.onOpenAll,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text('查看全部', style: TextStyle(fontSize: 12.5, color: scheme.primary)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (!_permGranted && shown.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: scheme.errorContainer.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.notifications_off_outlined, size: 17, color: scheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '开启通知权限后才能收到考试提醒',
                        style: TextStyle(fontSize: 11.5, color: scheme.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final ok = await NativeBridge.requestNotificationPermission();
                        if (mounted) setState(() => _permGranted = ok);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('开启', style: TextStyle(fontSize: 12, color: scheme.onErrorContainer)),
                    ),
                  ],
                ),
              ),
            ],
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text('暂无即将到来的考试', style: TextStyle(color: scheme.outline)),
                ),
              )
            else
              ...shown.asMap().entries.map((entry) {
                final i = entry.key;
                final (round, exam) = entry.value;
                return Padding(
                  padding: EdgeInsets.only(bottom: i == shown.length - 1 ? 0 : 8),
                  child: _ExamRow(state: state, round: round, exam: exam),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  final AppState state;
  final String round;
  final ExamItem exam;
  const _ExamRow({required this.state, required this.round, required this.exam});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = exam.startAt;
    final on = examReminderOn(state, exam);
    final dateLabel = start == null ? exam.date : '${start.month}/${start.day}';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Column(
              children: [
                Text(
                  dateLabel,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: scheme.primary),
                ),
                const SizedBox(height: 2),
                Text(exam.start, style: TextStyle(fontSize: 11.5, color: scheme.outline)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (exam.location.isNotEmpty) exam.location,
                    if (exam.seat.isNotEmpty) '座位 ${exam.seat}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: scheme.outline),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: on ? '考试提醒已开启' : '考试提醒已关闭',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              on ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
              size: 20,
              color: on ? scheme.primary : scheme.outline,
            ),
            onPressed: () => showExamReminderSheet(context, state, exam),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  final VoidCallback onGrades;
  final VoidCallback onExams;
  final VoidCallback onEcard;

  const _QuickActions({
    required this.onGrades,
    required this.onExams,
    required this.onEcard,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            _item(context, Icons.insights_outlined, '成绩', onGrades, scheme),
            _item(context, Icons.event_note_outlined, '考试', onExams, scheme),
            _item(context, Icons.qr_code_2_rounded, '付款码', onEcard, scheme),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, IconData icon, String label, VoidCallback onTap, ColorScheme scheme) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: scheme.onPrimaryContainer, size: 22),
              ),
              const SizedBox(height: 7),
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}
