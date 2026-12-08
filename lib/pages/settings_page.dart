import 'package:flutter/cupertino.dart' show CupertinoPicker, FixedExtentScrollController;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../core/credential_store.dart';
import '../core/native_bridge.dart';
import '../core/storage.dart';
import '../core/time_utils.dart';
import '../jw/jw_account_login_page.dart';
import '../jw/jw_service.dart';
import '../legal/app_info.dart';
import '../legal/legal_texts.dart';
import '../update/update_prompt.dart';
import 'exam_reminder_sheet.dart';
import 'legal_page.dart';

class SettingsPage extends StatefulWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  AppState get state => widget.state;

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool _credSaved = false;
  String _credAccount = '';
  String _storageLabel = '';

  @override
  void initState() {
    super.initState();
    _refreshCredentialState();
  }

  Future<void> _refreshCredentialState() async {
    var saved = false;
    var account = '';
    try {
      saved = await AppStorage.hasJwCredentials;
      if (saved) account = await AppStorage.readJwAccount() ?? '';
    } catch (_) {}
    final mode = await CredentialStore.mode();
    final label = switch (mode) {
      'appEncrypted' => '本机加密存储',
      'unavailable' => '本机存储不可用',
      _ => '系统安全存储',
    };
    if (!mounted) return;
    setState(() {
      _credSaved = saved;
      _credAccount = account;
      _storageLabel = label;
    });
  }

  String get _maskedAccount {
    final a = _credAccount;
    if (a.length <= 6) return a;
    return '${a.substring(0, 4)}****${a.substring(a.length - 2)}';
  }

  Future<void> _setAutoLogin(bool on) async {
    await AppStorage.setJwAutoLogin(on);
    if (!on) await AppStorage.clearJwCredentials();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(on ? '已开启，下次登录教务后自动保存账号密码' : '已关闭自动登录，并删除本机保存的账号密码'),
      ),
    );
    await _refreshCredentialState();
  }

  Future<void> _setReminderEnabled(bool on) async {
    if (on) {
      final ok = await NativeBridge.requestNotificationPermission();
      if (!ok) {
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('需要通知权限才能开启上课提醒，请在系统设置中允许通知')),
          );
        }
        return;
      }
    }
    await AppStorage.setClassReminderEnabled(on);
    await NativeBridge.scheduleReminders();
    if (mounted) setState(() {});
  }

  Future<void> _setExamReminderEnabled(bool on) async {
    if (on) {
      final ok = await NativeBridge.requestNotificationPermission();
      if (!ok) {
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('需要通知权限才能开启考试提醒，请在系统设置中允许通知')),
          );
        }
        return;
      }
    }
    await state.setExamReminderEnabled(on);
    if (mounted) setState(() {});
  }

  Future<void> _pickExamLead() async {
    const options = [0, 1440, 2880, 4320, 7200, 10080];
    final current = AppStorage.examReminderLeadMinutes;
    final result = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('考试提醒默认提前时间', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final m in options)
              ListTile(
                title: Text(examLeadLabel(m)),
                trailing: current == m
                    ? Icon(Icons.check_rounded, color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, m),
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (result == null) return;
    await state.setExamReminderLead(result);
    if (mounted) setState(() {});
  }

  Future<void> _pickLead() async {
    var hours = (AppStorage.classReminderLeadMinutes ~/ 60).clamp(0, 2).toInt();
    var minutes = AppStorage.classReminderLeadMinutes % 60;
    if (hours == 2) minutes = 0;
    final hController = FixedExtentScrollController(initialItem: hours);
    final mController = FixedExtentScrollController(initialItem: minutes);

    TextStyle big() => const TextStyle(fontSize: 24, fontWeight: FontWeight.w600);

    final result = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SizedBox(
          height: 380,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2, bottom: 2),
                child: Text('提前提醒时长', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Text(
                hours == 0 && minutes == 0
                    ? '上课时提醒'
                    : '课前 ${reminderLeadText(hours * 60 + minutes)}提醒',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: CupertinoPicker(
                        itemExtent: 46,
                        useMagnifier: true,
                        magnification: 1.08,
                        scrollController: hController,
                        onSelectedItemChanged: (i) {
                          if (i >= 2 && minutes != 0) {
                            mController.jumpToItem(0);
                          }
                          setSheet(() {
                            hours = i;
                            if (hours >= 2) minutes = 0;
                          });
                        },
                        children: [
                          for (var h = 0; h <= 2; h++) Center(child: Text('$h 小时', style: big())),
                        ],
                      ),
                    ),
                    Expanded(
                      child: CupertinoPicker(
                        itemExtent: 46,
                        useMagnifier: true,
                        magnification: 1.08,
                        scrollController: mController,
                        onSelectedItemChanged: (i) => setSheet(() => minutes = i),
                        children: [
                          // 选满 2 小时时分钟固定为 0，保证总时长不超过 2 小时
                          for (var m = 0; m <= (hours >= 2 ? 0 : 59); m++)
                            Center(child: Text('$m 分', style: big())),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, (hours * 60 + minutes).clamp(0, 120).toInt()),
                    child: const Text('确定'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null) return;
    await AppStorage.setClassReminderLeadMinutes(result);
    await NativeBridge.scheduleReminders();
    if (mounted) setState(() {});
  }

  Future<void> _showFeedback() async {
    final scheme = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('意见反馈'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '麻雀虽小，五脏俱全；\n你的意见，让它更全。',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.6),
            ),
            const SizedBox(height: 12),
            SelectableText('邮箱：${AppInfo.contact}',
                style: TextStyle(fontSize: 13, color: scheme.outline)),
            const SizedBox(height: 4),
            SelectableText('微信：${AppInfo.contactWechat}',
                style: TextStyle(fontSize: 13, color: scheme.outline)),
            const SizedBox(height: 10),
            Text(
              '用得顺手，欢迎夸一句；用得不顺，尽管直接说。',
              style: TextStyle(fontSize: 12.5, color: scheme.outline, height: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _copyContact(ctx, AppInfo.contact, '邮箱'),
            child: const Text('复制邮箱'),
          ),
          TextButton(
            onPressed: () => _copyContact(ctx, AppInfo.contactWechat, '微信'),
            child: const Text('复制微信'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
        ],
      ),
    );
  }

  Future<void> _copyContact(BuildContext ctx, String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (ctx.mounted) Navigator.pop(ctx);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label已复制')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final student = state.student;
        return Scaffold(
          appBar: AppBar(title: const Text('我的')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(Icons.person_rounded, color: scheme.onPrimaryContainer, size: 30),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              student?.name.isNotEmpty == true ? student!.name : '未登录教务',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              student == null
                                  ? '登录后可查看课表、成绩、考试'
                                  : '${student.id} · ${student.className}',
                              style: TextStyle(fontSize: 12.5, color: scheme.outline),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '教务'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: const Text('自动登录'),
                      subtitle: Text(
                        !AppStorage.jwAutoLogin
                            ? '已关闭，不保存账号密码'
                            : _credSaved
                                ? '已保存 $_maskedAccount · $_storageLabel'
                                : '登录一次教务后自动保存账号（$_storageLabel）',
                      ),
                      trailing: Switch(
                        value: AppStorage.jwAutoLogin,
                        onChanged: _setAutoLogin,
                      ),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.school_outlined),
                      title: const Text('登录教务'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final ok = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: state)),
                        );
                        if (ok == true) {
                          try {
                            await state.reloadTimetable();
                          } catch (_) {}
                        }
                        await _refreshCredentialState();
                      },
                    ),
                    if (state.jwBound) ...[
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: const Icon(Icons.sync_rounded),
                        title: const Text('刷新课表'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          var ok = false;
                          try {
                            await state.reloadTimetable();
                            ok = true;
                          } on JwException catch (e) {
                            if (e.code == 'JW_AUTH' && context.mounted) {
                              final logged = await Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => JwAccountLoginPage(state: state, auto: true),
                                ),
                              );
                              if (logged == true) {
                                try {
                                  await state.reloadTimetable();
                                  ok = true;
                                } catch (_) {}
                              }
                            }
                          } catch (_) {}
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ok ? '课表已刷新' : '刷新失败，请重新登录教务')),
                          );
                        },
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(Icons.logout_rounded, color: scheme.error),
                        title: Text('退出教务', style: TextStyle(color: scheme.error)),
                        onTap: () async {
                          await state.logoutJw();
                          await _refreshCredentialState();
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '校园卡'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.credit_card_outlined),
                      title: Text(state.ecardBound ? '已绑定校园卡' : '未绑定校园卡'),
                      subtitle: Text(state.ecardBound
                          ? '${state.card!.name} · 卡号 ${state.card!.account}'
                          : '在「校园卡」页绑定'),
                    ),
                    if (state.ecardBound) ...[
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(Icons.link_off_rounded, color: scheme.error),
                        title: Text('解绑校园卡', style: TextStyle(color: scheme.error)),
                        onTap: () async {
                          await state.unbindEcard();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('已解绑')));
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '上课提醒'),
              Card(
                child: Column(
                  children: [
                    if (_isAndroid) ...[
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_active_outlined),
                        title: const Text('上课提醒'),
                        subtitle: const Text('每门课在第一节前提醒一次，内容包含上课地点'),
                        value: AppStorage.classReminderEnabled,
                        onChanged: _setReminderEnabled,
                      ),
                      if (AppStorage.classReminderEnabled) ...[
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.timer_outlined),
                          title: const Text('提前时间'),
                          subtitle: Text(
                            AppStorage.classReminderLeadMinutes <= 0
                                ? '上课时提醒'
                                : '课前 ${reminderLeadText(AppStorage.classReminderLeadMinutes)}提醒',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _pickLead,
                        ),
                      ],
                    ] else
                      const ListTile(
                        leading: Icon(Icons.notifications_off_outlined),
                        title: Text('上课提醒'),
                        subtitle: Text('当前平台暂不支持，Android 版可用'),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Text(
                        '同一门课同一天有连续多节时，只会在第一节前提醒一次。'
                        '提醒按本机课表安排，需先登录教务同步课表；'
                        '学校临时调课、停课不会自动取消已排的提醒。若收不到通知，请在系统设置中允许麻雀儿发送通知。',
                        style: TextStyle(fontSize: 11.5, color: scheme.outline, height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '考试提醒'),
              Card(
                child: Column(
                  children: [
                    if (_isAndroid) ...[
                      SwitchListTile(
                        secondary: const Icon(Icons.event_available_outlined),
                        title: const Text('考试提醒'),
                        subtitle: const Text('按考试安排提前提醒，每场考试可单独设置'),
                        value: AppStorage.examReminderEnabled,
                        onChanged: _setExamReminderEnabled,
                      ),
                      if (AppStorage.examReminderEnabled) ...[
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.timer_outlined),
                          title: const Text('默认提前时间'),
                          subtitle: Text(examLeadLabel(AppStorage.examReminderLeadMinutes)),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _pickExamLead,
                        ),
                      ],
                    ] else
                      const ListTile(
                        leading: Icon(Icons.notifications_off_outlined),
                        title: Text('考试提醒'),
                        subtitle: Text('当前平台暂不支持，Android 版可用'),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Text(
                        '考试时间以教务系统为准；已开始的考试不会提醒。'
                        '首页「考试安排」里点每场考试右侧的铃铛，可以单独设置或关闭提醒。',
                        style: TextStyle(fontSize: 11.5, color: scheme.outline, height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '隐私与合规'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('隐私政策'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const LegalPage(title: '隐私政策', content: privacyPolicyText),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('用户协议'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const LegalPage(title: '用户协议', content: userAgreementText),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text('权限说明'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const LegalPage(title: '权限说明', content: permissionText),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(context, '关于'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.system_update_outlined),
                      title: const Text('检查更新'),
                      subtitle: Text('当前版本 v${AppInfo.version}（${AppInfo.buildNumber}）'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => checkUpdateManually(context),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text(AppInfo.appName),
                      subtitle: Text('版本 ${AppInfo.version}（${AppInfo.buildNumber}）'),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    const ListTile(
                      leading: Icon(Icons.person_outline_rounded),
                      title: Text('开发者'),
                      subtitle: Text(AppInfo.developer),
                    ),
                    const ListTile(
                      leading: Icon(Icons.mail_outline_rounded),
                      title: Text('联系邮箱'),
                      subtitle: Text(AppInfo.contact),
                    ),
                    const ListTile(
                      leading: Icon(Icons.chat_outlined),
                      title: Text('微信'),
                      subtitle: Text(AppInfo.contactWechat),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.feedback_outlined),
                      title: const Text('意见反馈'),
                      subtitle: const Text('麻雀虽小，五脏俱全；你的意见，让它更全。'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _showFeedback,
                    ),
                    const ListTile(
                      leading: Icon(Icons.assignment_outlined),
                      title: Text('APP备案号'),
                      subtitle: Text(AppInfo.appRecordNo),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Text(
                        '${AppInfo.unofficial}'
                        '数据来自学校教务系统与一卡通平台，仅用于本人账号查询。'
                        '校园卡付款码为动态支付凭证，请勿截图或转发。',
                        style: TextStyle(fontSize: 12, color: scheme.outline, height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
        child: Text(title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.outline,
            )),
      );
}
