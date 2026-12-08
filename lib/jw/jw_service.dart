import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter/foundation.dart';

import '../core/models.dart';
import 'jkingo_des.dart';
import 'jw_parser.dart';

class JwLoginResult {
  final bool ok;
  final String status;
  final String message;
  const JwLoginResult({required this.ok, required this.status, required this.message});
}

class JwException implements Exception {
  final String message;
  final String code;
  JwException(this.message, {this.code = 'JW_ERROR'});
  @override
  String toString() => message;
}

class JwResponse {
  final int status;
  final Map<String, List<String>> headers;
  final Uint8List bytes;
  JwResponse(this.status, this.headers, this.bytes);

  String get text {
    final ct = (headers['content-type'] ?? const []).join(';').toLowerCase();
    final m = RegExp(r'''charset=["']?([\w-]+)''').firstMatch(ct);
    final charset = m?.group(1)?.toLowerCase() ?? '';
    final isJson = ct.contains('json');
    // 教务页面多数是 GBK 且不一定声明 charset；JSON 接口按 UTF-8。
    if (charset.contains('gb') || (charset.isEmpty && !isJson)) {
      try {
        return gbk.decode(bytes);
      } catch (_) {}
    }
    return utf8.decode(bytes, allowMalformed: true);
  }
}

/// 教务系统（金智 KingoSoft）。登录态由 WebView 登录后拿到的 Cookie 提供。
class JwService {
  static const host = 'jw.henau.edu.cn';
  static const origin = 'https://jw.henau.edu.cn';
  static const ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  final HttpClient _client;
  final Map<String, String> cookies;
  final String userAgent;

  JwService({Map<String, String> cookies = const {}, String? userAgent})
      : cookies = {...cookies},
        userAgent = (userAgent == null || userAgent.isEmpty) ? ua : userAgent,
        _client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 20)
          ..idleTimeout = const Duration(minutes: 2)
          // 教务是负载均衡：登录和后续请求尽量复用同一条连接，
          // 避免请求落到不同节点导致会话对不上（小程序云函数同款处理）。
          ..maxConnectionsPerHost = 1;

  void close() => _client.close(force: true);

  bool get hasSession => cookies.isNotEmpty;

  Map<String, String> get cookieMap => Map.unmodifiable(cookies);

  void _absorbCookies(HttpHeaders headers) {
    for (final sc in headers[HttpHeaders.setCookieHeader] ?? const <String>[]) {
      final first = sc.split(';').first;
      final i = first.indexOf('=');
      if (i > 0) cookies[first.substring(0, i).trim()] = first.substring(i + 1).trim();
    }
  }

  /// 手动跟随重定向，同时收集每一步的 Set-Cookie。
  Future<JwResponse> request(
    String method,
    String path, {
    String? body,
    Map<String, String> headers = const {},
    int maxRedirects = 5,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    var current = path;
    var currentMethod = method;
    var currentBody = body;

    for (var hop = 0; hop <= maxRedirects; hop++) {
      final uri = Uri.parse(current.startsWith('http') ? current : '$origin$current');
      final req = await _client.openUrl(currentMethod, uri).timeout(timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.userAgentHeader, userAgent);
      req.headers.set(HttpHeaders.acceptHeader,
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8');
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'zh-CN,zh;q=0.9');
      req.headers.set('Referer', '$origin/cas/login.action');
      headers.forEach(req.headers.set);
      if (cookies.isNotEmpty) {
        req.headers.set(HttpHeaders.cookieHeader,
            cookies.entries.map((e) => '${e.key}=${e.value}').join('; '));
      }
      if (currentBody != null) {
        req.headers.contentType =
            ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
        req.write(currentBody);
      }

      final res = await req.close().timeout(timeout);
      _absorbCookies(res.headers);
      final status = res.statusCode;
      final location = res.headers.value(HttpHeaders.locationHeader);
      if ([301, 302, 303, 307, 308].contains(status) && location != null && hop < maxRedirects) {
        await res.drain<void>();
        current = location;
        if (status == 303) {
          currentMethod = 'GET';
          currentBody = null;
        }
        continue;
      }
      final bytes = await consolidateHttpClientResponseBytes(res);
      final hdrs = <String, List<String>>{};
      res.headers.forEach((name, values) => hdrs[name] = values);
      return JwResponse(status, hdrs, bytes);
    }
    throw JwException('重定向次数过多');
  }

  Future<JwResponse> get(String path,
          {Map<String, String> headers = const {}, Duration? timeout}) =>
      request('GET', path, headers: headers, timeout: timeout ?? const Duration(seconds: 60));

  /// 教务会话过期时返回的是把页面跳回登录页的脚本，而不是 302。
  void _throwIfSessionExpired(JwResponse res) {
    if (res.text.contains('凭证已失效')) {
      throw JwException('教务登录已过期，请重新登录', code: 'JW_AUTH');
    }
  }

  Future<JwResponse> post(String path, Map<String, String> form,
          {Map<String, String> headers = const {}, Duration? timeout}) =>
      request('POST', path, body: form.entries
          .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
          .join('&'), headers: {
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'X-Requested-With': 'XMLHttpRequest',
        ...headers,
      }, timeout: timeout ?? const Duration(seconds: 120));

  // ---------- 账号密码登录（移植自小程序云函数，免 WebView） ----------
  //
  // 教务是金智 CAS：先取临时 DES 密钥，再用 DES 加密登录参数。
  // 登录与后续请求共用同一个 HttpClient，避免连接落到不同负载均衡节点
  // 导致会话对不上（鸿蒙上网页登录后取不到课表就是这个原因）。

  static String _md5Hex(String s) => md5.convert(utf8.encode(s)).toString();
  static String _b64(String s) => base64Encode(utf8.encode(s));

  static int _charType(int code) {
    if (code >= 48 && code <= 57) return 8; // 数字
    if (code >= 97 && code <= 122) return 4; // 小写
    if (code >= 65 && code <= 90) return 2; // 大写
    return 1;
  }

  Future<JwLoginResult> login(String username, String password, {String captcha = ''}) async {
    final page = await get('/cas/login.action');
    final html = page.text;
    final pageSid = RegExp(r'var\s+_sessionid\s*=\s*"([^"]*)"').firstMatch(html)?.group(1) ??
        RegExp(r'var\s+_ssessionid\s*=\s*"([^"]*)"').firstMatch(html)?.group(1) ??
        '';

    final timestamp = (await get('/frame/homepage?method=getTempNowtime')).text.trim();
    final deskey = (await get('/frame/homepage?method=getTempDeskey')).text.trim();
    if (deskey.isEmpty) {
      throw JwException('未获取到临时 DES 密钥', code: 'LOGIN_FAILED');
    }

    // 部分网络环境下服务端会在首个请求后轮换 JSESSIONID，以当前 cookie 为准。
    final sid = cookies['JSESSIONID'] ?? pageSid;
    if (sid.isEmpty) {
      throw JwException('登录页未解析出会话 ID', code: 'LOGIN_FAILED');
    }

    final userB64 = _b64('$username;;$sid');
    final pwdHash = _md5Hex(_md5Hex(password) + _md5Hex(captcha.toLowerCase()));
    var expression = 0;
    for (final code in password.codeUnits) {
      expression |= _charType(code);
    }
    final userzh = username.isNotEmpty &&
            password.toLowerCase().trim().contains(username.toLowerCase().trim())
        ? '1'
        : '0';

    final plain = '_u$captcha=$userB64'
        '&_p$captcha=$pwdHash'
        '&randnumber=$captcha'
        '&isPasswordPolicy=1'
        '&txt_mm_expression=$expression'
        '&txt_mm_length=${password.length}'
        '&txt_mm_userzh=$userzh'
        '&hid_flag=1&hidlag=1&hid_dxyzm=';

    final token = _md5Hex(_md5Hex(plain) + _md5Hex(timestamp));
    final params = _b64(JkingoDes.strEnc(plain, deskey));
    final body = 'params=$params&token=$token&timestamp=$timestamp&ssessionid=$sid&deskey=';

    final res = await request('POST', '/cas/logon.action', body: body, headers: {
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'X-Requested-With': 'XMLHttpRequest',
      'Accept': 'text/plain, */*; q=0.01',
    });

    final text = res.text;
    var status = '${res.status}';
    var message = text.length > 200 ? text.substring(0, 200) : text;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      status = '${json['status'] ?? ''}';
      message = (json['message'] ?? message).toString();
    } catch (_) {}
    return JwLoginResult(ok: status == '200', status: status, message: message);
  }

  // ---------- 用户信息 ----------
  Future<StudentInfo> studentInfo() async {
    final res = await get('/frame/desk/showUserInfo.action');
    final html = res.text;
    final idName = RegExp(r'\[(\d+)\]([^<(\s]+)\s*\(学生\)').firstMatch(html);
    final cls = RegExp('班级：([^&<]+)').firstMatch(html);
    final grade = RegExp('年级：([^&<]+)').firstMatch(html);
    final dept = RegExp(r'院\(系\)/部：([^&<]+)').firstMatch(html);
    final major = RegExp('专业：([^&<]+)').firstMatch(html);
    final info = StudentInfo(
      id: idName?.group(1) ?? '',
      name: idName?.group(2) ?? '',
      className: cls?.group(1)?.trim() ?? '',
      grade: grade?.group(1)?.trim() ?? '',
      dept: dept?.group(1)?.trim() ?? '',
      major: major?.group(1)?.trim() ?? '',
    );
    if (info.id.isEmpty && info.name.isEmpty) {
      throw JwException('教务登录已过期，请重新登录', code: 'JW_AUTH');
    }
    return info;
  }

  // ---------- 学期 ----------
  Future<List<Semester>> semesters() async {
    final res = await post('/frame/droplist/getDropLists.action', {
      'comboBoxName': 'Ms_KBBP_FBXQLLJXAP',
      'paramValue': '',
      'isYXB': '0',
      'isCDDW': '0',
      'isSXJD': '0',
      'isXQ': '0',
    }, headers: {'Accept': 'application/json, text/javascript, */*; q=0.01'});
    final list = jsonDecode(res.text) as List;
    return list
        .map((e) => Semester(
              code: (e['code'] ?? '').toString(),
              name: (e['name'] ?? '').toString(),
            ))
        .toList();
  }

  // ---------- 个人选课（无需验证码） ----------
  Future<List<Course>> selectionCourses() async {
    final res = await get('/student/wsxk.zxjg.jsp?menucode=S2020302', headers: {
      'Referer': '$origin/frame/jw/teacherstudentmenu.jsp?menucode=S20203',
    });
    if (res.text.contains('请登录') || res.text.contains('login.action')) {
      throw JwException('教务登录已过期，请重新登录', code: 'JW_AUTH');
    }
    return parseSelection(res.text);
  }

  // ---------- 验证码 ----------
  Future<Uint8List> captcha([int seed = 1]) async {
    final res = await get('/cas/genValidateCode?dateTime=$seed', headers: {
      'Referer': '$origin/public/dykb.kckb.html',
      'Accept': 'image/*,*/*;q=0.8',
    });
    return res.bytes;
  }

  // ---------- 课表（兜底：课程课表 + 验证码） ----------
  Future<List<Course>> timetableCourses({
    required String className,
    required String semesterCode,
    required String captcha,
  }) async {
    final parts = semesterCode.split(',');
    final xn = parts[0];
    final xqM = parts.length > 1 ? parts[1] : '0';
    final xn1 = (int.tryParse(xn) ?? 0) + 1;
    final semList = await semesters().catchError((_) => <Semester>[]);
    var semesterName = '';
    for (final s in semList) {
      if (s.code == semesterCode) semesterName = s.name;
    }
    final xqName = RegExp('第[一二]学期').firstMatch(semesterName)?.group(0) ?? '第一学期';

    final res = await post('/public/dykb.kckb_data.jsp', {
      'xn': xn,
      'xn1': '$xn1',
      '_xq': xqName,
      'xq_m': xqM,
      'selGS': '2',
      'xnxq': semesterCode,
      'hidKCDM': '',
      'kcmc': '',
      'skfs': '',
      'chkXSDYRQ': 'on',
      'chkXSDYSJ': 'on',
      'chkXSYM': 'on',
      'userType': '',
      'sfxsym': '',
      'randnumber': captcha,
    }, headers: {'Referer': '$origin/public/dykb.kckb.html'}, timeout: const Duration(seconds: 180));

    final html = res.text;
    if (html.contains('验证码输入错误')) {
      throw JwException('验证码错误', code: 'CAPTCHA');
    }
    return parseCourses(html, className);
  }

  // ---------- 成绩 ----------
  Future<List<GradeItem>> grades({required String grade, required String semesterCode}) async {
    final parts = semesterCode.split(',');
    final xn = parts.isNotEmpty ? parts[0] : '';
    final xq = parts.length > 1 ? parts[1] : '';
    final xn1 = xn.isEmpty ? '' : '${(int.tryParse(xn) ?? 0) + 1}';
    final q = {
      'dxan': '1',
      'rxnj': grade,
      'nj': grade,
      'xn': xn,
      'xn1': xn1,
      'xq': xq,
    };
    final res = await get('/student/xscj.chjfb_data.jsp?${Uri(queryParameters: q).query}',
        headers: {
          'Referer': '$origin/student/xscj.chjfb.jsp',
        },
        timeout: const Duration(seconds: 30));
    _throwIfSessionExpired(res);
    return parseGrades(res.text);
  }

  /// 学业成绩明细（具体分数）
  Future<List<ScoreDetail>> scoreDetail({required String grade}) async {
    final q = {
      'sjxz': 'sjxz1', // 入学以来
      'ysyx': 'yscj', // 原始成绩
      'zx': '1',
      'fx': '1',
      'wz': '0',
      'rxnj': grade,
      'nj': grade,
      'xn': '',
      'xq': '',
    };
    final res = await get('/student/xscj.stuckcj_data.jsp?${Uri(queryParameters: q).query}',
        headers: {
          'Referer': '$origin/student/xscj.stuckcj.jsp?menucode=S40303',
        },
        timeout: const Duration(seconds: 45));
    _throwIfSessionExpired(res);
    return parseScoreDetail(res.text);
  }

  // ---------- 考试 ----------
  Future<List<Semester>> examSemesters() async {
    final q = {
      'comboBoxName': 'Ms_COMMON_FBXNXQ',
      'paramValue': 'xtdm=jw&zxtdm=7&kgmc=kw_fbksap',
      'isYXB': '0',
      'isCDDW': '0',
      'isSXJD': '0',
      'isXQ': '0',
    };
    final res = await get('/frame/droplist/getDropLists.action?${Uri(queryParameters: q).query}', headers: {
      'Referer': '$origin/student/ksap.ksapb.jsp',
      'Accept': 'application/json, text/javascript, */*; q=0.01',
    });
    final list = jsonDecode(res.text) as List;
    return list.map((x) {
      final c = (x['code'] ?? '').toString();
      return Semester(
        code: c.length >= 5 ? '${c.substring(0, 4)},${c.substring(4)}' : c,
        name: (x['name'] ?? '').toString(),
      );
    }).toList();
  }

  Future<List<Semester>> examRounds(String semesterCode) async {
    final parts = semesterCode.split(',');
    final xn = parts[0];
    final xq = parts.length > 1 ? parts[1] : '0';
    final xnxq = '$xn$xq';
    final q = {
      'comboBoxName': 'Ms_KSSW_FBKSLC',
      'paramValue': 'xtdm=jw&zxtdm=7&kgmc=kw_fbksap&xnxq=$xnxq',
      'isYXB': '0',
      'isCDDW': '0',
      'isSXJD': '0',
      'isXQ': '0',
    };
    final res = await get('/frame/droplist/getDropLists.action?${Uri(queryParameters: q).query}', headers: {
      'Referer': '$origin/student/ksap.ksapb.jsp',
      'Accept': 'application/json, text/javascript, */*; q=0.01',
    });
    final list = jsonDecode(res.text) as List;
    return list
        .map((x) => Semester(code: (x['code'] ?? '').toString(), name: (x['name'] ?? '').toString()))
        .toList();
  }

  Future<List<ExamItem>> exams(String semesterCode, String roundCode) async {
    final parts = semesterCode.split(',');
    final xn = parts[0];
    final xq = parts.length > 1 ? parts[1] : '0';
    final q = {'xn': xn, 'xq': xq, 'xnxq': '$xn$xq', 'kslc': roundCode};
    final res = await get('/student/ksap.ksapb_date.jsp?${Uri(queryParameters: q).query}', headers: {
      'Referer': '$origin/student/ksap.ksapb.jsp',
    });
    return parseExams(res.text);
  }

  // ---------- 校历 ----------
  Future<({String startDate, String endDate})> calendar(String semesterCode) async {
    final parts = semesterCode.split(',');
    final xn = parts[0];
    final xqM = parts.length > 1 ? parts[1] : '0';
    final res = await post('/public/SchoolCalendar.show.jsp?random=${DateTime.now().microsecondsSinceEpoch}', {
      'menucode': '',
      'xn': xn,
      'xq_m': xqM,
      'rad': '1',
      'sel_xn_xq': '$xn-$xqM',
      'btnQry': '检索',
      'btnPreview': '打印',
    }, headers: {'Referer': '$origin/public/SchoolCalendar.jsp'});
    final html = res.text;
    final start = RegExp('学期开始日期：(\\d{4}-\\d{2}-\\d{2})').firstMatch(html);
    final end = RegExp('学期结束日期：(\\d{4}-\\d{2}-\\d{2})').firstMatch(html);
    return (startDate: start?.group(1) ?? '', endDate: end?.group(1) ?? '');
  }
}
