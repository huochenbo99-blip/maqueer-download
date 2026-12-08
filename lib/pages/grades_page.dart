import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/models.dart';
import '../core/storage.dart';
import '../jw/jw_account_login_page.dart';
import '../jw/jw_service.dart';

class GradesPage extends StatefulWidget {
  final AppState state;
  const GradesPage({super.key, required this.state});

  @override
  State<GradesPage> createState() => _GradesPageState();
}

class _Row {
  final String semester;
  final String code;
  final String name;
  final double credits;
  final String category;
  final String level;
  final String score;

  const _Row({
    required this.semester,
    required this.code,
    required this.name,
    required this.credits,
    required this.category,
    required this.level,
    required this.score,
  });

  double? get numericScore => double.tryParse(score.replaceAll('%', '').trim());
}

class _GradesPageState extends State<GradesPage> {
  bool _loading = true;
  bool _authExpired = false;
  String? _error;
  List<_Row> _rows = [];

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _grade {
    final g = s.student?.grade ?? '';
    if (g.isNotEmpty) return g;
    final id = s.student?.id ?? '';
    return id.length >= 4 ? id.substring(0, 4) : '';
  }

  Future<void> _load() async {
    if (!s.jwBound) {
      // 没有登录态时先用本机保存的账号自动登录，不再要求用户去「我的」手动登录。
      final ok = await s.trySilentRelogin();
      if (!ok) {
        if (mounted) setState(() => _loading = false);
        return;
      }
    }
    setState(() {
      _loading = true;
      _authExpired = false;
      _error = null;
    });
    var svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      List<GradeItem> levels;
      List<ScoreDetail> scores;
      try {
        (levels, scores) = await _fetchGrades(svc);
      } on JwException catch (e) {
        if (e.code != 'JW_AUTH' || !await s.trySilentRelogin()) rethrow;
        // 会话已自动续上，换用新 Cookie 重试一次。
        svc.close();
        svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
        (levels, scores) = await _fetchGrades(svc);
      }
      if (levels.isEmpty && scores.isEmpty) {
        throw JwException('没有查询到成绩');
      }
      setState(() => _rows = _merge(levels, scores));
    } on JwException catch (e) {
      if (!mounted) return;
      setState(() {
        _authExpired = e.code == 'JW_AUTH';
        _error = e.toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (svc.cookieMap.isNotEmpty) {
        await AppStorage.setJwCookies(svc.cookieMap);
      }
      svc.close();
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<(List<GradeItem>, List<ScoreDetail>)> _fetchGrades(JwService svc) async {
    final levels = await svc.grades(grade: _grade, semesterCode: s.semester);
    final scores = await svc.scoreDetail(grade: _grade);
    return (levels, scores);
  }

  Future<void> _relogin() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => JwAccountLoginPage(state: s, auto: true)),
    );
    if (ok == true) _load();
  }

  List<_Row> _merge(List<GradeItem> levels, List<ScoreDetail> scores) {
    final scoreByCode = <String, ScoreDetail>{};
    final scoreByName = <String, ScoreDetail>{};
    for (final d in scores) {
      if (d.code.isNotEmpty) scoreByCode[d.code] = d;
      scoreByName[d.name] = d;
    }
    final out = <_Row>[];
    final used = <ScoreDetail>{};
    for (final g in levels) {
      final d = scoreByCode[g.code] ?? scoreByName[g.name];
      if (d != null) used.add(d);
      out.add(_Row(
        semester: (d?.semester.isNotEmpty ?? false) ? d!.semester : g.semester,
        code: g.code.isNotEmpty ? g.code : (d?.code ?? ''),
        name: g.name.isNotEmpty ? g.name : (d?.name ?? ''),
        credits: g.credits > 0 ? g.credits : (d?.credits ?? 0),
        category: g.category.isNotEmpty ? g.category : (d?.category ?? ''),
        level: g.grade,
        score: d?.score ?? '',
      ));
    }
    for (final d in scores) {
      if (used.contains(d)) continue;
      out.add(_Row(
        semester: d.semester,
        code: d.code,
        name: d.name,
        credits: d.credits,
        category: d.category,
        level: '',
        score: d.score,
      ));
    }
    out.sort((a, b) {
      final c = b.semester.compareTo(a.semester);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('成绩'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: !s.jwBound
          ? _needLogin(context)
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _errorView(scheme)
                  : _rows.isEmpty
                      ? Center(child: Text('暂无成绩', style: TextStyle(color: scheme.outline)))
                      : _list(scheme),
    );
  }

  Widget _needLogin(BuildContext context) => Center(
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
      );

  Widget _errorView(ColorScheme scheme) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _authExpired ? Icons.lock_clock_outlined : Icons.error_outline_rounded,
                color: _authExpired ? scheme.primary : scheme.error,
                size: 40,
              ),
              const SizedBox(height: 10),
              Text(
                _authExpired ? '教务登录已过期，重新登录后即可查看成绩' : _error!,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              if (_authExpired) ...[
                FilledButton(onPressed: _relogin, child: const Text('重新登录')),
                const SizedBox(height: 6),
                TextButton(onPressed: _load, child: const Text('重试')),
              ] else
                FilledButton.tonal(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );

  Widget _list(ColorScheme scheme) {
    final groups = <String, List<_Row>>{};
    for (final r in _rows) {
      groups.putIfAbsent(r.semester.isEmpty ? '未知学期' : r.semester, () => []).add(r);
    }
    final keys = groups.keys.toList();

    // 汇总：已修学分（只统计通过课程）+ 加权平均分
    double totalCredits = 0;
    double weighted = 0;
    double weightedCredits = 0;
    final seenCodes = <String>{};
    for (final r in _rows) {
      final key = r.code.isNotEmpty ? r.code : r.name;
      if (!seenCodes.add(key)) continue;
      if (!_passed(r)) continue;
      totalCredits += r.credits;
      final n = r.numericScore;
      if (n != null && r.credits > 0) {
        weighted += n * r.credits;
        weightedCredits += r.credits;
      }
    }
    final avg = weightedCredits > 0 ? weighted / weightedCredits : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Row(
              children: [
                _stat(scheme, '课程', '${seenCodes.length}'),
                _stat(scheme, '已修学分', totalCredits.toStringAsFixed(totalCredits % 1 == 0 ? 0 : 1)),
                _stat(scheme, '加权平均', avg == null ? '—' : avg.toStringAsFixed(1)),
              ],
            ),
          ),
        ),
        for (final k in keys) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(k, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < groups[k]!.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  _gradeTile(groups[k]![i], scheme),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _stat(ColorScheme scheme, String label, String value) => Expanded(
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11.5, color: scheme.outline)),
          ],
        ),
      );

  Widget _gradeTile(_Row item, ColorScheme scheme) {
    final color = switch (item.level.isNotEmpty ? item.level : _levelFromScore(item.numericScore)) {
      '优秀' => const Color(0xFF2E7D4F),
      '良好' => const Color(0xFF2B5C9B),
      '中等' => const Color(0xFF8A5A2B),
      '及格' => const Color(0xFF6F651F),
      '不及格' => scheme.error,
      _ => scheme.outline,
    };
    final hasScore = item.score.isNotEmpty;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
      subtitle: Text(
        '${item.credits.toStringAsFixed(item.credits % 1 == 0 ? 0 : 1)} 学分'
        '${item.category.isEmpty ? '' : ' · ${item.category}'}',
        style: TextStyle(fontSize: 12, color: scheme.outline),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasScore)
            Text(
              item.score,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          if (hasScore && item.level.isNotEmpty) const SizedBox(width: 8),
          if (item.level.isNotEmpty || !hasScore)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                item.level.isEmpty ? '—' : item.level,
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  bool _passed(_Row r) {
    if (r.level.contains('不及格') || r.level.contains('未通过')) return false;
    final n = r.numericScore;
    if (n != null) return n >= 60;
    return true;
  }

  String _levelFromScore(double? n) {
    if (n == null) return '';
    if (n >= 90) return '优秀';
    if (n >= 80) return '良好';
    if (n >= 70) return '中等';
    if (n >= 60) return '及格';
    return '不及格';
  }
}
