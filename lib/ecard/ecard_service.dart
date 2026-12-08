import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../core/models.dart';

class EcardException implements Exception {
  final String message;
  final String code;
  EcardException(this.message, {this.code = 'ECARD_ERROR'});
  @override
  String toString() => message;
}

class EcardSession {
  final String token;
  final DateTime expiresAt;
  final String name;
  final String sno;
  final String uuid;
  const EcardSession({
    required this.token,
    required this.expiresAt,
    required this.name,
    required this.sno,
    required this.uuid,
  });
}

class EcardBarcodes {
  final List<String> codes;
  final int expires;
  const EcardBarcodes({required this.codes, required this.expires});
}

/// 充值下单表单：由学校一卡通平台（新开普 charge-app）生成，POST 到
/// /charge/order/thirdOrder 后进入官方收银台。
class RechargeRequest {
  final String url;
  final Map<String, String> fields;
  const RechargeRequest({required this.url, required this.fields});

  String get body => fields.entries
      .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');
}

/// 学校一卡通（新开普 berserker 平台）
///
/// 登录（数字安全键盘）→ 查卡 → 取付款码。
/// 付款码参数已在 2026-11-09 用农宝小助手抓包确认：
///   account=卡号, payacc=accinfo.type 后缀（98489-000 -> 000）, paytype=1。
class EcardService {
  static const host = 'yktwx.henau.edu.cn';
  static const _origin = 'https://yktwx.henau.edu.cn';
  static const _ua = 'henau-helper';
  static const _basic =
      'bW9iaWxlX3NlcnZpY2VfcGxhdGZvcm06bW9iaWxlX3NlcnZpY2VfcGxhdGZvcm1fc2VjcmV0';

  final http.Client _client;
  EcardService([http.Client? client]) : _client = client ?? http.Client();

  Map<String, String> _headers({Map<String, String> extra = const {}}) => {
        'User-Agent': _ua,
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        'synaccesssource': 'h5',
        ...extra,
      };

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.https(host, path, query == null ? null : {...query, 'synAccessSource': 'h5'});

  Future<Map<String, dynamic>> _json(http.Response res) async {
    Map<String, dynamic> json;
    try {
      json = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw EcardException('一卡通返回异常（HTTP ${res.statusCode}）');
    }
    if (json['code'] == 401) {
      throw EcardException((json['message'] ?? '登录已失效，请重新登录').toString(), code: 'ECARD_AUTH');
    }
    return json;
  }

  /// 1. 数字安全键盘
  Future<({String uuid, String alphabet})> _keyboard() async {
    final res = await _client.get(
      _uri('/berserker-secure/keyboard', {'type': 'Number', 'order': '0'}),
      headers: _headers(extra: {'Authorization': 'Basic $_basic'}),
    );
    final json = await _json(res);
    final data = (json['data'] as Map?)?.cast<String, dynamic>() ?? {};
    final uuid = (data['uuid'] ?? '').toString();
    final alphabet = (data['numberKeyboard'] ?? '').toString();
    if (uuid.isEmpty || alphabet.length < 10) {
      throw EcardException('获取安全键盘失败');
    }
    return (uuid: uuid, alphabet: alphabet);
  }

  String _mapPassword(String password, String alphabet) {
    final out = StringBuffer();
    for (final ch in password.split('')) {
      final d = int.tryParse(ch);
      if (d == null || d < 0 || d > 9) {
        throw EcardException('目前只支持纯数字的一卡通密码', code: 'ECARD_NON_DIGIT');
      }
      out.write(alphabet[d]);
    }
    return out.toString();
  }

  /// 登录一卡通，返回令牌（约 70 天有效）
  Future<EcardSession> login(String account, String password, {String loginType = 'sno'}) async {
    final kb = await _keyboard();
    final mapped = _mapPassword(password, kb.alphabet);

    final body = {
      'username': account,
      'password': '$mapped\$1\$${kb.uuid}',
      'grant_type': 'password',
      'scope': 'all',
      'loginFrom': 'h5',
      'logintype': loginType == 'id' ? 'id' : 'sno',
      'device_token': 'h5',
      'synAccessSource': 'h5',
    };

    final res = await _client.post(
      _uri('/berserker-auth/oauth/token'),
      headers: _headers(extra: {
        'Authorization': 'Basic $_basic',
        'Content-Type': 'application/x-www-form-urlencoded',
        'Origin': _origin,
        'Referer': '$_origin/plat/login?synAccessSource=h5&loginFrom=h5&type=login',
      }),
      body: body,
    );

    Map<String, dynamic> json;
    try {
      json = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw EcardException('一卡通账号或密码错误');
    }
    final token = (json['access_token'] ?? '').toString();
    if (token.isEmpty) {
      throw EcardException((json['message'] ?? json['error_description'] ?? '一卡通账号或密码错误').toString());
    }
    final seconds = int.tryParse((json['expires_in'] ?? '').toString()) ?? 0;
    return EcardSession(
      token: token,
      expiresAt: DateTime.now().add(Duration(seconds: seconds > 0 ? seconds : 60 * 24 * 3600)),
      name: (json['name'] ?? '').toString(),
      sno: (json['sno'] ?? '').toString(),
      uuid: (json['uuid'] ?? '').toString(),
    );
  }

  Map<String, String> _auth(String token) => {
        'Authorization': 'bearer $token',
        'synjones-auth': 'bearer $token',
      };

  /// 2. 查卡与余额
  Future<EcardCard> queryCard(String token) async {
    final res = await _client.get(
      _uri('/berserker-app/ykt/tsm/queryCard'),
      headers: _headers(extra: _auth(token)),
    );
    final json = await _json(res);
    final data = (json['data'] as Map?)?.cast<String, dynamic>();
    final cards = (data?['card'] as List?) ?? const [];
    if (cards.isEmpty) {
      throw EcardException((json['msg'] ?? data?['errmsg'] ?? '查询卡信息失败').toString());
    }
    final c = (cards.first as Map).cast<String, dynamic>();
    final accinfo = ((c['accinfo'] as List?) ?? const [])
        .map((e) => EcardAccInfo.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    return EcardCard(
      account: (c['account'] ?? '').toString(),
      name: (c['name'] ?? '').toString(),
      cardName: (c['card_name'] ?? '').toString(),
      balance: ((c['elec_accamt'] ?? 0) as num).toDouble() / 100,
      cardBalance: ((c['db_balance'] ?? 0) as num).toDouble() / 100,
      unsettle: ((c['unsettle_amount'] ?? 0) as num).toDouble() / 100,
      sno: (c['sno'] ?? '').toString(),
      cardtype: (c['cardtype'] ?? '').toString(),
      accinfo: accinfo,
    );
  }

  /// 3. 取付款码（多个码 + 有效期秒数）
  Future<EcardBarcodes> getBarcodes(String token, EcardCard card) async {
    final res = await _client.get(
      _uri('/berserker-app/ykt/tsm/batchGetBarCodeGet', {
        'account': card.account,
        'payacc': card.payacc,
        'paytype': '1',
      }),
      headers: _headers(extra: _auth(token)),
    );
    final json = await _json(res);
    final data = (json['data'] as Map?)?.cast<String, dynamic>();
    final retcode = (data?['retcode'] ?? '').toString();
    final codes = ((data?['barcode'] as List?) ?? const []).map((e) => e.toString()).toList();
    if (json['code'] != 200 || retcode != '0' || codes.isEmpty) {
      throw EcardException((data?['errmsg'] ?? json['msg'] ?? '获取付款码失败').toString(), code: 'ECARD_BARCODE');
    }
    return EcardBarcodes(codes: codes, expires: int.tryParse((data?['expires'] ?? 0).toString()) ?? 0);
  }

  // ---------------- 账单流水 ----------------

  /// 交易流水（农宝/一卡通 H5 同款接口）。
  /// type: 1=收入, 2=支出, null=全部。
  Future<EcardTurnoverPage> queryTurnover(
    String token,
    EcardCard card, {
    int page = 1,
    int size = 20,
    int? type,
  }) async {
    final query = <String, String>{
      'size': '$size',
      'current': '$page',
      if (type != null) 'type': '$type',
    };
    final res = await _client.get(
      _uri('/berserker-search/search/personal/turnover', query),
      headers: _headers(extra: _auth(token)),
    );
    final json = await _json(res);
    if (json['code'] != 200) {
      throw EcardException((json['message'] ?? json['msg'] ?? '查询账单失败').toString());
    }
    final data = (json['data'] as Map?)?.cast<String, dynamic>();
    final list = ((data?['records'] as List?) ?? const [])
        .map((e) => EcardTurnover.fromJson((e as Map).cast<String, dynamic>(), myAccount: card.account))
        .toList();
    return EcardTurnoverPage(
      records: list,
      total: int.tryParse('${data?['total'] ?? 0}') ?? 0,
      pages: int.tryParse('${data?['pages'] ?? 0}') ?? 0,
      current: int.tryParse('${data?['current'] ?? page}') ?? page,
    );
  }

  // ---------------- 充值 ----------------

  static const rechargeAppId = '56321';
  static const rechargeSecret = '0osTIhce7uPvDKHz6aa67bhCukaKoYl4';

  /// 从学校前端配置读取充值收费项目 ID（河南农大实测为 401）。
  Future<String> rechargeFeeItemId() async {
    try {
      final res = await _client.get(
        _uri('/berserker-app/frontInfo'),
        headers: _headers(),
      );
      final json = await _json(res);
      final data = (json['data'] as Map?)?.cast<String, dynamic>();
      final raw = (data?['getFrontConfig'] ?? '').toString();
      if (raw.isNotEmpty) {
        final cfg = jsonDecode(raw);
        if (cfg is Map) {
          final id = (cfg['recharge'] ?? '').toString();
          if (id.isNotEmpty) return id;
        }
      }
    } catch (_) {}
    return '401';
  }

  /// 收费项目限制（最低/最高金额、快捷金额）。
  Future<EcardFeeItem> feeItem(String token, String feeItemId) async {
    final res = await _client.get(
      _uri('/charge/feeitem/singleFeeitem', {'feeitemid': feeItemId}),
      headers: _headers(extra: _auth(token)),
    );
    final json = await _json(res);
    if (json['code'] != 200) {
      throw EcardException((json['message'] ?? json['msg'] ?? '读取充值配置失败').toString());
    }
    final item = (json['feeitem'] as Map?)?.cast<String, dynamic>() ??
        (json['data'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final min = double.tryParse('${item['retain_money'] ?? ''}') ?? 0.01;
    final max = double.tryParse('${item['maxmoney'] ?? ''}') ?? 1000;
    final layout = (item['layout'] ?? '').toString();
    final presets = layout
        .split(',')
        .map((e) => double.tryParse(e.trim()))
        .whereType<double>()
        .where((e) => e > 0)
        .toList();
    return EcardFeeItem(
      minAmount: min > 0 ? min : 0.01,
      maxAmount: max > 0 ? max : 1000,
      presets: presets.isEmpty ? const [20, 30, 50, 100, 200, 500] : presets,
    );
  }

  /// 生成官方收银台下单表单。
  ///
  /// 逆向自农宝小助手内置的 charge-app（2026-11）：
  /// 参数按 key 排序后拼 `k=v&`，末尾追加 SECRET_KEY，SHA-256 大写即 SIGN。
  Future<RechargeRequest> buildRechargeRequest(
    String token,
    EcardCard card,
    String amount, {
    required String feeItemId,
  }) async {
    final data = <String, String>{
      'feeitemid': feeItemId,
      'appid': rechargeAppId,
      'tranamt': amount,
      'source': 'app',
      'synjones-auth': 'bearer $token',
      'yktcard': card.rechargeAccount,
      'synAccessSource': 'h5',
      'abstracts': jsonEncode({'type': 'recharge'}),
      'APP_ID': rechargeAppId,
      'TIMESTAMP': _timestamp(),
      'SIGN_TYPE': 'SHA256',
      'NONCE': _nonce(),
    };
    data['SIGN'] = rechargeSign(data);
    return RechargeRequest(url: '$_origin/charge/order/thirdOrder', fields: data);
  }

  static String rechargeSign(Map<String, String> data) {
    final keys = data.keys.toList()..sort();
    final buf = StringBuffer();
    for (final k in keys) {
      if (k == 'SIGN' || k == 'SECRET_KEY') continue;
      final v = data[k];
      if (v == null || v.isEmpty) continue;
      buf.write('$k=$v&');
    }
    buf.write('SECRET_KEY=$rechargeSecret');
    return sha256.convert(utf8.encode(buf.toString())).toString().toUpperCase();
  }

  static String _timestamp() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${two(n.month)}${two(n.day)}${two(n.hour)}${two(n.minute)}${two(n.second)}';
  }

  static String _nonce() {
    const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
    final r = Random.secure();
    return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
