import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/services/tts_service.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../../../helpers/fake_local_prefs.dart';
import '../../../helpers/fake_voice.dart';

class _BrokenTts extends FakeTtsService {
  @override
  Future<void> speak(String text) => throw StateError('engine gone');
}

void main() {
  final DateTime noon = DateTime(2026, 12, 6, 12);
  late FakeLocalPrefsService prefs;
  late FakeTtsService tts;
  late FakeSoundModeService sound;
  late BuddyVoiceRepository repo;

  BuddyVoiceRepository make({TtsService? withTts}) =>
      BuddyVoiceRepository(prefs: prefs, tts: withTts ?? tts, sound: sound);

  setUp(() {
    prefs = FakeLocalPrefsService();
    tts = FakeTtsService();
    sound = FakeSoundModeService();
    repo = make();
  });

  test('off by default → silent', () async {
    expect(await repo.voiceOn(), isFalse);
    expect(await repo.speakReminder(now: noon), VoiceOutcome.off);
    expect(tts.spoken, isEmpty);
  });

  test('the switch is kept on this phone', () async {
    await repo.setVoiceOn(true);
    expect(prefs.values[BuddyVoiceRepository.voiceOnKey], isTrue);
    expect(await make().voiceOn(), isTrue);
  });

  group('switch on', () {
    setUp(() => repo.setVoiceOn(true));

    test('speaks exactly the notification text (F11)', () async {
      expect(await repo.speakReminder(now: noon), VoiceOutcome.spoken);
      expect(tts.spoken, [reminderNoticeBody]);
      expect(BuddyVoiceRepository.spokenText, reminderNoticeBody);
    });

    test('quiet hours (BR-18) → silent', () async {
      final DateTime night = DateTime(2026, 12, 6, 23);
      expect(await repo.speakReminder(now: night), VoiceOutcome.quietHours);
      // The user's own quiet hours count too.
      expect(
        await repo.speakReminder(
          now: noon,
          settings: const UserSettings(quietFrom: '11:00', quietTo: '13:00'),
        ),
        VoiceOutcome.quietHours,
      );
      expect(tts.spoken, isEmpty);
    });

    test('phone muted or Do Not Disturb → silent', () async {
      sound.silenced = true;
      expect(await repo.speakReminder(now: noon), VoiceOutcome.silenced);
      expect(tts.spoken, isEmpty);
    });

    test('no offline voice → silent', () async {
      tts.offlineVoice = false;
      expect(await repo.speakReminder(now: noon), VoiceOutcome.noVoice);
      expect(tts.spoken, isEmpty);
    });

    test('"None" as the Buddy → silent', () async {
      expect(
        await repo.speakReminder(
          now: noon,
          settings: const UserSettings(buddy: BuddyChoice.none),
        ),
        VoiceOutcome.noBuddy,
      );
      expect(tts.spoken, isEmpty);
    });

    test('an engine error never throws', () async {
      final BuddyVoiceRepository broken = make(withTts: _BrokenTts());
      expect(await broken.speakReminder(now: noon), VoiceOutcome.failed);
    });
  });

  test('stop reaches the engine', () async {
    await repo.stop();
    expect(tts.stops, 1);
  });
}
