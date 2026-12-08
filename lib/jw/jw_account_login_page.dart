import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/storage.dart';
import '../jw/jw_service.dart';
import 'jw_login_page.dart';

/// 教务账号密码登录：在手机内直接完成 CAS 登录，不再依赖网页。
/// 登录失败或需要验证码时，可改用内置网页登录（[JwLoginPage]）。
class JwAccountLoginPage extends StatefulWidget {
  final AppState state;

  /// 会话过期时传入 true：若本机保存过账号密码，打开后自动重登。
  final bool auto;

  const JwAccountLoginPage({super.key, required this.state, this.auto = false});

  @override
  State<JwAccountLoginPage> createState() => _JwAccountLoginPageState();
}

class _JwAccountLoginPageState extends State<JwAccountLoginPage> {
  final _account = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  bool _autoTried = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _preload();
  }

  Future<void> _preload() async {
    try {
      final account = await AppStorage.readJwAccount() ?? '';
      final password = await AppStorage.readJwPassword() ?? '';
      if (!mounted) return;
      if (account.isNotEmpty) _account.text = account;
      if (password.isNotEmpty) _password.text = password;
      if (widget.auto && !_autoTried && account.isNotEmpty && password.isNotEmpty) {
        _autoTried = true;
        await _submit(auto: true);
      }
    } catch (_) {}
  }

  Future<void> _submit({bool auto = false}) async {
    if (_busy) return;
    final account = _account.text.trim();
    final password = _password.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入学号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.loginJw(account, password);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on JwException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (auto) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('自动登录未成功，请检查账号密码或改用网页登录')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '网络连接失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _webLogin() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => JwLoginPage(state: widget.state)),
    );
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.auto ? '重新登录教务' : '登录教务')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          const Text(
            '使用教务系统学号和密码登录。登录信息只保存在本机，'
            '可在「我的 → 教务 → 自动登录」中关闭或清除。',
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _account,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: '学号',
              prefixIcon: Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _password,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: '密码',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: TextStyle(color: scheme.error, fontSize: 13)),
          ],
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Text('登录'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy ? null : _webLogin,
            child: const Text('改用网页登录（需要验证码时）'),
          ),
        ],
      ),
    );
  }
}
