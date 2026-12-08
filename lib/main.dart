import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'core/storage.dart';
import 'legal/app_info.dart';
import 'pages/privacy_consent_page.dart';
import 'pages/root_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HenauApp());
}

class HenauApp extends StatefulWidget {
  const HenauApp({super.key});

  @override
  State<HenauApp> createState() => _HenauAppState();
}

class _HenauAppState extends State<HenauApp> {
  static const _consentKey = 'privacy_agreed_version';

  AppState? _state;
  bool _loading = true;
  bool _agreed = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final agreed = prefs.getString(_consentKey) == AppInfo.privacyVersion;
      if (agreed) await _initApp();
      if (!mounted) return;
      setState(() {
        _agreed = agreed;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _initApp() async {
    await AppStorage.init();
    final state = AppState();
    await state.init();
    _state = state;
  }

  Future<void> _onAgree() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_consentKey, AppInfo.privacyVersion);
    await _initApp();
    if (!mounted) return;
    setState(() => _agreed = true);
  }

  Widget _home() {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error.isNotEmpty) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 44),
                const SizedBox(height: 12),
                const Text('初始化失败，请重试'),
                const SizedBox(height: 6),
                Text(_error, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
    }
    if (!_agreed) {
      return PrivacyConsentPage(
        onAgree: _onAgree,
        onDisagree: () => SystemNavigator.pop(),
      );
    }
    return RootPage(state: _state!);
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2F7D4F);
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );
    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFFF6F7F9),
        appBarTheme: AppBarTheme(
          backgroundColor: const Color(0xFFF6F7F9),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: scheme.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF2F4F7),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: scheme.primaryContainer,
          elevation: 0,
          height: 66,
        ),
      ),
      home: _home(),
    );
  }
}
