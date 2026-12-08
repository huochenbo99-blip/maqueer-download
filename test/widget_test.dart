import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:henau_app/app_state.dart';
import 'package:henau_app/core/storage.dart';
import 'package:henau_app/core/time_utils.dart';
import 'package:henau_app/main.dart';
import 'package:henau_app/pages/timetable_page.dart';
import 'package:henau_app/jw/jw_parser.dart';

void main() {
  // 凭证存储走原生通道；测试环境里给一个立即返回的实现，避免挂起的超时定时器。
  setUp(() {
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('henau/native'),
      (call) async => call.method == 'secureStatus' ? 'system' : null,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('henau/native'), null);
  });

  test('parseWeeks handles ranges, lists and odd/even weeks', () {
    expect(parseWeeks('1-4,6-8'), [1, 2, 3, 4, 6, 7, 8]);
    expect(parseWeeks('1-8', '单'), [1, 3, 5, 7]);
    expect(parseWeeks('1-8', '双'), [2, 4, 6, 8]);
  });

  test('parsePeriod parses weekday and periods', () {
    final p = parsePeriod('三[5-6节]')!;
    expect(p.weekday, 3);
    expect(p.periods, [5, 6]);
  });

  test('weekMonday maps week and weekday to a concrete date', () {
    final monday = weekMonday('2026-11-23', 1);
    expect(shortMonthDay(monday.add(const Duration(days: 4))), '11.27');
    final later = weekMonday('2026-11-23', 3);
    expect(shortMonthDay(later), '12.7');
  });

  test('reminderLeadText formats 0-120 minutes', () {
    expect(reminderLeadText(0), '上课时');
    expect(reminderLeadText(30), '30 分钟');
    expect(reminderLeadText(60), '1 小时');
    expect(reminderLeadText(90), '1 小时 30 分钟');
    expect(reminderLeadText(120), '2 小时');
  });

  testWidgets('first launch shows privacy consent before initializing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const HenauApp());
    await tester.pumpAndSettle();
    expect(find.text('欢迎使用麻雀儿'), findsOneWidget);
    expect(find.text('同意并继续'), findsOneWidget);
    expect(find.text('不同意并退出'), findsOneWidget);
  });

  testWidgets('timetable grid fits a phone screen without overflow', (tester) async {
    SharedPreferences.setMockInitialValues({
      'jw_student': jsonEncode({
        'id': '2518811078',
        'name': '测试',
        'className': '烟工25-3',
        'grade': '2025',
        'dept': '',
        'major': '',
      }),
      'jw_cookies': jsonEncode({'JSESSIONID': 'TEST'}),
      'jw_semester': '2026,0',
      'jw_calendar_start': '2026-08-31',
      'jw_timetable': jsonEncode([
        {
          'code': 'C1',
          'name': '高等数学',
          'teacher': '张老师',
          'location': 'D308',
          'weekday': 1,
          'periods': [1, 2],
          'weeks': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
          'color': 0,
        },
        {
          'code': 'C2',
          'name': '烟草专卖与物流',
          'teacher': '陈老师',
          'location': 'C302',
          'weekday': 3,
          'periods': [3, 4],
          'weeks': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
          'color': 4,
        },
      ]),
    });
    await AppStorage.init();
    final state = AppState();
    await state.init();

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: TimetablePage(state: state)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}