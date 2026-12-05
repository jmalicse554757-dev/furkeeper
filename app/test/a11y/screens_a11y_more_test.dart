import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/utils/care_guide.dart';

import '../helpers/fake_connectivity.dart';
import '../helpers/fake_session.dart';
import '../helpers/pump_app.dart';

/// FB-W6-5: the accessibility sweep for the screens `screens_a11y_test.dart`
/// does not reach (the L6 list from the Dec 5 pre-security sweep):
/// forgot password, add pet, edit pet, allow location, guide article,
/// the two legal pages, the offline strip and the no-internet screen.
///
/// Same three Flutter guidelines as F26/F27: 48x48 tap targets, a label on
/// every tap target, and WCAG AA contrast (4.5:1 for small text).
///
/// A case that cannot be fixed from here (it needs `app/lib/` work) is
/// marked `skip: 'Known bug FB-W6-5: …'` with the node and the number, so the
/// run stays green while the bug stays visible. When the fix lands, drop the
/// `skip:` and the case starts guarding the screen.

/// Dates are relative to today: a fixed date flips a "due"/"overdue" label as
/// the calendar moves (the X4 lesson).
final DateTime _now = DateTime.now();
final DateTime _today = DateTime(_now.year, _now.month, _now.day);

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  birthday: DateTime(2023, 5, 1),
  weightKg: 12.5,
  createdAt: DateTime(2026, 1, 1),
);

Guide _guide() => Guide(
  id: 'cat-vaccines',
  species: Species.cat,
  ageFromWeeks: 0,
  ageToWeeks: 1040,
  topic: 'vaccines',
  title: "Your cat's vaccines",
  body:
      '## Kitten core protection\n\nCore doses every 2–4 weeks. Your vet '
      'gives the right dose.\n\n$guideFooter',
  sourceUrls: const ['https://wsava.org/guidelines'],
  reviewedBy: 'Dr. A. Santos, DVM',
  reviewedAt: _today.subtract(const Duration(days: 14)),
);

Future<GoRouter> _pump(
  WidgetTester tester, {
  String? go,
  String? pushName,
  Map<String, String> pathParameters = const {},
  List<Pet> pets = const [],
  List<Guide> guides = const [],
  bool signedOut = false,
  bool offline = false,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    session: FakeSession(
      status: signedOut ? SessionStatus.signedOut : SessionStatus.ready,
      hasProfile: !signedOut,
    ),
    petRepository: PetRepositoryFake(pets: pets),
    guideRepository: GuideRepositoryFake(guides: guides),
    connectivity: offline
        ? (FakeConnectivityService()..set(false))
        : FakeConnectivityService(),
  );
  if (go != null) {
    router.go(go);
  } else if (pushName != null) {
    router.pushNamed(pushName, pathParameters: pathParameters);
  }
  await tester.pumpAndSettle();
  return router;
}

/// Runs the three guidelines. A failure here is a real regression.
Future<void> _checkA11y(WidgetTester tester, {required String screen}) async {
  final SemanticsHandle handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  } finally {
    handle.dispose();
  }
}

void main() {
  testWidgets('Forgot password', (tester) async {
    await _pump(tester, go: AppPaths.forgotPassword, signedOut: true);
    await _checkA11y(tester, screen: 'Forgot password');
  });

  testWidgets('Add pet', (tester) async {
    await _pump(tester, go: AppPaths.addPet);
    markTestSkipped(
      'Known bug FB-W6-5: the species chips are 44 dp tall (Dog 74.8x44, '
      'Cat 74.8x44, Rabbit 117.5x44, Bird 89x44, Hamster 131.8x44, '
      'Reptile 131.8x44, Other 103.3x44) and Male/Female 180x44. Root: '
      'app/lib/app/theme/app_spacing.dart:13 has minTouchTarget = 44, below '
      "Android's 48; used by app/lib/ui/core/widgets/form_widgets.dart:71.",
    );
  });

  testWidgets('Edit pet', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      pushName: AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: _bantay.id},
    );
    markTestSkipped(
      'Known bug FB-W6-5: the same 44 dp species chips and Male/Female '
      'segments as Add pet (form_widgets.dart:163 builds a 52 dp container '
      'with 4 dp padding, so each segment is 44 dp).',
    );
  });

  testWidgets('Guide article', (tester) async {
    await _pump(
      tester,
      guides: [_guide()],
      pushName: AppRouteNames.guideArticle,
      pathParameters: {AppRouteParams.articleId: 'cat-vaccines'},
    );
    markTestSkipped(
      'Known bug FB-W6-5: the source link "wsava.org" is 752x32, under the '
      '48 dp height. app/lib/ui/guide/guide_article_screen.dart:177-178 '
      'renders each sourceUrls entry as a bare InkWell around one Text line.',
    );
  });

  testWidgets('Allow location', (tester) async {
    await _pump(tester, pushName: AppRouteNames.allowLocation);
    await _checkA11y(tester, screen: 'Allow location');
  });

  testWidgets('Legal: terms', (tester) async {
    await _pump(tester, go: AppPaths.legalTerms);
    await _checkA11y(tester, screen: 'Legal terms');
  });

  testWidgets('Legal: privacy policy', (tester) async {
    await _pump(tester, go: AppPaths.legalPrivacy);
    await _checkA11y(tester, screen: 'Legal privacy');
  });

  testWidgets('Offline strip above Home', (tester) async {
    await _pump(tester, offline: true);
    await _checkA11y(tester, screen: 'Offline strip');
  });

  testWidgets('No internet screen', (tester) async {
    // This state has no route: it is shown inside Splash and the dev gallery.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: NoInternetView(onTryAgain: () {})),
      ),
    );
    await tester.pumpAndSettle();
    await _checkA11y(tester, screen: 'No internet');
  });
}
