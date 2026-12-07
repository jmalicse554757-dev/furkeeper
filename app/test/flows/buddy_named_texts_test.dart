import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/ui/clinics/empty_clinics_view.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/guide/guide_screen.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_screen.dart';
import 'package:furkeeper/ui/reminders/notifications_screen.dart';
import 'package:furkeeper/ui/reports/report_problem_screen.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

/// P1 follow-up: signed-in texts name the chosen Buddy; "None" gets
/// neutral words (no Buddy name at all). Missing = Mochi (unchanged).
void main() {
  /// Every Buddy-named text, as a function of `settings.buddy`.
  final Map<String, String Function(String?)> texts = {
    'empty clinics': EmptyClinicsView.title,
    'loading': LoadingSkeletonView.message,
    'guide reviewing': GuideScreen.reviewing,
    'no internet': NoInternetView.text,
    'no pets': NoPetsView.title,
    'delete account': DeleteAccountScreen.mochiLine,
    'allow notifications': AllowNotificationsScreen.title,
    'notifications off': NotificationsScreen.offBody,
    'notifications card': NotificationsScreen.checkedTitle,
    'report problem': ReportProblemScreen.tellText,
  };
  final RegExp anyName = RegExp(r'\b(Mochi|Kiki|Bun|Pip|Shelly)\b');

  test('missing choice = Mochi, as before', () {
    for (final MapEntry<String, String Function(String?)> e in texts.entries) {
      expect(e.value(null), contains('Mochi'), reason: e.key);
    }
  });

  test('each text names the chosen Buddy', () {
    for (final String b in BuddyChoice.buddies) {
      final String name = BuddyChoice.nameOf(b);
      for (final MapEntry<String, String Function(String?)> e
          in texts.entries) {
        final String t = e.value(b);
        expect(t, contains(name), reason: '${e.key} $b');
        expect(anyName.allMatches(t).map((m) => m.group(0)).toSet(), {
          name,
        }, reason: '${e.key} $b: no other Buddy named');
      }
    }
  });

  test('"None" → neutral words, no Buddy name', () {
    for (final MapEntry<String, String Function(String?)> e in texts.entries) {
      final String t = e.value(BuddyChoice.none);
      expect(t, isNotEmpty, reason: e.key);
      expect(t, isNot(matches(anyName)), reason: e.key);
    }
    expect(NoPetsView.title(BuddyChoice.none), 'No pets yet');
  });

  test('the Home tip names the Buddy', () {
    expect(
      BuddyTips.textFor(BuddyTips.home, BuddyChoice.pip),
      startsWith("Hi! I'm Pip."),
    );
    expect(
      BuddyTips.textFor(BuddyTips.home, null),
      startsWith("Hi! I'm Mochi."),
    );
  });

  test('in-app reminder words follow settings.buddy', () {
    const Pet pet = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
    final PetRecord r = PetRecord(
      id: 'r1',
      petId: 'p1',
      type: RecordType.deworming,
      title: 'Deworming',
      dateGiven: DateTime(2026, 7, 30),
      nextDue: DateTime(2026, 10, 30),
    );
    String body(String? buddy) =>
        ReminderPlanner.texts(pet, r, ReminderKind.d3, buddy: buddy).$2;
    expect(
      body(BuddyChoice.kiki),
      'Kaido · Fri, Oct 30. Kiki will remind you again 1 day before.',
    );
    expect(
      body(BuddyChoice.none),
      "Kaido · Fri, Oct 30. You'll get another reminder 1 day before.",
    );
    expect(
      ReminderTimes.from(const UserSettings(buddy: BuddyChoice.bun)).buddy,
      BuddyChoice.bun,
    );
  });

  testWidgets('screens read the choice from BuddyScope', (tester) async {
    Future<void> pump(String? buddy) => tester.pumpWidget(
      MaterialApp(
        home: BuddyScope(
          buddy: buddy,
          child: Scaffold(
            body: NoPetsView(onAddPet: () {}, onOpenGuide: () {}),
          ),
        ),
      ),
    );
    await pump(BuddyChoice.kiki);
    expect(find.text('Kiki is waiting for a friend'), findsOneWidget);
    await pump(BuddyChoice.none);
    expect(find.text('No pets yet'), findsOneWidget);
    expect(find.textContaining(anyName), findsNothing);
  });
}
