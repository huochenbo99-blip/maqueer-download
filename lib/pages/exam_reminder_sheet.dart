import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/models.dart';
import '../core/storage.dart';

/// 提醒提前量的展示文案。
String examLeadLabel(int minutes) {
  if (minutes < 0) return '不提醒';
  if (minutes == 0) return '考试开始时提醒';
  if (minutes % 1440 == 0) return '提前 ${minutes ~/ 1440} 天提醒';
  if (minutes < 60) return '提前 $minutes 分钟提醒';
  if (minutes % 60 == 0) return '提前 ${minutes ~/ 60} 小时提醒';
  return '提前 ${minutes ~/ 60} 小时 ${minutes % 60} 分钟提醒';
}

/// 某场考试当前生效的提前分钟数；-1 表示不提醒。
int examEffectiveLead(AppState state, ExamItem exam) {
  final overrides = AppStorage.examReminderOverrides;
  final key = exam.reminderKey;
  return overrides.containsKey(key) ? overrides[key]! : AppStorage.examReminderLeadMinutes;
}

bool examReminderOn(AppState state, ExamItem exam) =>
    AppStorage.examReminderEnabled && examEffectiveLead(state, exam) >= 0;

/// 弹出单场考试的提醒设置：关闭 / 考试开始时 / 提前 1、2、3、5、7 天。
Future<void> showExamReminderSheet(
  BuildContext context,
  AppState state,
  ExamItem exam,
) async {
  const options = [-1, 0, 1440, 2880, 4320, 7200, 10080];
  final current = examEffectiveLead(state, exam);
  final hasOverride = AppStorage.examReminderOverrides.containsKey(exam.reminderKey);

  final result = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '考试提醒',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${exam.name} · ${exam.date} ${exam.start}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(ctx).colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            for (final m in options)
              ListTile(
                dense: true,
                leading: Icon(
                  m < 0 ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
                  color: m < 0 ? Theme.of(ctx).colorScheme.outline : null,
                ),
                title: Text(examLeadLabel(m)),
                trailing: current == m ? Icon(Icons.check_rounded, color: Theme.of(ctx).colorScheme.primary) : null,
                onTap: () => Navigator.pop(ctx, m),
              ),
            if (hasOverride)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx, -999),
                  child: const Text('恢复全部考试的默认设置'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (result == null) return;

  if (result == -999) {
    await state.setExamReminderOverride(exam.reminderKey, null);
  } else {
    await state.setExamReminderOverride(exam.reminderKey, result);
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result < 0 ? '已关闭这场考试的提醒' : '已设置：${examLeadLabel(result)}',
        ),
      ),
    );
  }
}
