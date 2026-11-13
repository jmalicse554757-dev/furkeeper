import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/google_web_client_check.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void answer(Object? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appConfigChannel, (call) async {
          return handler(call);
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appConfigChannel, null),
    );
  }

  test('present → no error', () async {
    answer((call) => call.method == 'hasDefaultWebClientId');
    await expectLater(checkGoogleWebClientId(failHard: true), completes);
  });

  test('missing in a debug build → stops with a clear message', () async {
    answer((_) => false);
    await expectLater(
      checkGoogleWebClientId(failHard: true),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('default_web_client_id'),
            contains('google-services.json'),
          ),
        ),
      ),
    );
  });

  test('missing in a release build → carries on', () async {
    answer((_) => false);
    await expectLater(checkGoogleWebClientId(failHard: false), completes);
  });

  test('no native handler (for example in tests) counts as missing', () async {
    await expectLater(
      checkGoogleWebClientId(failHard: true),
      throwsA(isA<StateError>()),
    );
  });
}
