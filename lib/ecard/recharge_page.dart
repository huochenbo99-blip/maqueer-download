import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../core/models.dart';
import '../ecard/ecard_service.dart';
import 'recharge_webview_page.dart';

class RechargePage extends StatefulWidget {
  final AppState state;
  const RechargePage({super.key, required this.state});

  @override
  State<RechargePage> createState() => _RechargePageState();
}

class _RechargePageState extends State<RechargePage> {
  final _custom = TextEditingController();
  EcardFeeItem _fee = const EcardFeeItem();
  bool _loadingConfig = true;
  bool _submitting = false;
  bool _customMode = false;
  double? _selected = 100;
  String _error = '';

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _custom.addListener(_onCustomChanged);
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _onCustomChanged() {
    final v = double.tryParse(_custom.text.trim());
    setState(() {
      _selected = v;
      _customMode = true;
    });
  }

  Future<void> _loadConfig() async {
    try {
      final fee = await s.rechargeConfig();
      if (!mounted) return;
      setState(() {
        _fee = fee;
        if (_selected != null && (_selected! < fee.minAmount || _selected! > fee.maxAmount)) {
          _selected = fee.presets.isNotEmpty ? fee.presets.first : fee.minAmount;
        }
      });
    } catch (_) {
      // 配置读取失败时使用默认面额，真正下单时仍会校验
    } finally {
      if (mounted) setState(() => _loadingConfig = false);
    }
  }

  double? get _amount {
    if (_customMode) return double.tryParse(_custom.text.trim());
    return _selected;
  }

  Future<void> _submit() async {
    final amount = _amount;
    if (amount == null || amount <= 0) {
      setState(() => _error = '请输入正确的充值金额');
      return;
    }
    if (amount < _fee.minAmount) {
      setState(() => _error = '最低充值 ¥${_fee.minAmount.toStringAsFixed(2)}');
      return;
    }
    if (amount > _fee.maxAmount) {
      setState(() => _error = '单次最多充值 ¥${_fee.maxAmount.toStringAsFixed(2)}');
      return;
    }
    final card = s.card;
    if (card == null) {
      setState(() => _error = '请先绑定校园卡');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认充值'),
        content: Text(
          '即将充值 ¥${amount.toStringAsFixed(2)} 到校园卡账户 ${card.rechargeAccount}。\n\n'
          '下一步会打开学校一卡通官方收银台，支付在官方页面完成，麻雀儿不接触你的支付信息。',
          style: const TextStyle(height: 1.55),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('去支付')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      final req = await s.prepareRecharge(amount);
      if (!mounted) return;
      final paid = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => RechargeWebViewPage(
            request: req,
            amount: amount,
            cardAccount: card.account,
          ),
        ),
      );
      if (paid == true) {
        try {
          await s.refreshCard();
        } catch (_) {}
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('支付流程已完成，余额刷新中')),
          );
        }
      }
    } on EcardException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final card = s.card;
    return Scaffold(
      appBar: AppBar(title: const Text('校园卡充值')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 130),
        children: [
          _balanceCard(scheme, card),
          const SizedBox(height: 18),
          Row(
            children: [
              const Text('充值金额', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(
                '单次 ¥${_fee.minAmount.toStringAsFixed(2)} - ¥${_fee.maxAmount.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 11.5, color: scheme.outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loadingConfig)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final p in _fee.presets)
                  _amountChip(scheme, p, selected: !_customMode && _selected == p),
                _customChip(scheme),
              ],
            ),
          if (_customMode) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _custom,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: const InputDecoration(
                labelText: '自定义金额（元）',
                prefixIcon: Icon(Icons.edit_outlined),
              ),
            ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_error, style: TextStyle(color: scheme.onErrorContainer, fontSize: 13)),
            ),
          ],
          const SizedBox(height: 22),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: scheme.primary),
                      const SizedBox(width: 8),
                      const Text('官方收银台', style: TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '充值会跳转到学校一卡通平台的支付页面，支持微信/支付宝等学校已开通的渠道。'
                    '请在支付前核对卡号和金额；支付成功后回到麻雀儿即可看到新余额。',
                    style: TextStyle(fontSize: 12.5, color: scheme.outline, height: 1.6),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_amount == null ? '去支付' : '去支付 ¥${_amount!.toStringAsFixed(2)}'),
          ),
        ),
      ),
    );
  }

  Widget _balanceCard(ColorScheme scheme, EcardCard? card) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [scheme.primary, const Color(0xFF1F5B3A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('当前余额', style: TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 8),
          Text(
            card == null ? '--' : '¥ ${card.balance.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700, height: 1),
          ),
          const SizedBox(height: 10),
          Text(
            card == null ? '未绑定校园卡' : '${card.name} · 卡号 ${card.account}',
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _amountChip(ColorScheme scheme, double amount, {required bool selected}) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _customMode = false;
        _selected = amount;
        _custom.clear();
        _error = '';
      }),
      child: Container(
        width: 96,
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? scheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? scheme.primary : const Color(0xFFE3E7EC)),
        ),
        child: Text(
          '¥${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)}',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : scheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _customChip(ColorScheme scheme) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _customMode = true;
        _selected = null;
        _error = '';
      }),
      child: Container(
        width: 96,
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _customMode ? scheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _customMode ? scheme.primary : const Color(0xFFE3E7EC)),
        ),
        child: Text(
          '自定义',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: _customMode ? Colors.white : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
