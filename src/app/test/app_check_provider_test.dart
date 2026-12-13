import 'package:bousla_app/data/firebase/firebase_config.dart';
import 'package:bousla_app/data/firebase/firebase_services.dart'
    show appCheckWebProvider;
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';

FirebaseConfig _config({
  String siteKey = 'site-key-123',
  bool debug = false,
  bool emulator = false,
}) =>
    FirebaseConfig(
      apiKey: 'k',
      appId: 'a',
      messagingSenderId: 'm',
      projectId: 'p',
      authDomain: '',
      useEmulator: emulator,
      emulatorHost: 'localhost',
      appCheckSiteKey: siteKey,
      appCheckDebug: debug,
    );

void main() {
  test('reCAPTCHA Enterprise with the site key, never v3', () {
    final p = appCheckWebProvider(_config(siteKey: ' site-key-123 '),
        debugBuild: false);
    expect(p, isA<ReCaptchaEnterpriseProvider>());
    expect(p!.siteKey, 'site-key-123');
    expect(p, isNot(isA<ReCaptchaV3Provider>()));
  });

  test('no site key or the emulators: App Check stays off', () {
    expect(
        appCheckWebProvider(_config(siteKey: ''), debugBuild: false), isNull);
    expect(
        appCheckWebProvider(_config(emulator: true), debugBuild: true), isNull);
  });

  test('the debug provider only in a debug build that asks for it', () {
    expect(appCheckWebProvider(_config(debug: true), debugBuild: true),
        isA<WebDebugProvider>());
    // A release build (what is deployed) ignores the debug setting.
    expect(appCheckWebProvider(_config(debug: true), debugBuild: false),
        isA<ReCaptchaEnterpriseProvider>());
    // Without the setting a debug build still uses reCAPTCHA Enterprise.
    expect(appCheckWebProvider(_config(), debugBuild: true),
        isA<ReCaptchaEnterpriseProvider>());
  });
}
