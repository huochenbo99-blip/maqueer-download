import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'core/models.dart';
import 'core/native_bridge.dart';
import 'core/storage.dart';
import 'ecard/ecard_service.dart';
import 'jw/jw_service.dart';

/// 全局状态：登录态、课表、校园卡。页面用 ListenableBuilder 监听。
class AppState extends ChangeNotifier {
  final EcardService ecard = EcardService();

  EcardCard? card;
  StudentInfo? student;
  List<Course> courses = [];
  List<(String, ExamItem)> exams = [];
  String semester = '';
  String calendarStart = '';
  bool busy = false;

  bool get ecardBound => card != null;
  bool get jwBound => student != null && AppStorage.jwCookies.isNotEmpty;

  Future<void> init() async {
    card = AppStorage.ecardCard;
    student = AppStorage.student;
    courses = AppStorage.timetable;
    exams = AppStorage.exams;
    semester = AppStorage.semester ?? '';
    calendarStart = AppStorage.calendarStart;
    NativeBridge.refreshWidgets();
    NativeBridge.scheduleReminders();
    notifyListeners();
    // 每次打开 App 自动登录教务：有缓存会话先静默刷新（过期自动重登），
    // 没有登录态时直接用本机保存的账号密码登录。
    unawaited(_ensureJwLoginOnStart());
    unawaited(scheduleExamReminders());
  }

  Future<void> _ensureJwLoginOnStart() async {
    if (jwBound) {
      await autoRefresh(force: true);
      return;
    }
    if (!AppStorage.jwAutoLogin) return;
    if (!await AppStorage.hasJwCredentials) return;
    await trySilentRelogin();
  }

  // ---------------- 校园卡 ----------------

  Future<void> bindEcard(String account, String password, {String loginType = 'sno'}) async {
    final session = await ecard.login(account, password, loginType: loginType);
    final c = await ecard.queryCard(session.token);
    card = c;
    await AppStorage.setEcardToken(session.token);
    await AppStorage.setEcardAccount(account);
    await AppStorage.setEcardCard(c);
    await AppStorage.setEcardPassword(password);
    notifyListeners();
  }

  Future<String> _freshEcardToken() async {
    final stored = AppStorage.ecardToken;
    if (stored != null && stored.isNotEmpty) return stored;
    return _reloginEcard();
  }

  Future<String> _reloginEcard() async {
    final account = AppStorage.ecardAccount;
    final password = await AppStorage.readEcardPassword();
    if (account == null || password == null) {
      throw EcardException('请重新绑定一卡通', code: 'ECARD_AUTH');
    }
    final session = await ecard.login(account, password);
    await AppStorage.setEcardToken(session.token);
    return session.token;
  }

  Future<EcardCard> refreshCard() async {
    var token = await _freshEcardToken();
    try {
      card = await ecard.queryCard(token);
    } on EcardException catch (e) {
      if (e.code != 'ECARD_AUTH') rethrow;
      token = await _reloginEcard();
      card = await ecard.queryCard(token);
    }
    await AppStorage.setEcardCard(card);
    notifyListeners();
    return card!;
  }

  Future<EcardBarcodes> barcodes() async {
    final c = card;
    if (c == null) throw EcardException('请先绑定一卡通');
    var token = await _freshEcardToken();
    try {
      return await ecard.getBarcodes(token, c);
    } on EcardException catch (e) {
      if (e.code != 'ECARD_AUTH') rethrow;
      token = await _reloginEcard();
      return await ecard.getBarcodes(token, c);
    }
  }

  /// 账单流水。type: 1=收入, 2=支出, null=全部。
  Future<EcardTurnoverPage> turnovers({int page = 1, int size = 20, int? type}) async {
    final c = card;
    if (c == null) throw EcardException('请先绑定一卡通');
    var token = await _freshEcardToken();
    try {
      return await ecard.queryTurnover(token, c, page: page, size: size, type: type);
    } on EcardException catch (e) {
      if (e.code != 'ECARD_AUTH') rethrow;
      token = await _reloginEcard();
      return await ecard.queryTurnover(token, c, page: page, size: size, type: type);
    }
  }

  String? _rechargeFeeItemId;

  Future<EcardFeeItem> rechargeConfig() async {
    final c = card;
    if (c == null) throw EcardException('请先绑定一卡通');
    _rechargeFeeItemId ??= await ecard.rechargeFeeItemId();
    var token = await _freshEcardToken();
    try {
      return await ecard.feeItem(token, _rechargeFeeItemId!);
    } on EcardException catch (e) {
      if (e.code != 'ECARD_AUTH') rethrow;
      token = await _reloginEcard();
      return await ecard.feeItem(token, _rechargeFeeItemId!);
    }
  }

  /// 生成充值表单，交给学校官方收银台完成支付。
  Future<RechargeRequest> prepareRecharge(double amount) async {
    final c = card;
    if (c == null) throw EcardException('请先绑定一卡通');
    _rechargeFeeItemId ??= await ecard.rechargeFeeItemId();
    final text = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    var token = await _freshEcardToken();
    try {
      return await ecard.buildRechargeRequest(token, c, text, feeItemId: _rechargeFeeItemId!);
    } on EcardException catch (e) {
      if (e.code != 'ECARD_AUTH') rethrow;
      token = await _reloginEcard();
      return await ecard.buildRechargeRequest(token, c, text, feeItemId: _rechargeFeeItemId!);
    }
  }

  Future<void> unbindEcard() async {
    await AppStorage.clearEcard();
    card = null;
    notifyListeners();
  }

  // ---------------- 教务 ----------------

  /// 教务服务器可能轮换会话 Cookie；每次请求后都写回本地，避免下次启动带着旧会话。
  Future<void> _persistJwCookies(JwService svc) async {
    final fresh = svc.cookieMap;
    if (fresh.isEmpty) return;
    if (!mapEquals(fresh, AppStorage.jwCookies)) {
      await AppStorage.setJwCookies(fresh);
    }
  }

  Future<void> afterJwLogin(Map<String, String> cookies, {String? userAgent}) async {
    await AppStorage.setJwCookies(cookies);
    if (userAgent != null && userAgent.isNotEmpty) {
      await AppStorage.setJwUserAgent(userAgent);
    }
    final svc = JwService(cookies: cookies, userAgent: AppStorage.jwUserAgent);
    try {
      final info = await svc.studentInfo();
      student = info;
      await AppStorage.setStudent(info);
      await _loadTimetableWith(svc, captcha: null);
      await _loadExamsWith(svc);
      notifyListeners();
    } finally {
      await _persistJwCookies(svc);
      svc.close();
    }
  }

  /// 账号密码登录：在手机内直接完成 CAS 登录（移植自小程序云函数）。
  /// 登录和后续课表/成绩/考试请求共用同一个 HttpClient，避免落到教务
  /// 负载均衡的不同节点导致会话失效（鸿蒙上网页登录后取不到课表的原因）。
  Future<void> loginJw(String account, String password) async {
    final svc = JwService();
    try {
      final result = await svc.login(account, password);
      if (!result.ok) {
        throw JwException(
          result.status == '402' ? '账号或密码有误' : '登录失败：${result.message}',
          code: result.status == '402' ? 'BAD_CREDENTIALS' : 'LOGIN_FAILED',
        );
      }
      await _persistJwCookies(svc);
      final info = await svc.studentInfo();
      student = info;
      await AppStorage.setStudent(info);
      await rememberJwCredentials(account, password);
      await _loadTimetableWith(svc, captcha: null);
      await _loadExamsWith(svc);
      notifyListeners();
    } finally {
      await _persistJwCookies(svc);
      svc.close();
    }
  }

  Future<bool>? _reloginFuture;

  /// 会话过期时用本机保存的账号密码静默重登一次。
  /// 并发调用共享同一次登录，避免重复登录或互相踩踏。
  Future<bool> trySilentRelogin() {
    return _reloginFuture ??=
        _doTrySilentRelogin().whenComplete(() => _reloginFuture = null);
  }

  Future<bool> _doTrySilentRelogin() async {
    if (!AppStorage.jwAutoLogin) return false;
    try {
      final account = await AppStorage.readJwAccount();
      final password = await AppStorage.readJwPassword();
      if (account == null || password == null || account.isEmpty || password.isEmpty) {
        return false;
      }
      await loginJw(account, password);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 保存教务账号密码（仅当用户开启自动登录时），用于会话过期后免密重登。
  Future<void> rememberJwCredentials(String account, String password) async {
    if (!AppStorage.jwAutoLogin) return;
    await AppStorage.saveJwCredentials(account, password);
  }

  /// App 在前台时定时轻触教务首页，尽量让服务端会话不过期。
  DateTime _lastJwPing = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> keepJwSessionAlive() async {
    if (!jwBound) return;
    final now = DateTime.now();
    if (now.difference(_lastJwPing).inMinutes < 10) return;
    _lastJwPing = now;
    final svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      final info = await svc.studentInfo();
      student = info;
      await AppStorage.setStudent(info);
      await _persistJwCookies(svc);
    } on JwException catch (e) {
      // 会话已过期时尝试静默重登；失败则静默忽略，等用户刷新时再处理。
      if (e.code == 'JW_AUTH') unawaited(trySilentRelogin());
    } catch (_) {
      // 网络异常时静默失败。
    } finally {
      svc.close();
    }
  }

  Future<void> reloadTimetable() async {
    final svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      await _loadTimetableWith(svc, captcha: null);
      notifyListeners();
    } on JwException catch (e) {
      if (e.code != 'JW_AUTH') rethrow;
      if (await trySilentRelogin()) return;
      rethrow;
    } finally {
      await _persistJwCookies(svc);
      svc.close();
    }
  }

  /// 验证码兜底：课程课表
  Future<void> reloadTimetableWithCaptcha(String captcha) async {
    final svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      final info = student;
      if (info == null) throw JwException('请先登录教务');
      final list = await svc.timetableCourses(
        className: info.className,
        semesterCode: semester,
        captcha: captcha,
      );
      courses = list;
      await AppStorage.setTimetable(list);
      NativeBridge.refreshWidgets();
      NativeBridge.scheduleReminders();
      notifyListeners();
    } finally {
      await _persistJwCookies(svc);
      svc.close();
    }
  }

  Future<void> _loadTimetableWith(JwService svc, {String? captcha}) async {
    final sems = await svc.semesters();
    if (sems.isNotEmpty) {
      semester = sems.first.code;
      await AppStorage.setSemester(semester);
    }
    if (semester.isEmpty) throw JwException('未获取到当前学期');

    // 优先个人选课（免验证码）
    final sel = await svc.selectionCourses();
    if (sel.isNotEmpty) {
      courses = sel;
    } else if (captcha != null) {
      final info = student!;
      courses = await svc.timetableCourses(
        className: info.className,
        semesterCode: semester,
        captcha: captcha,
      );
    }
    if (courses.isNotEmpty) {
      await AppStorage.setTimetable(courses);
      NativeBridge.refreshWidgets();
    }
    try {
      final cal = await svc.calendar(semester);
      if (cal.startDate.isNotEmpty) {
        calendarStart = cal.startDate;
        await AppStorage.setCalendarStart(cal.startDate);
      }
    } catch (_) {}
    NativeBridge.scheduleReminders();
  }

  Future<void> logoutJw() async {
    await AppStorage.clearJw();
    student = null;
    courses = [];
    exams = [];
    semester = '';
    calendarStart = '';
    unawaited(scheduleExamReminders());
    notifyListeners();
  }

  // ---------------- 自动刷新 / 考试 ----------------

  bool _autoRefreshing = false;
  DateTime _lastAutoRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  /// 每次打开 App（或从后台回到前台）静默刷新一次教务数据。
  /// 会话过期或网络失败时保留缓存，不打扰用户。
  Future<void> autoRefresh({bool force = false}) async {
    if (!jwBound || _autoRefreshing) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastAutoRefresh) < const Duration(minutes: 3)) {
      return;
    }
    _autoRefreshing = true;
    final svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      final info = await svc.studentInfo();
      student = info;
      await AppStorage.setStudent(info);
      await _loadTimetableWith(svc, captcha: null);
      await _loadExamsWith(svc);
      _lastAutoRefresh = now;
      notifyListeners();
    } on JwException catch (e) {
      // 静默失败：课表/考试继续展示本地缓存；会话过期时尝试自动重登。
      // 这里等待重登结束，保证「打开 App 即完成自动登录」。
      if (e.code == 'JW_AUTH') await trySilentRelogin();
    } catch (_) {
      // 网络失败时静默失败。
    } finally {
      await _persistJwCookies(svc);
      svc.close();
      _autoRefreshing = false;
    }
  }

  Future<void> reloadExams() async {
    final svc = JwService(cookies: AppStorage.jwCookies, userAgent: AppStorage.jwUserAgent);
    try {
      await _loadExamsWith(svc);
      notifyListeners();
    } on JwException catch (e) {
      if (e.code != 'JW_AUTH') rethrow;
      if (await trySilentRelogin()) return;
      rethrow;
    } finally {
      await _persistJwCookies(svc);
      svc.close();
    }
  }

  Future<void> _loadExamsWith(JwService svc) async {
    final sems = await svc.examSemesters();
    var current = sems.isNotEmpty ? sems.first : null;
    if (semester.isNotEmpty) {
      for (final x in sems) {
        if (x.code == semester) current = x;
      }
    }
    final out = <(String, ExamItem)>[];
    if (current != null) {
      final rounds = await svc.examRounds(current.code);
      for (final r in rounds) {
        final list = await svc.exams(current.code, r.code);
        for (final e in list) {
          out.add((r.name, e));
        }
      }
      out.sort((a, b) {
        final da = a.$2.startAt;
        final db = b.$2.startAt;
        if (da == null || db == null) return 0;
        return da.compareTo(db);
      });
    }
    exams = out;
    await AppStorage.setExams(out);
    await scheduleExamReminders();
  }

  /// 按当前考试安排和提醒设置，重新向原生层下发考试提醒。
  Future<void> scheduleExamReminders() async {
    try {
      if (!AppStorage.examReminderEnabled) {
        await NativeBridge.scheduleExamReminders('[]');
        return;
      }
      final overrides = AppStorage.examReminderOverrides;
      final defaultLead = AppStorage.examReminderLeadMinutes;
      final now = DateTime.now();
      final list = <Map<String, dynamic>>[];
      for (final (round, e) in exams) {
        final start = e.startAt;
        if (start == null || !start.isAfter(now)) continue;
        final key = e.reminderKey;
        final lead = overrides.containsKey(key) ? overrides[key]! : defaultLead;
        if (lead < 0) continue;
        list.add({
          'id': key,
          'name': e.name,
          'location': e.location,
          'seat': e.seat,
          'round': round,
          'dateText': '${e.date} ${e.start}',
          'startAt': start.millisecondsSinceEpoch,
          'lead': lead,
        });
      }
      await NativeBridge.scheduleExamReminders(jsonEncode(list));
    } catch (_) {}
  }

  Future<void> setExamReminderOverride(String key, int? minutes) async {
    await AppStorage.setExamReminderOverride(key, minutes);
    await scheduleExamReminders();
    notifyListeners();
  }

  Future<void> setExamReminderEnabled(bool on) async {
    await AppStorage.setExamReminderEnabled(on);
    await scheduleExamReminders();
    notifyListeners();
  }

  Future<void> setExamReminderLead(int minutes) async {
    await AppStorage.setExamReminderLeadMinutes(minutes);
    await scheduleExamReminders();
    notifyListeners();
  }
}
