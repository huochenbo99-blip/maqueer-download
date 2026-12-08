import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app_state.dart';
import '../ecard/recharge_page.dart';
import 'ecard_bills_page.dart';

class EcardPage extends StatefulWidget {
  final AppState state;
  const EcardPage({super.key, required this.state});

  @override
  State<EcardPage> createState() => _EcardPageState();
}

class _EcardPageState extends State<EcardPage> {
  final _account = TextEditingController();
  final _password = TextEditingController();
  String _loginType = 'sno';
  bool _binding = false;
  bool _loadingCode = false;
  String _error = '';

  List<String> _codes = [];
  int _index = 0;
  int _expires = 0;
  bool _showQr = true;
  Timer? _timer;
  int _countdown = 0;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _account.text = s.card?.sno ?? s.student?.id ?? '';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _account.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _bind() async {
    final account = _account.text.trim();
    final password = _password.text.trim();
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请填写学号和校园卡密码');
      return;
    }
    if (!RegExp(r'^\d+$').hasMatch(password)) {
      setState(() => _error = '目前只支持纯数字的校园卡密码');
      return;
    }
    setState(() {
      _binding = true;
      _error = '';
    });
    try {
      await s.bindEcard(account, password, loginType: _loginType);
      _password.clear();
      await _loadCode();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _binding = false);
    }
  }

  Future<void> _loadCode() async {
    if (_loadingCode) return;
    setState(() {
      _loadingCode = true;
      _error = '';
    });
    try {
      final r = await s.barcodes();
      if (!mounted) return;
      setState(() {
        _codes = r.codes;
        _index = _index % (r.codes.isEmpty ? 1 : r.codes.length);
        _expires = r.expires;
        _countdown = r.expires;
      });
      _startTimer();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingCode = false);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (_expires <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _countdown = _countdown > 0 ? _countdown - 1 : 0);
      if (_countdown == 0) {
        t.cancel();
        _loadCode();
      }
    });
  }

  Future<void> _refreshBalance() async {
    try {
      await s.refreshCard();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('刷新失败：$e')));
      }
    }
  }

  Future<void> _openRecharge() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RechargePage(state: s)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openBills() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EcardBillsPage(state: s)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _unbind() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('解绑校园卡'),
        content: const Text('将删除本机保存的校园卡密码和登录状态。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            child: const Text('解绑'),
          ),
        ],
      ),
    );
    if (ok == true) {
      _timer?.cancel();
      await s.unbindEcard();
      setState(() {
        _codes = [];
        _error = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('校园卡'),
            actions: [
              if (s.ecardBound)
                IconButton(onPressed: _refreshBalance, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          body: s.ecardBound ? _bound(context) : _bindForm(context),
        );
      },
    );
  }

  Widget _bindForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.credit_card_rounded, color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('绑定校园卡', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '使用学号和校园卡支付密码登录，密码只保存在本机安全存储里。',
                  style: TextStyle(fontSize: 13, color: scheme.outline, height: 1.5),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _account,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '学号 / 身份证号',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '校园卡密码（六位数字）',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'sno', label: Text('学号')),
                    ButtonSegment(value: 'id', label: Text('身份证号')),
                  ],
                  selected: {_loginType},
                  onSelectionChanged: (v) => setState(() => _loginType = v.first),
                ),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(_error, style: TextStyle(color: scheme.error, fontSize: 13)),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _binding ? null : _bind,
                    child: _binding
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('绑定并显示付款码'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '提示：校园卡平台同一时间只允许一台设备登录。如果在公众号或其他 App 里登录过，这里需要重新登录一次。',
          style: TextStyle(fontSize: 12, color: scheme.outline, height: 1.6),
        ),
      ],
    );
  }

  Widget _bound(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = _codes.isEmpty ? '' : _codes[_index % _codes.length];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        _balanceCard(context, scheme),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _openRecharge,
                icon: const Icon(Icons.add_card_rounded, size: 19),
                label: const Text('充值'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _openBills,
                icon: const Icon(Icons.receipt_long_outlined, size: 19),
                label: const Text('账单'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('扫码支付', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    if (_expires > 0)
                      Text('${_countdown > 0 ? _countdown : _expires} 秒后刷新',
                          style: TextStyle(fontSize: 12, color: scheme.outline)),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('向商家出示付款码', style: TextStyle(fontSize: 12, color: scheme.outline)),
                ),
                const SizedBox(height: 16),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('二维码')),
                    ButtonSegment(value: false, label: Text('条形码')),
                  ],
                  selected: {_showQr},
                  onSelectionChanged: (v) => setState(() => _showQr = v.first),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FB),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      if (_loadingCode && code.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(30),
                          child: CircularProgressIndicator(),
                        )
                      else if (code.isEmpty)
                        GestureDetector(
                          onTap: _loadCode,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Column(
                              children: [
                                Icon(Icons.qr_code_2_rounded, size: 64, color: scheme.outline),
                                const SizedBox(height: 10),
                                const Text('点击获取付款码'),
                              ],
                            ),
                          ),
                        )
                      else if (_showQr)
                        QrImageView(data: code, size: 230, backgroundColor: Colors.white)
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: BarcodeWidget(
                            barcode: Barcode.code128(),
                            data: code,
                            width: 330,
                            height: 96,
                            drawText: false,
                            color: Colors.black,
                          ),
                        ),
                      if (_error.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(_error,
                              textAlign: TextAlign.center, style: TextStyle(color: scheme.error, fontSize: 12)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _codes.length > 1
                            ? () => setState(() => _index = (_index + 1) % _codes.length)
                            : null,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('换一个码'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _loadingCode ? null : _loadCode,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('刷新付款码'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '付款码是动态支付凭证，仅限本人使用，请勿截图或转发。页面内每分钟自动刷新。',
                  style: TextStyle(fontSize: 11.5, color: scheme.outline, height: 1.6),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: Icon(Icons.link_off_rounded, color: scheme.error),
            title: Text('解绑校园卡', style: TextStyle(color: scheme.error)),
            subtitle: const Text('删除本机保存的密码和登录状态'),
            onTap: _unbind,
          ),
        ),
      ],
    );
  }

  Widget _balanceCard(BuildContext context, ColorScheme scheme) {
    final c = s.card!;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [scheme.primary, const Color(0xFF1F5B3A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, color: Colors.white70),
              const SizedBox(width: 8),
              Text(c.cardName.isEmpty ? '校园卡余额' : c.cardName,
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const Spacer(),
              Text('卡号 ${c.account}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '¥ ${c.balance.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w700, height: 1),
          ),
          const SizedBox(height: 12),
          Text('${c.name} · ${c.sno}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
          if (c.accinfo.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: c.accinfo
                  .map((a) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('${a.name} ¥${a.balance.toStringAsFixed(2)}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
