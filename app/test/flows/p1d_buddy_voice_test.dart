import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../helpers/fake_local_prefs.dart';
import '../helpers/fake_session.dart';
import '../helpers/fake_voice.dart';
import '../helpers/pump_app.dart';

const Pet _kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
final PetRecord _rec = PetRecord(
  id: 'r1',
  petId: 'p1',
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 9, 1),
  nextDue: DateTime(2027, 1, 1),
);

/// P1d: "Buddy speaks my reminders".
void main() {
  late FakeLocalPrefsService prefs;
  late FakeTtsService tts;
  late FakeSoundModeService sound;

  setUp(() {
    prefs = FakeLocalPrefsService();
    tts = FakeTtsService();
    sound = FakeSoundModeService();
  });

  /// No quiet hours (from == to), so the real clock never matters.
  FakeSession session({String buddy = BuddyChoice.mochi}) => FakeSession(
    settings: UserSettings(buddy: buddy, quietFrom: '00:00', quietTo: '00:00'),
  );

  Future<GoRouter> pump(WidgetTester tester, {FakeSession? s}) async {
    // A reminder tap brings the app to the front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    return pumpApp(
      tester,
      session: s ?? session(),
      petRepository: PetRepositoryFake(pets: const [_kaido]),
      recordRepository: RecordRepositoryFake(records: [_rec]),
      buddyVoiceRepository: BuddyVoiceRepository(
        prefs: prefs,
        tts: tts,
        sound: sound,
      ),
    );
  }

  Future<void> openRecord(
    WidgetTester tester,
    GoRouter router, {
    required bool fromReminder,
  }) async {
    router.pushNamed(
      AppRouteNames.recordDetails,
      pathParameters: {
        AppRouteParams.petId: 'p1',
        AppRouteParams.recordId: 'r1',
      },
      extra: RecordDetailsArgs(fromReminder: fromReminder),
    );
    await tester.pumpAndSettle();
  }

  final Finder speakButton = find.text(RecordDetailsScreen.speakLabel);

  testWidgets('off by default: a reminder tap stays silent, no 🔊', (
    tester,
  ) async {
    final GoRouter router = await pump(tester);
    await openRecord(tester, router, fromReminder: true);
    expect(tts.spoken, isEmpty);
    expect(speakButton, findsNothing);
  });

  testWidgets('on: a reminder tap speaks the notification text once; 🔊 '
      'repeats it', (tester) async {
    prefs.values[BuddyVoiceRepository.voiceOnKey] = true;
    final GoRouter router = await pump(tester);
    await openRecord(tester, router, fromReminder: true);
    expect(tts.spoken, [reminderNoticeBody]);
    expect(speakButton, findsOneWidget);

    await tester.ensureVisible(speakButton);
    await tester.tap(speakButton);
    await tester.pumpAndSettle();
    expect(tts.spoken, [reminderNoticeBody, reminderNoticeBody]);

    // Leaving the screen stops the voice.
    router.pop();
    await tester.pumpAndSettle();
    expect(tts.stops, greaterThanOrEqualTo(1));
  });

  testWidgets('on: opening a record normally never speaks', (tester) async {
    prefs.values[BuddyVoiceRepository.voiceOnKey] = true;
    final GoRouter router = await pump(tester);
    await openRecord(tester, router, fromReminder: false);
    expect(tts.spoken, isEmpty);
    expect(speakButton, findsNothing);
  });

  testWidgets('on but muted / DND: silent, and 🔊 says why', (tester) async {
    prefs.values[BuddyVoiceRepository.voiceOnKey] = true;
    sound.silenced = true;
    final GoRouter router = await pump(tester);
    await openRecord(tester, router, fromReminder: true);
    expect(tts.spoken, isEmpty);
    await tester.ensureVisible(speakButton);
    await tester.tap(speakButton);
    await tester.pumpAndSettle();
    expect(tts.spoken, isEmpty);
    expect(find.textContaining('Do Not Disturb'), findsOneWidget);
  });

  testWidgets('on but no offline voice: silent', (tester) async {
    prefs.values[BuddyVoiceRepository.voiceOnKey] = true;
    tts.offlineVoice = false;
    final GoRouter router = await pump(tester);
    await openRecord(tester, router, fromReminder: true);
    expect(tts.spoken, isEmpty);
  });

  testWidgets('on but quiet hours: silent', (tester) async {
    prefs.values[BuddyVoiceRepository.voiceOnKey] = true;
    final DateTime now = DateTime.now();
    // Quiet hours that cover right now, whatever the time.
    final String from =
        '${((now.hour + 23) % 24).toString().padLeft(2, '0')}:00';
    final String to = '${((now.hour + 1) % 24).toString().padLeft(2, '0')}:59';
    final GoRouter router = await pump(
      tester,
      s: FakeSession(
        settings: UserSettings(
          buddy: BuddyChoice.mochi,
          quietFrom: from,
          quietTo: to,
        ),
      ),
    );
    await openRecord(tester, router, fromReminder: true);
    expect(tts.spoken, isEmpty);
  });

  group('Choose your Buddy switch', () {
    testWidgets('off by default; turning it on is kept on this phone', (
      tester,
    ) async {
      final GoRouter router = await pump(tester);
      router.pushNamed(AppRouteNames.chooseBuddy);
      await tester.pumpAndSettle();
      final Finder sw = find.byKey(const Key('buddyVoiceSwitch'));
      await tester.scrollUntilVisible(
        sw,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<SwitchListTile>(sw).value, isFalse);
      expect(find.text(ChooseBuddyScreen.voiceLabel), findsOneWidget);
      await tester.ensureVisible(sw);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sw, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(sw).value, isTrue);
      expect(prefs.values[BuddyVoiceRepository.voiceOnKey], isTrue);
    });

    testWidgets('hidden with "None"', (tester) async {
      final GoRouter router = await pump(
        tester,
        s: session(buddy: BuddyChoice.none),
      );
      router.pushNamed(AppRouteNames.chooseBuddy);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('buddyVoiceSwitch')), findsNothing);
    });
  });
}
