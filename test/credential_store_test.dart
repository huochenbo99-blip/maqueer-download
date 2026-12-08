import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:henau_app/core/credential_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('henau/native');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Map<String, String> nativeStore;
  late Map<String, String> legacyStore;
  late List<MethodCall> calls;

  setUp(() {
    nativeStore = {};
    legacyStore = {};
    calls = [];
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(legacyStore);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'secureWrite':
          final args = (call.arguments as Map).cast<String, dynamic>();
          nativeStore[args['key'] as String] = args['value'] as String;
          return 'system';
        case 'secureRead':
          final args = (call.arguments as Map).cast<String, dynamic>();
          return nativeStore[args['key'] as String];
        case 'secureDelete':
          final args = (call.arguments as Map).cast<String, dynamic>();
          nativeStore.remove(args['key'] as String);
          return null;
        case 'secureStatus':
          return 'system';
        default:
          return null;
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('writes and reads credentials through the native channel', () async {
    final mode = await CredentialStore.write('native_key', 'secret');
    expect(mode, 'system');
    expect(nativeStore['native_key'], 'secret');
    expect(await CredentialStore.read('native_key'), 'secret');

    await CredentialStore.delete('native_key');
    expect(nativeStore.containsKey('native_key'), isFalse);
    expect(await CredentialStore.read('native_key'), isNull);
  });

  test('migrates credentials saved by the old plugin storage', () async {
    legacyStore['legacy_key'] = 'old-secret';
    final value = await CredentialStore.read('legacy_key');
    expect(value, 'old-secret');
    expect(nativeStore['legacy_key'], 'old-secret');

    await Future<void>.delayed(Duration.zero);
    expect(legacyStore.containsKey('legacy_key'), isFalse);
  });

  test('falls back to plugin storage when the native channel is missing', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException('no native channel');
    });
    legacyStore['plugin_key'] = 'plugin-secret';
    expect(await CredentialStore.read('plugin_key'), 'plugin-secret');

    await CredentialStore.write('plugin_key2', 'written');
    expect(legacyStore['plugin_key2'], 'written');
  });

  test('reports the native storage mode', () async {
    expect(await CredentialStore.mode(), 'system');
  });
}
