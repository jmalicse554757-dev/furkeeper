import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/services/sound_mode_service.dart';
import 'package:furkeeper/data/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('FlutterTtsService: offline voices only', () {
    const MethodChannel channel = MethodChannel('flutter_tts');
    late List<MethodCall> calls;
    late List<Map<String, String>> voices;

    setUp(() {
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'getVoices' => voices,
          _ => 1,
        };
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('a network voice is never used', () async {
      voices = [
        {
          'name': 'en-us-x-net',
          'locale': 'en-US',
          'network_required': '1',
          'features': '',
        },
      ];
      final FlutterTtsService tts = FlutterTtsService();
      expect(await tts.hasOfflineVoice(), isFalse);
      await tts.speak('Hello');
      expect(calls.map((c) => c.method), isNot(contains('speak')));
    });

    test('a voice not installed yet is never used', () async {
      voices = [
        {
          'name': 'en-us-x-local',
          'locale': 'en-US',
          'network_required': '0',
          'features': 'notInstalled',
        },
      ];
      expect(await FlutterTtsService().hasOfflineVoice(), isFalse);
    });

    test('an installed English offline voice is picked and speaks', () async {
      voices = [
        {
          'name': 'fil-x',
          'locale': 'fil-PH',
          'network_required': '0',
          'features': '',
        },
        {
          'name': 'en-us-x-local',
          'locale': 'en-US',
          'network_required': '0',
          'features': 'embeddedTts',
        },
      ];
      final FlutterTtsService tts = FlutterTtsService();
      expect(await tts.hasOfflineVoice(), isTrue);
      await tts.speak('A care item is due');
      final MethodCall setVoice = calls.firstWhere(
        (c) => c.method == 'setVoice',
      );
      expect((setVoice.arguments as Map)['name'], 'en-us-x-local');
      expect(
        calls.where((c) => c.method == 'speak').single.arguments,
        'A care item is due',
      );
    });
  });

  group('PlatformSoundModeService', () {
    const MethodChannel channel = MethodChannel('furkeeper/sound_mode');
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<bool> silencedWith(Object? answer) async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'soundMode');
        return answer;
      });
      return PlatformSoundModeService().isSilenced();
    }

    test('normal ringer and DND off → not silenced', () async {
      expect(
        await silencedWith({'ringerMode': 2, 'interruptionFilter': 1}),
        isFalse,
      );
    });

    test('silent or vibrate → silenced', () async {
      expect(
        await silencedWith({'ringerMode': 0, 'interruptionFilter': 1}),
        isTrue,
      );
      expect(
        await silencedWith({'ringerMode': 1, 'interruptionFilter': 1}),
        isTrue,
      );
    });

    test('any Do Not Disturb filter → silenced', () async {
      for (final int f in [2, 3, 4]) {
        expect(
          await silencedWith({'ringerMode': 2, 'interruptionFilter': f}),
          isTrue,
          reason: 'filter $f',
        );
      }
    });

    test('INTERRUPTION_FILTER_UNKNOWN (0) → silenced (fail closed)', () async {
      expect(
        await silencedWith({'ringerMode': 2, 'interruptionFilter': 0}),
        isTrue,
      );
    });

    test('a missing or odd answer → silenced', () async {
      expect(await silencedWith(null), isTrue);
      expect(await silencedWith({'ringerMode': 2}), isTrue);
    });

    test('an error counts as silenced (never speak by mistake)', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'x'),
      );
      expect(await PlatformSoundModeService().isSilenced(), isTrue);
    });
  });
}
