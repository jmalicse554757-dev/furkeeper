import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_screen.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/result.dart';

import '../helpers/fake_local_prefs.dart';
import '../helpers/fake_session.dart';
import '../helpers/fake_voice.dart';
import '../helpers/pump_app.dart';

class _FlowSession extends FakeSession {
  _FlowSession({super.hasProfile, super.profileName, super.settings});

  @override
  set settings(UserSettings? value) {
    super.settings = value;
    notifyListeners();
  }
}

class _SessionAwareUsers extends UserRepositoryFake {
  _SessionAwareUsers(this.session);

  final _FlowSession session;
  String? lastBuddy;

  @override
  Future<Result<void>> setBuddy({
    required String uid,
    required String buddy,
  }) async {
    final Result<void> result = await super.setBuddy(uid: uid, buddy: buddy);
    if (result is Ok<void>) {
      lastBuddy = buddy;
      session.settings = (session.settings ?? const UserSettings()).copyWith(
        buddy: buddy,
      );
    }
    return result;
  }
}

Future<_SessionAwareUsers> _signedInUsers(_FlowSession session) async {
  final _SessionAwareUsers users = _SessionAwareUsers(session);
  await users.createProfileWithConsent(
    uid: 'c18-user',
    name: 'Joshua',
    email: 'joshua@example.com',
    terms: true,
    dataProcessing: true,
  );
  return users;
}

Pet _pet(DateTime now) => Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Kaido',
  species: Species.dog,
  createdAt: now.subtract(const Duration(days: 90)),
);

PetRecord _record({required DateTime now, required DateTime due}) => PetRecord(
  id: 'record-1',
  petId: 'Pet1aaaaaaaaaaaaaaaa',
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: now.subtract(const Duration(days: 120)),
  nextDue: due,
);

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _chooseBuddy(WidgetTester tester, GoRouter router) async {
  router.pushNamed(AppRouteNames.chooseBuddy);
  await tester.pumpAndSettle();
}

Future<void> _scrollChooseTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ChooseBuddyScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Choose Kiki, Bun, Pip, and Shelly → Home announces the choice; None hides Buddy',
    (tester) async {
      _phone(tester);
      final DateTime now = DateTime.now();
      final _FlowSession session = _FlowSession(
        hasProfile: true,
        profileName: 'Joshua',
        settings: const UserSettings(),
      );
      final _SessionAwareUsers users = await _signedInUsers(session);
      final GoRouter router = await pumpApp(
        tester,
        session: session,
        userRepository: users,
        authRepository: AuthRepositoryFake(
          users: users,
          signedIn: const AppUser(uid: 'c18-user'),
        ),
        petRepository: PetRepositoryFake(pets: [_pet(now)]),
      );
      final SemanticsHandle semantics = tester.ensureSemantics();

      for (final (String id, String name) in [
        (BuddyChoice.kiki, 'Kiki'),
        (BuddyChoice.bun, 'Bun'),
        (BuddyChoice.pip, 'Pip'),
        (BuddyChoice.shelly, 'Shelly'),
      ]) {
        await _chooseBuddy(tester, router);
        await tester.ensureVisible(find.byKey(Key('buddyCard_$id')));
        await tester.tap(find.byKey(Key('buddyCard_$id')));
        await tester.pumpAndSettle();
        expect(users.lastBuddy, id);
        router.pop();
        await tester.pumpAndSettle();

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.bySemanticsLabel('$name, your Buddy'), findsOneWidget);
      }

      await _chooseBuddy(tester, router);
      final Finder none = find.text('None');
      await _scrollChooseTo(tester, none);
      await tester.tap(none);
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r', your Buddy$')), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('voice switch starts off and disappears after choosing None', (
    tester,
  ) async {
    _phone(tester);
    final DateTime now = DateTime.now();
    final _FlowSession session = _FlowSession(
      hasProfile: true,
      settings: const UserSettings(buddy: BuddyChoice.kiki),
    );
    final _SessionAwareUsers users = await _signedInUsers(session);
    final GoRouter router = await pumpApp(
      tester,
      session: session,
      userRepository: users,
      authRepository: AuthRepositoryFake(
        users: users,
        signedIn: const AppUser(uid: 'c18-user'),
      ),
      petRepository: PetRepositoryFake(pets: [_pet(now)]),
    );
    await _chooseBuddy(tester, router);

    final Finder voiceSwitch = find.byKey(const Key('buddyVoiceSwitch'));
    await _scrollChooseTo(tester, voiceSwitch);
    expect(tester.widget<SwitchListTile>(voiceSwitch).value, isFalse);

    final Finder none = find.text('None');
    await _scrollChooseTo(tester, none);
    await tester.tap(none);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('buddyVoiceSwitch')), findsNothing);
  });

  testWidgets('only opening Record details from a reminder tap speaks', (
    tester,
  ) async {
    _phone(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final DateTime now = DateTime.now();
    final FakeLocalPrefsService prefs = FakeLocalPrefsService()
      ..values[BuddyVoiceRepository.voiceOnKey] = true;
    final FakeTtsService tts = FakeTtsService();
    final GoRouter router = await pumpApp(
      tester,
      session: FakeSession(
        hasProfile: true,
        settings: const UserSettings(
          buddy: BuddyChoice.kiki,
          quietFrom: '00:00',
          quietTo: '00:00',
        ),
      ),
      petRepository: PetRepositoryFake(pets: [_pet(now)]),
      recordRepository: RecordRepositoryFake(
        records: [_record(now: now, due: DateTime(2035, 1, 1))],
      ),
      buddyVoiceRepository: BuddyVoiceRepository(
        prefs: prefs,
        tts: tts,
        sound: FakeSoundModeService(),
      ),
    );

    Future<void> openRecord({required bool fromReminder}) async {
      router.pushNamed(
        AppRouteNames.recordDetails,
        pathParameters: {
          AppRouteParams.petId: 'Pet1aaaaaaaaaaaaaaaa',
          AppRouteParams.recordId: 'record-1',
        },
        extra: RecordDetailsArgs(fromReminder: fromReminder),
      );
      await tester.pumpAndSettle();
    }

    await openRecord(fromReminder: true);
    expect(tts.spoken, [reminderNoticeBody]);
    router.pop();
    await tester.pumpAndSettle();

    await openRecord(fromReminder: false);
    expect(tts.spoken, [reminderNoticeBody]);
  });

  testWidgets('an overdue record keeps Buddy out of party and all-done state', (
    tester,
  ) async {
    _phone(tester);
    final DateTime now = DateTime.now();
    final Pet pet = _pet(now);
    final List<PetRecord> records = [
      _record(now: now, due: now.subtract(const Duration(days: 30))),
      _record(
        now: now,
        due: now.subtract(const Duration(days: 10)),
      ).copyWith(id: 'record-2'),
    ];
    final GoRouter _ = await pumpApp(
      tester,
      session: FakeSession(
        hasProfile: true,
        settings: const UserSettings(
          buddy: BuddyChoice.kiki,
          quietFrom: '00:00',
          quietTo: '00:00',
        ),
      ),
      petRepository: PetRepositoryFake(pets: [pet]),
      recordRepository: RecordRepositoryFake(records: records),
    );

    expect(find.text('Done'), findsOneWidget);
    final BuddyImage buddyBefore = tester.widget(
      find.byKey(const Key('homeBuddy')),
    );
    expect(buddyBefore.state, BuddyState.remind);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final BuddyImage buddyAfter = tester.widget(
      find.byKey(const Key('homeBuddy')),
    );
    expect(buddyAfter.state, BuddyState.remind);
    expect(find.textContaining('All done'), findsNothing);
    expect(find.textContaining('All caught up'), findsNothing);
  });
}
