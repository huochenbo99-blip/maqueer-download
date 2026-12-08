import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ecard/ecard_service.dart';

/// 学校一卡通官方收银台（POST 表单进入），支付完成后返回 true。
class RechargeWebViewPage extends StatefulWidget {
  final RechargeRequest request;
  final double amount;
  final String cardAccount;

  const RechargeWebViewPage({
    super.key,
    required this.request,
    required this.amount,
    required this.cardAccount,
  });

  @override
  State<RechargeWebViewPage> createState() => _RechargeWebViewPageState();
}

class _RechargeWebViewPageState extends State<RechargeWebViewPage> {
  static const _native = MethodChannel('henau/native');

  InAppWebViewController? _controller;
  bool _loading = true;
  bool _finished = false;
  String _error = '';

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final ok = await _native.invokeMethod<bool>('openUrl', {'url': url});
      if (ok == true) return;
    } catch (_) {}
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _afterLoad(InAppWebViewController controller, WebUri? url) async {
    if (!mounted) return;
    setState(() => _loading = false);
    final u = url?.toString() ?? '';
    if (_finished) return;
    if (u.contains('payResult') || u.contains('payment/result') || u.contains('payment/result.jsp')) {
      setState(() => _finished = true);
      return;
    }
    try {
      final text = await controller.evaluateJavascript(
        source: "document.body ? document.body.innerText : ''",
      );
      if (text is String &&
          (text.contains('支付成功') || text.contains('充值成功') || text.contains('缴费成功'))) {
        if (mounted) setState(() => _finished = true);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = Uint8List.fromList(utf8.encode(widget.request.body));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.of(context).pop(_finished);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('充值 ¥${widget.amount.toStringAsFixed(2)}'),
          leading: IconButton(
            onPressed: () => Navigator.of(context).pop(_finished),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          actions: [
            IconButton(
              tooltip: '刷新',
              onPressed: _controller == null ? null : () => _controller!.reload(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error.isNotEmpty)
              Container(
                width: double.infinity,
                color: scheme.errorContainer,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  _error,
                  style: TextStyle(color: scheme.onErrorContainer, fontSize: 12.5),
                ),
              ),
            Expanded(
              child: InAppWebView(
                initialUrlRequest: URLRequest(
                  url: WebUri(widget.request.url),
                  method: 'POST',
                  headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
                  body: body,
                ),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  useHybridComposition: true,
                  supportMultipleWindows: false,
                  mediaPlaybackRequiresUserGesture: false,
                  userAgent:
                      'Mozilla/5.0 (Linux; Android 13; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) '
                      'Chrome/131.0.0.0 Mobile Safari/537.36 synjonesApp/2.0.0',
                ),
                onWebViewCreated: (controller) => _controller = controller,
                onLoadStart: (_, _) {
                  if (mounted) setState(() => _loading = true);
                },
                onLoadStop: _afterLoad,
                onReceivedError: (_, request, error) {
                  if (!mounted || request.isForMainFrame != true) return;
                  setState(() {
                    _loading = false;
                    _error = '页面加载失败：${error.description}';
                  });
                },
                shouldOverrideUrlLoading: (controller, action) async {
                  final url = action.request.url?.toString() ?? '';
                  final uri = Uri.tryParse(url);
                  if (uri == null) return NavigationActionPolicy.ALLOW;
                  final scheme = uri.scheme.toLowerCase();
                  if (scheme != 'http' && scheme != 'https' && scheme != 'about' && scheme != 'data') {
                    await _openExternal(url);
                    return NavigationActionPolicy.CANCEL;
                  }
                  return NavigationActionPolicy.ALLOW;
                },
              ),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: _finished
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F3ED),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, color: Color(0xFF2F7D4F)),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              '支付流程已结束，请确认校园卡余额。',
                              style: TextStyle(fontSize: 13, color: Color(0xFF1F5B3A)),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text('完成'),
                          ),
                        ],
                      ),
                    )
                  : Text(
                      '支付由学校一卡通官方收银台完成。付款后请回到本页，成功会自动提示。',
                      style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.outline),
                      textAlign: TextAlign.center,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
