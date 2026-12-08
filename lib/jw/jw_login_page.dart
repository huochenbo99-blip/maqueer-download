import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../app_state.dart';
import '../core/storage.dart';

class JwLoginPage extends StatefulWidget {
  final AppState state;

  /// 会话过期时传入 true：若已保存账号密码，会在页面加载后自动填写并提交。
  final bool auto;

  const JwLoginPage({super.key, required this.state, this.auto = false});

  @override
  State<JwLoginPage> createState() => _JwLoginPageState();
}

class _JwLoginPageState extends State<JwLoginPage> {
  InAppWebViewController? _controller;
  bool _finishing = false;
  bool _autoTried = false;
  bool _busy = false;
  Timer? _autoTimer;

  Future<void> _finish({bool auto = false}) async {
    if (_finishing) return;
    _finishing = true;
    setState(() => _busy = true);
    try {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri('https://jw.henau.edu.cn'),
      );
      final map = <String, String>{};
      for (final c in cookies) {
        if (c.name.isNotEmpty) map[c.name] = c.value;
      }
      if (map.isEmpty) {
        _finishing = false;
        if (mounted) setState(() => _busy = false);
        if (!auto && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('还没有拿到登录凭证，请先在页面里登录')),
          );
        }
        return;
      }
      final ua = await _controller?.evaluateJavascript(source: 'navigator.userAgent');
      await widget.state.afterJwLogin(map, userAgent: ua?.toString());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      _finishing = false;
      if (!mounted) return;
      setState(() => _busy = false);
      if (!auto) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('登录校验失败：$e')));
      }
    }
  }

  /// 在登录页拦截登录动作，拿到学号密码，供「自动登录」使用。
  Future<void> _injectCaptureHook() async {
    await _controller?.evaluateJavascript(source: r'''
(function(){
  if (window.__maqueerHook) return;
  window.__maqueerHook = true;
  function grab(){
    try {
      var u = document.getElementById('username');
      var p = document.getElementById('password');
      if (u && p && u.value && p.value) {
        window.flutter_inappwebview.callHandler('jwCred', u.value, p.value);
      }
    } catch (e) {}
  }
  var orig = window.checkrand;
  if (typeof orig === 'function') {
    window.checkrand = function(){
      grab();
      return orig.apply(this, arguments);
    };
  }
  // 兜底：表单提交或点击登录按钮时也抓一次，不依赖页面提供 checkrand。
  document.addEventListener('submit', grab, true);
  document.addEventListener('click', function(e){
    var t = e.target;
    if (t && t.closest && t.closest('button,input[type=submit],a')) grab();
  }, true);
})();
''');
  }

  /// 有已保存的账号密码时自动填进登录表单；会话过期（auto）时还会直接提交，
  /// 实现免密重登。返回是否成功填入了表单。
  Future<bool> _fillSavedCredentials({required bool submit}) async {
    if (_autoTried) return false;
    String? account;
    String? password;
    try {
      if (!await AppStorage.hasJwCredentials) return false;
      account = await AppStorage.readJwAccount();
      password = await AppStorage.readJwPassword();
    } catch (_) {
      return false;
    }
    if (account == null || password == null) return false;
    if (!mounted) return false;
    final result = await _controller?.evaluateJavascript(source: '''
(function(){
  var u = document.getElementById('username');
  var p = document.getElementById('password');
  if (!u || !p) return false;
  u.value = ${jsonEncode(account)};
  p.value = ${jsonEncode(password)};
  // 青果登录页默认显示的是占位层，真实输入框是隐藏的；这里把真实输入框露出来。
  var u1 = document.getElementById('username1');
  var p1 = document.getElementById('password1');
  if (u1) { u1.style.display = 'none'; u.style.display = 'inline-block'; }
  if (p1) { p1.style.display = 'none'; p.style.display = 'inline-block'; }
  if (${submit ? 'true' : 'false'} && typeof checkrand === 'function') { checkrand(); }
  return true;
})();
''');
    if (result?.toString() != 'true') return false;
    _autoTried = true;
    if (!submit) return true;
    if (!mounted) return true;
    setState(() => _busy = true);
    _autoTimer?.cancel();
    _autoTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted || _finishing) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('自动登录未完成，请手动登录')),
      );
    });
    return true;
  }

  Future<void> _tryAutoLogin() async {
    if (!widget.auto) return;
    await _fillSavedCredentials(submit: true);
  }

  void _cancelAuto() {
    _autoTimer?.cancel();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.auto ? '重新登录教务' : '登录教务'),
        actions: [
          TextButton(
            onPressed: () => _finish(),
            child: const Text('完成'),
          ),
        ],
      ),
      body: Stack(
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri('https://jw.henau.edu.cn/cas/login.action')),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              useShouldOverrideUrlLoading: false,
              mediaPlaybackRequiresUserGesture: true,
            ),
            onWebViewCreated: (c) {
              _controller = c;
              c.addJavaScriptHandler(handlerName: 'jwCred', callback: (args) async {
                if (args.length < 2) return null;
                final account = args[0]?.toString() ?? '';
                final password = args[1]?.toString() ?? '';
                try {
                  await widget.state.rememberJwCredentials(account, password);
                } catch (_) {}
                return null;
              });
            },
            onLoadStop: (controller, url) async {
              final u = url?.toString() ?? '';
              if (u.contains('login.action') || u.contains('/cas/')) {
                await _injectCaptureHook();
                if (widget.auto) {
                  await _tryAutoLogin();
                } else {
                  // 手动登录时也把记住的账号密码填好，点一下即可登录。
                  await _fillSavedCredentials(submit: false);
                }
              }
              // 登录成功后通常会跳到 /frame/ 下的主页；自动尝试一次
              if (u.contains('/frame/') && !u.contains('login.action')) {
                _autoTimer?.cancel();
                await _finish(auto: true);
              }
            },
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .28),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                          const SizedBox(height: 14),
                          Text(widget.auto ? '正在自动登录…' : '正在同步教务数据…'),
                          if (widget.auto && !_finishing) ...[
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: _cancelAuto,
                              child: const Text('改为手动登录'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }
}
