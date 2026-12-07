import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_screen.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_screen.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// Records the Buddy the screen saves.
class _SpyUsers extends UserRepositoryFake {
  String? savedBuddy;

  @override
  Future<Result<void>> setBuddy({required String uid, required String buddy}) {
    savedBuddy = buddy;
    return super.setBuddy(uid: uid, buddy: buddy);
  }
}

/// Scrolls Choose your Buddy's own list until [target] shows.
Future<void> _scrollTo(WidgetTester tester, Finder target) =>
    tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ChooseBuddyScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('Choose your Buddy (20)', () {
    late _SpyUsers users;
    late FakeSession session;
    late FakeLocalPrefsService prefs;

    Future<GoRouter> open(WidgetTester tester) async {
      _phone(tester);
      users = _SpyUsers();
      await users.createProfileWithConsent(
        uid: 'u1',
        name: 'Ana',
        email: 'ana@example.com',
        terms: true,
        dataProcessing: true,
      );
      session = FakeSession(hasProfile: true, settings: const UserSettings());
      prefs = FakeLocalPrefsService();
      final GoRouter router = await pumpApp(
        tester,
        session: session,
        userRepository: users,
        authRepository: AuthRepositoryFake(
          users: users,
          signedIn: const AppUser(uid: 'u1'),
        ),
        buddyTipsRepository: BuddyTipsRepository(prefs: prefs),
      );
      router.pushNamed(AppRouteNames.chooseBuddy);
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('Mochi selected; every Buddy can be picked; tips switch on', (
      tester,
    ) async {
      await open(tester);
      expect(find.text(ChooseBuddyScreen.title), findsOneWidget);
      final SemanticsHandle h = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Mochi'))),
        matchesSemantics(
          label: 'Mochi. Loyal and always on time',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      // P1a: no "Coming soon"; each Buddy card is a pickable button.
      expect(find.text('Coming soon'), findsNothing);
      for (final BuddyProfile b in BuddyProfile.all) {
        expect(
          tester.getSemantics(
            find.bySemanticsLabel('${b.name}. ${b.cardLine}'),
          ),
          matchesSemantics(
            label: '${b.name}. ${b.cardLine}',
            isButton: true,
            isSelected: b.id == BuddyChoice.mochi,
            hasSelectedState: true,
            isInMutuallyExclusiveGroup: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
          reason: b.name,
        );
      }
      h.dispose();
      await _scrollTo(
        tester,
        find.widgetWithText(SwitchListTile, ChooseBuddyScreen.tipsLabel),
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, ChooseBuddyScreen.tipsLabel),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('P1a: each Buddy saves its id to settings.buddy', (
      tester,
    ) async {
      await open(tester);
      for (final BuddyProfile b in BuddyProfile.all.reversed) {
        await tester.tap(find.byKey(Key('buddyCard_${b.id}')));
        await tester.pumpAndSettle();
        expect(users.savedBuddy, b.id, reason: b.name);
      }
    });

    testWidgets('None saves settings.buddy = none (BR-27)', (tester) async {
      await open(tester);
      await tester.tap(find.text('None'));
      await tester.pumpAndSettle();
      expect(users.savedBuddy, BuddyChoice.none);
    });

    testWidgets('tips switch is kept on the phone (BR-28)', (tester) async {
      await open(tester);
      await _scrollTo(
        tester,
        find.widgetWithText(SwitchListTile, ChooseBuddyScreen.tipsLabel),
      );
      await tester.tap(
        find.widgetWithText(SwitchListTile, ChooseBuddyScreen.tipsLabel),
      );
      await tester.pumpAndSettle();
      expect(prefs.values[BuddyTipsRepository.tipsOnKey], isFalse);
    });

    testWidgets('"See what your Buddy can do" opens the playground', (
      tester,
    ) async {
      await open(tester);
      await _scrollTo(tester, find.text(ChooseBuddyScreen.playgroundLabel));
      await tester.tap(find.text(ChooseBuddyScreen.playgroundLabel));
      await tester.pumpAndSettle();
      expect(find.byType(BuddyPlaygroundScreen), findsOneWidget);
    });
  });

  group('Buddy playground (21)', () {
    String asset(WidgetTester tester) {
      final SvgPicture svg = tester.widget(
        find.descendant(
          of: find.byKey(const Key('playgroundBuddy')),
          matching: find.byType(SvgPicture),
        ),
      );
      return (svg.bytesLoader as SvgAssetLoader).assetName;
    }

    testWidgets('the ViewModel actions update the Buddy stage', (tester) async {
      _phone(tester);
      final GoRouter router = await pumpApp(
        tester,
        session: FakeSession(
          settings: const UserSettings(quietFrom: '00:00', quietTo: '00:00'),
        ),
      );
      router.pushNamed(AppRouteNames.buddyPlayground);
      await tester.pumpAndSettle();
      expect(find.text(BuddyMood.line(BuddyState.idle)), findsOneWidget);
      expect(asset(tester), AppAssets.mochiHello);

      const Map<String, (BuddyState, String)> chips = {
        'Reminder': (BuddyState.remind, AppAssets.mochiRemind),
        'Celebrate': (BuddyState.party, AppAssets.mochiParty),
        'Sleep': (BuddyState.sleep, AppAssets.mochiSleep),
        'Say hi': (BuddyState.idle, AppAssets.mochiHello),
      };
      for (final MapEntry<String, (BuddyState, String)> c in chips.entries) {
        await tester.tap(find.text(c.key));
        await tester.pumpAndSettle();
        expect(asset(tester), c.value.$2);
        switch (c.key) {
          case 'Reminder':
            expect(find.textContaining('Nothing is due'), findsOneWidget);
          case 'Celebrate':
            expect(find.textContaining('done'), findsOneWidget);
          case 'Sleep':
            expect(find.textContaining('Reminders wait until'), findsOneWidget);
          case 'Say hi':
            expect(find.text(BuddyMood.line(BuddyState.idle)), findsOneWidget);
        }
      }
      // Petting with motion off (tests) does nothing and doesn't throw.
      await tester.tap(find.byKey(const Key('playgroundBuddy')));
      await tester.pumpAndSettle();
    });
  });
}
