import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/models.dart';

class EcardBillsPage extends StatefulWidget {
  final AppState state;
  const EcardBillsPage({super.key, required this.state});

  @override
  State<EcardBillsPage> createState() => _EcardBillsPageState();
}

class _EcardBillsPageState extends State<EcardBillsPage> {
  final _scroll = ScrollController();
  final List<EcardTurnover> _items = [];
  int _type = 0; // 0=全部 1=收入 2=支出
  int _page = 1;
  int _pages = 1;
  bool _loading = false;
  bool _loadingMore = false;
  String _error = '';

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore || _page >= _pages) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 260) {
      _load();
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      setState(() {
        _loading = true;
        _error = '';
        _page = 1;
        _pages = 1;
        _items.clear();
      });
    } else {
      if (_page >= _pages) return;
      setState(() => _loadingMore = true);
    }
    try {
      final next = reset ? 1 : _page + 1;
      final result = await s.turnovers(
        page: next,
        size: 20,
        type: _type == 0 ? null : _type,
      );
      if (!mounted) return;
      setState(() {
        _page = result.current > 0 ? result.current : next;
        _pages = result.pages > 0 ? result.pages : 1;
        if (reset) _items.clear();
        _items.addAll(result.records);
        _error = '';
      });
      if (mounted && reset) {
        try {
          await s.refreshCard();
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _changeType(int type) async {
    if (_type == type) return;
    setState(() => _type = type);
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('账单流水'),
        actions: [
          IconButton(
            onPressed: _loading ? null : () => _load(reset: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _balanceBar(scheme),
          _filterBar(scheme),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: _content(context, scheme),
            ),
          ),
        ],
      ),
    );
  }

  Widget _balanceBar(ColorScheme scheme) {
    final c = s.card;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_rounded, color: scheme.onPrimaryContainer),
          const SizedBox(width: 10),
          Text(
            c == null ? '校园卡' : '${c.name} · 卡号 ${c.account}',
            style: TextStyle(fontSize: 13, color: scheme.onPrimaryContainer),
          ),
          const Spacer(),
          Text(
            c == null ? '--' : '¥ ${c.balance.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterBar(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('全部')),
          ButtonSegment(value: 2, label: Text('支出')),
          ButtonSegment(value: 1, label: Text('收入')),
        ],
        selected: {_type},
        onSelectionChanged: (v) => _changeType(v.first),
        showSelectedIcon: false,
      ),
    );
  }

  Widget _content(BuildContext context, ColorScheme scheme) {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error.isNotEmpty && _items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(30),
        children: [
          Icon(Icons.cloud_off_rounded, size: 46, color: scheme.outline),
          const SizedBox(height: 14),
          Text(_error, textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.tonal(
              onPressed: () => _load(reset: true),
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 90),
        children: [
          Icon(Icons.receipt_long_outlined, size: 52, color: scheme.outline),
          const SizedBox(height: 14),
          Center(child: Text(_type == 0 ? '还没有账单记录' : '没有符合条件的记录')),
        ],
      );
    }
    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 26),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        if (i >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        return _billTile(context, scheme, _items[i]);
      },
    );
  }

  Widget _billTile(BuildContext context, ColorScheme scheme, EcardTurnover t) {
    final color = t.income ? const Color(0xFF2F7D4F) : const Color(0xFFB03A48);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showDetail(context, scheme, t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  t.income ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: color,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [t.time, if (t.account.isNotEmpty) t.account].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: scheme.outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${t.income ? '+' : '-'}¥${t.amount.abs().toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color),
                  ),
                  if (t.balance > 0) ...[
                    const SizedBox(height: 3),
                    Text('余额 ${t.balance.toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 10.5, color: scheme.outline)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context, ColorScheme scheme, EcardTurnover t) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t.title,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                ),
                Text(
                  '${t.income ? '+' : '-'}¥${t.amount.abs().toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: t.income ? const Color(0xFF2F7D4F) : const Color(0xFFB03A48),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _row(Icons.schedule_rounded, '时间', t.time),
            if (t.account.isNotEmpty) _row(Icons.credit_card_rounded, '账户', t.account),
            if (t.payName.isNotEmpty) _row(Icons.payments_outlined, '支付方式', t.payName),
            if (t.remark.isNotEmpty && t.remark != t.title) _row(Icons.notes_rounded, '备注', t.remark),
            if (t.orderId.isNotEmpty) _row(Icons.tag_rounded, '订单号', t.orderId),
            if (t.balance > 0) _row(Icons.account_balance_wallet_outlined, '交易后余额', '¥${t.balance.toStringAsFixed(2)}'),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF8A9099)),
            const SizedBox(width: 10),
            SizedBox(width: 86, child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      );
}
