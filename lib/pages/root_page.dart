import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../update/update_prompt.dart';
import 'ecard_page.dart';
import 'home_page.dart';
import 'settings_page.dart';
import 'timetable_page.dart';

class RootPage extends StatefulWidget {
  final AppState state;
  const RootPage({super.key, required this.state});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> with WidgetsBindingObserver {
  int _index = 0;
  Timer? _keepAlive;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        maybeAutoCheckUpdate(context);
        // 打开 App 时 AppState.init 已经在后台刷新教务数据，这里不重复请求。
      }
    });
    // App 在前台时每 10 分钟轻触一次教务首页，降低会话过期频率。
    _keepAlive = Timer.periodic(const Duration(minutes: 10), (_) {
      if (_lifecycle == AppLifecycleState.resumed) {
        widget.state.keepJwSessionAlive();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      widget.state.autoRefresh();
      widget.state.keepJwSessionAlive();
    }
  }

  @override
  void dispose() {
    _keepAlive?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomePage(state: state, onNavigate: (i) => setState(() => _index = i)),
          TimetablePage(state: state),
          EcardPage(state: state),
          SettingsPage(state: state),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: '首页'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month_rounded), label: '课表'),
          NavigationDestination(icon: Icon(Icons.credit_card_outlined), selectedIcon: Icon(Icons.credit_card_rounded), label: '校园卡'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: '我的'),
        ],
      ),
    );
  }
}
