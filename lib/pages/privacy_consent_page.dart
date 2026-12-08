import 'package:flutter/material.dart';

import '../legal/app_info.dart';
import '../legal/legal_texts.dart';
import 'legal_page.dart';

/// 首次启动隐私弹窗：在用户同意前不初始化任何本地存储、不发起网络请求。
class PrivacyConsentPage extends StatefulWidget {
  final Future<void> Function() onAgree;
  final VoidCallback onDisagree;
  const PrivacyConsentPage({
    super.key,
    required this.onAgree,
    required this.onDisagree,
  });

  @override
  State<PrivacyConsentPage> createState() => _PrivacyConsentPageState();
}

class _PrivacyConsentPageState extends State<PrivacyConsentPage> {
  bool _agreed = false;
  bool _busy = false;

  Future<void> _open(String title, String content) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LegalPage(title: title, content: content)),
    );
  }

  Future<void> _continue() async {
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先阅读并勾选同意《用户协议》和《隐私政策》')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onAgree();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                children: [
                  Icon(Icons.school_rounded, size: 56, color: scheme.primary),
                  const SizedBox(height: 16),
                  Text('欢迎使用${AppInfo.appName}',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    '一款校园课表查询工具',
                    style: TextStyle(fontSize: 14, color: scheme.outline),
                  ),
                  const SizedBox(height: 22),
                  _bullet(scheme, '教务课表、成绩、考试查询'),
                  _bullet(scheme, '校园卡余额、账单流水与官方收银台充值'),
                  _bullet(scheme, '上课提醒、考试提醒与桌面课表小插件'),
                  _bullet(scheme, '教务自动登录'),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('关于你的信息',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Text(
                            '教务、校园卡、课表和提醒信息只保存在你的手机本地；'
                            '充值时由学校一卡通官方收银台完成支付；'
                            '检查更新会向 GitHub 请求公开版本信息。'
                            '本应用不读取短信、通讯录、位置、相册或设备硬件标识；'
                            '仅在你开启上课提醒时申请通知权限。',
                            style: TextStyle(fontSize: 13, height: 1.65, color: scheme.outline),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 4,
                            children: [
                              _link(context, '《用户协议》', userAgreementText),
                              Text('和', style: TextStyle(fontSize: 13, color: scheme.outline)),
                              _link(context, '《隐私政策》', privacyPolicyText),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            AppInfo.unofficial,
                            style: TextStyle(fontSize: 11.5, height: 1.5, color: scheme.outline),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
              child: Column(
                children: [
                  InkWell(
                    onTap: _busy ? null : () => setState(() => _agreed = !_agreed),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: _agreed,
                            onChanged: _busy ? null : (v) => setState(() => _agreed = v ?? false),
                          ),
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Text(
                                '我已阅读并同意《用户协议》和《隐私政策》',
                                style: TextStyle(fontSize: 13, height: 1.4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _continue,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('同意并继续'),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : widget.onDisagree,
                    child: const Text('不同意并退出'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bullet(ColorScheme scheme, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline_rounded, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      );

  Widget _link(BuildContext context, String text, String content) => InkWell(
        onTap: () => _open(text.replaceAll('《', '').replaceAll('》', ''), content),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}
