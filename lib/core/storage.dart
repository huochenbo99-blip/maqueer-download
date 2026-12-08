import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'credential_store.dart';
import 'models.dart';

/// 本地存储：普通数据放 SharedPreferences，密码类放本机凭证存储
/// （Android/鸿蒙走原生 Keystore，失败自动降级；iOS 走 Keychain）。
class AppStorage {
  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ---------- 校园卡 ----------
  static String? get ecardToken => _prefs.getString('ecard_token');
  static Future<void> setEcardToken(String? v) async =>
      v == null ? _prefs.remove('ecard_token') : _prefs.setString('ecard_token', v);

  static String? get ecardAccount => _prefs.getString('ecard_account');
  static Future<void> setEcardAccount(String? v) async =>
      v == null ? _prefs.remove('ecard_account') : _prefs.setString('ecard_account', v);

  static Future<String?> readEcardPassword() => CredentialStore.read('ecard_pwd');
  static Future<void> setEcardPassword(String? v) async {
    if (v == null) {
      await CredentialStore.delete('ecard_pwd');
    } else {
      await CredentialStore.write('ecard_pwd', v);
    }
  }

  static EcardCard? get ecardCard {
    final s = _prefs.getString('ecard_card');
    if (s == null) return null;
    try {
      return EcardCard.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setEcardCard(EcardCard? v) async =>
      v == null ? _prefs.remove('ecard_card') : _prefs.setString('ecard_card', jsonEncode(v.toJson()));

  static Future<void> clearEcard() async {
    await _prefs.remove('ecard_token');
    await _prefs.remove('ecard_card');
    await _prefs.remove('ecard_account');
    await CredentialStore.delete('ecard_pwd');
  }

  // ---------- 教务 ----------
  static Map<String, String> get jwCookies {
    final s = _prefs.getString('jw_cookies');
    if (s == null) return {};
    try {
      return (jsonDecode(s) as Map).cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  static Future<void> setJwCookies(Map<String, String> v) async =>
      _prefs.setString('jw_cookies', jsonEncode(v));

  static Future<void> clearJw() async {
    await _prefs.remove('jw_cookies');
    await _prefs.remove('jw_student');
    await _prefs.remove('jw_timetable');
    await _prefs.remove('jw_semester');
    await _prefs.remove('jw_calendar');
    await _prefs.remove('jw_exams');
    await _prefs.remove('exam_reminder_overrides');
    await _prefs.remove('jw_user_agent');
    // 退出教务时不改动自动登录偏好：清掉凭证，下次登录仍会自动记住。
    await clearJwCredentials();
  }

  /// 自动登录：会话过期后用保存的账号密码在内置网页里重新登录。
  /// 默认开启：登录一次后自动记住账号密码（与小程序绑定一次即可一致），
  /// 用户可在设置中关闭，关闭即删除已保存的账号密码。
  static bool get jwAutoLogin => _prefs.getBool('jw_auto_login') ?? true;
  static Future<void> setJwAutoLogin(bool v) async => _prefs.setBool('jw_auto_login', v);

  static Future<String?> readJwAccount() => CredentialStore.read('jw_account');
  static Future<String?> readJwPassword() => CredentialStore.read('jw_password');

  static Future<bool> get hasJwCredentials async {
    final account = await readJwAccount();
    final password = await readJwPassword();
    return (account?.isNotEmpty ?? false) && (password?.isNotEmpty ?? false);
  }

  static Future<void> saveJwCredentials(String account, String password) async {
    if (account.isEmpty || password.isEmpty) return;
    await CredentialStore.write('jw_account', account);
    await CredentialStore.write('jw_password', password);
  }

  static Future<void> clearJwCredentials() async {
    await CredentialStore.delete('jw_account');
    await CredentialStore.delete('jw_password');
  }

  static String get jwUserAgent => _prefs.getString('jw_user_agent') ?? '';
  static Future<void> setJwUserAgent(String v) async => _prefs.setString('jw_user_agent', v);

  static StudentInfo? get student {
    final s = _prefs.getString('jw_student');
    if (s == null) return null;
    try {
      return StudentInfo.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setStudent(StudentInfo? v) async =>
      v == null ? _prefs.remove('jw_student') : _prefs.setString('jw_student', jsonEncode(v.toJson()));

  static List<Course> get timetable {
    final s = _prefs.getString('jw_timetable');
    if (s == null) return [];
    try {
      return (jsonDecode(s) as List)
          .map((e) => Course.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> setTimetable(List<Course> v) async =>
      _prefs.setString('jw_timetable', jsonEncode(v.map((e) => e.toJson()).toList()));

  static String? get semester => _prefs.getString('jw_semester');
  static Future<void> setSemester(String? v) async =>
      v == null ? _prefs.remove('jw_semester') : _prefs.setString('jw_semester', v);

  static String get calendarStart => _prefs.getString('jw_calendar_start') ?? '';
  static Future<void> setCalendarStart(String v) async => _prefs.setString('jw_calendar_start', v);

  // ---------- 考试 ----------
  static List<(String, ExamItem)> get exams {
    final s = _prefs.getString('jw_exams');
    if (s == null) return [];
    try {
      return (jsonDecode(s) as List)
          .map((e) {
            final m = (e as Map).cast<String, dynamic>();
            return (
              (m['round'] ?? '').toString(),
              ExamItem.fromJson((m['exam'] as Map).cast<String, dynamic>()),
            );
          })
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> setExams(List<(String, ExamItem)> v) async => _prefs.setString(
        'jw_exams',
        jsonEncode(v.map((e) => {'round': e.$1, 'exam': e.$2.toJson()}).toList()),
      );

  /// 考试提醒总开关。
  static bool get examReminderEnabled => _prefs.getBool('exam_reminder_enabled') ?? true;
  static Future<void> setExamReminderEnabled(bool v) async =>
      _prefs.setBool('exam_reminder_enabled', v);

  /// 考试提醒默认提前分钟数，范围 0-10080（7 天），默认 1 天。
  static int get examReminderLeadMinutes =>
      (_prefs.getInt('exam_reminder_lead_minutes') ?? 1440).clamp(0, 10080).toInt();
  static Future<void> setExamReminderLeadMinutes(int v) async =>
      _prefs.setInt('exam_reminder_lead_minutes', v.clamp(0, 10080).toInt());

  /// 单场考试的提醒覆盖：key -> 提前分钟数，-1 表示不提醒。
  static Map<String, int> get examReminderOverrides {
    final s = _prefs.getString('exam_reminder_overrides');
    if (s == null) return {};
    try {
      return (jsonDecode(s) as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> setExamReminderOverride(String key, int? minutes) async {
    final map = examReminderOverrides;
    if (minutes == null) {
      map.remove(key);
    } else {
      map[key] = minutes;
    }
    await _prefs.setString(
      'exam_reminder_overrides',
      jsonEncode(map),
    );
  }

  // ---------- 更新检查 ----------
  static int get updateLastCheck => _prefs.getInt('update_last_check') ?? 0;
  static Future<void> setUpdateLastCheck(int ms) async => _prefs.setInt('update_last_check', ms);

  static String get updateSkippedVersion => _prefs.getString('update_skipped_version') ?? '';
  static Future<void> setUpdateSkippedVersion(String v) async =>
      _prefs.setString('update_skipped_version', v);

  // ---------- 上课提醒 ----------
  static bool get classReminderEnabled => _prefs.getBool('class_reminder_enabled') ?? false;
  static Future<void> setClassReminderEnabled(bool v) async =>
      _prefs.setBool('class_reminder_enabled', v);

  /// 提前提醒分钟数，范围 0-120（0-2 小时），默认 30 分钟。
  static int get classReminderLeadMinutes =>
      (_prefs.getInt('class_reminder_lead_minutes') ?? 30).clamp(0, 120).toInt();
  static Future<void> setClassReminderLeadMinutes(int v) async =>
      _prefs.setInt('class_reminder_lead_minutes', v.clamp(0, 120).toInt());
}
