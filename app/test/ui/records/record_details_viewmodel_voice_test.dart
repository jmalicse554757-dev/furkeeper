import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/ui/records/record_details_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_voice.dart';

/// P1d (Codex review): the voice follows the app lifecycle.
void main() {
  late FakeTtsService tts;
  late BuddyVoiceRepository voice;

  setUp(() {
    tts = FakeTtsService();
    voice = BuddyVoiceRepository(
      prefs: FakeLocalPrefsService()
        ..values[BuddyVoiceRepository.voiceOnKey] = true,
      tts: tts,
      sound: FakeSoundModeService(),
    );
  });

  RecordDetailsViewModel make({bool inFront = true}) => RecordDetailsViewModel(
    petId: 'p1',
    recordId: 'r1',
    pets: PetRepositoryFake(),
    records: RecordRepositoryFake(),
    now: () => DateTime(2026, 12, 6, 12),
    fromReminder: true,
    voice: voice,
    // No quiet hours.
    settings: () => const UserSettings(quietFrom: '00:00', quietTo: '00:00'),
    appInFront: inFront,
  );

  Future<void> settle() async {
    for (int i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('in front: reads the reminder once on open', () async {
    final RecordDetailsViewModel vm = make();
    await settle();
    expect(tts.spoken, [reminderNoticeBody]);
    vm.dispose();
  });

  test('background during the voice lookup → no speech', () async {
    tts.lookupGate = Completer<void>();
    final RecordDetailsViewModel vm = make();
    await settle(); // waiting inside hasOfflineVoice
    vm.appLifecycleChanged(AppLifecycleState.paused);
    tts.lookupGate!.complete();
    await settle();
    expect(tts.spoken, isEmpty);
    expect(
      (vm.speak.result! as Ok<VoiceOutcome>).value,
      VoiceOutcome.cancelled,
    );
    // Coming back does not read it out late (🔊 still can).
    vm.appLifecycleChanged(AppLifecycleState.resumed);
    await settle();
    expect(tts.spoken, isEmpty);
    vm.dispose();
  });

  test('background during playback → stop', () async {
    final RecordDetailsViewModel vm = make();
    await settle();
    expect(tts.spoken, hasLength(1));
    final int before = tts.stops;
    vm.appLifecycleChanged(AppLifecycleState.hidden);
    await settle();
    expect(tts.stops, before + 1);
    vm.dispose();
  });

  test('inactive (shade, app switcher) also stops', () async {
    final RecordDetailsViewModel vm = make();
    await settle();
    vm.appLifecycleChanged(AppLifecycleState.inactive);
    await settle();
    expect(tts.stops, greaterThanOrEqualTo(1));
    vm.dispose();
  });

  test('never starts unless resumed; reads it once resumed', () async {
    final RecordDetailsViewModel vm = make(inFront: false);
    await settle();
    expect(tts.spoken, isEmpty);
    vm.appLifecycleChanged(AppLifecycleState.resumed);
    await settle();
    expect(tts.spoken, [reminderNoticeBody]);
    vm.dispose();
  });

  test('🔊 while not in front → nothing said', () async {
    final RecordDetailsViewModel vm = make();
    await settle();
    vm.appLifecycleChanged(AppLifecycleState.paused);
    await vm.speak.execute();
    expect(tts.spoken, hasLength(1)); // only the read-out on open
    expect(
      (vm.speak.result! as Ok<VoiceOutcome>).value,
      VoiceOutcome.cancelled,
    );
    vm.dispose();
  });

  test('closing the screen stops the voice', () async {
    final RecordDetailsViewModel vm = make();
    await settle();
    final int before = tts.stops;
    vm.dispose();
    await settle();
    expect(tts.stops, before + 1);
  });
}
