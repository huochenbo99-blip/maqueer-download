import 'package:flutter/material.dart';

import '../app_state.dart';
import '../jw/jw_account_login_page.dart';
import 'exam_reminder_sheet.dart';

class ExamsPage extends StatefulWidget {
  final AppState state;
  const ExamsPage({super.key, required this.state});

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> {
  bool _loading = true;
  String? _error;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!s.jwBound) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await s.reloadExams();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = s.exams;
    return Scaffold(
      appBar: AppBar(
        title: const Text('考试安排'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: !s.jwBound
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('请先登录教务'),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () async {
                      final ok = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: s)),
                      );
                      if (ok == true) _load();
                    },
                    child: const Text('登录教务'),
                  ),
                ],
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            FilledButton.tonal(onPressed: _load, child: const Text('重试')),
                          ],
                        ),
                      ),
                    )
                  : items.isEmpty
                      ? Center(child: Text('暂无考试安排', style: TextStyle(color: scheme.outline)))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final (round, e) = items[i];
                            final start = e.startAt;
                            final now = DateTime.now();
                            final days = start == null
                                ? null
                                : DateTime(start.year, start.month, start.day)
                                    .difference(DateTime(now.year, now.month, now.day))
                                    .inDays;
                            final reminderOn = examReminderOn(s, e);
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(e.name,
                                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                        ),
                                        IconButton(
                                          tooltip: reminderOn ? '考试提醒已开启' : '考试提醒已关闭',
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            reminderOn
                                                ? Icons.notifications_active_rounded
                                                : Icons.notifications_off_outlined,
                                            size: 20,
                                            color: reminderOn ? scheme.primary : scheme.outline,
                                          ),
                                          onPressed: () => showExamReminderSheet(context, s, e),
                                        ),
                                        if (days != null && days >= 0)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: days <= 3 ? scheme.errorContainer : scheme.primaryContainer,
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              days == 0 ? '今天' : '$days 天后',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: days <= 3 ? scheme.onErrorContainer : scheme.onPrimaryContainer,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    _row(Icons.event_rounded, '${e.date}（第${e.week}周 ${e.weekdayText}）'),
                                    _row(Icons.schedule_rounded, '${e.start} - ${e.end}'),
                                    _row(Icons.place_outlined, e.location),
                                    _row(Icons.event_seat_outlined, '座位 ${e.seat} · $round'),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: const Color(0xFF8A9099)),
            const SizedBox(width: 9),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.4))),
          ],
        ),
      );
}
