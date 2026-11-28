import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/ui/clinics/empty_clinics_view.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';

/// Gallery state views have no real actions.
void _noop() {}

const Map<String, String> _petParams = {AppRouteParams.petId: 'demo'};
const Map<String, String> _recordParams = {
  AppRouteParams.petId: 'demo',
  AppRouteParams.recordId: 'demo',
};

/// One row in the gallery: either a route or a state widget.
class GalleryEntry {
  const GalleryEntry.route(
    this.number,
    this.name,
    String this.routeName, {
    this.params = const {},
    this.inTabs = false,
  }) : stateView = null;

  const GalleryEntry.state(this.number, this.name, Widget this.stateView)
    : routeName = null,
      params = const {},
      inTabs = false;

  /// Null when the screen isn't in the prototype.
  final int? number;
  final String name;
  final String? routeName;
  final Map<String, String> params;
  final bool inTabs;
  final Widget? stateView;
}

/// All 32 prototype screens, in order.
const List<GalleryEntry> galleryScreens = [
  GalleryEntry.route(1, 'Splash', AppRouteNames.splash),
  GalleryEntry.route(2, 'Welcome', AppRouteNames.welcome),
  GalleryEntry.route(3, 'Sign up', AppRouteNames.signUp),
  GalleryEntry.route(4, 'Privacy consent', AppRouteNames.consent),
  GalleryEntry.route(5, 'Add first pet', AppRouteNames.addPet),
  GalleryEntry.route(6, 'Home', AppRouteNames.home, inTabs: true),
  GalleryEntry.route(
    7,
    'Pet details',
    AppRouteNames.petDetails,
    params: _petParams,
    inTabs: true,
  ),
  GalleryEntry.route(8, 'Add record', AppRouteNames.addRecord),
  GalleryEntry.route(9, 'Vet map', AppRouteNames.vets, inTabs: true),
  GalleryEntry.route(
    10,
    'Clinic details',
    AppRouteNames.clinicDetails,
    params: {AppRouteParams.clinicId: 'demo'},
  ),
  GalleryEntry.route(11, 'Profile', AppRouteNames.profile, inTabs: true),
  GalleryEntry.route(12, 'Report a problem', AppRouteNames.reportProblem),
  GalleryEntry.route(13, 'Log in', AppRouteNames.logIn),
  GalleryEntry.route(14, 'Forgot password', AppRouteNames.forgotPassword),
  GalleryEntry.route(
    15,
    'Allow notifications',
    AppRouteNames.allowNotifications,
  ),
  GalleryEntry.route(16, 'Allow location', AppRouteNames.allowLocation),
  GalleryEntry.state(
    17,
    'Empty: no pets yet',
    NoPetsView(onAddPet: _noop, onOpenGuide: _noop),
  ),
  GalleryEntry.state(18, 'Empty: no clinics found', EmptyClinicsView()),
  GalleryEntry.state(19, 'Loading skeleton', LoadingSkeletonView()),
  GalleryEntry.route(20, 'Choose your Buddy', AppRouteNames.chooseBuddy),
  GalleryEntry.route(
    21,
    'Buddy actions playground',
    AppRouteNames.buddyPlayground,
  ),
  GalleryEntry.route(22, 'Notifications', AppRouteNames.notifications),
  GalleryEntry.route(
    23,
    'Record details',
    AppRouteNames.recordDetails,
    params: _recordParams,
  ),
  GalleryEntry.route(
    24,
    'Share with vet (PDF)',
    AppRouteNames.shareRecord,
    params: _recordParams,
  ),
  GalleryEntry.route(25, 'Delete account', AppRouteNames.deleteAccount),
  GalleryEntry.route(26, 'My reports', AppRouteNames.myReports),
  GalleryEntry.route(27, 'Send feedback', AppRouteNames.sendFeedback),
  GalleryEntry.route(28, 'Privacy and your data', AppRouteNames.privacyData),
  GalleryEntry.state(29, 'No internet', NoInternetView(onTryAgain: _noop)),
  GalleryEntry.route(30, 'Edit profile', AppRouteNames.editProfile),
  GalleryEntry.route(31, 'Pet care guide', AppRouteNames.guide),
  GalleryEntry.route(
    32,
    'Guide: vaccines',
    AppRouteNames.guideArticle,
    params: {AppRouteParams.articleId: 'vaccines'},
  ),
];

/// Pages that aren't one of the 32 prototype screens.
const List<GalleryEntry> galleryExtras = [
  GalleryEntry.route(null, 'My pets', AppRouteNames.pets, inTabs: true),
  // The demo id isn't a real pet: shows the "no longer here" state.
  GalleryEntry.route(
    null,
    'Edit pet',
    AppRouteNames.editPet,
    params: _petParams,
  ),
  GalleryEntry.route(null, 'Theme preview', AppRouteNames.themePreview),
  GalleryEntry.route(null, 'Terms', AppRouteNames.legalTerms),
  GalleryEntry.route(null, 'Privacy Policy', AppRouteNames.legalPrivacy),
];

/// Label of the debug sign-out tile. CI greps the release build for it.
const String debugSignOutLabel = 'Sign out (debug)';

/// Label of the debug test-reminder tile (M5 smoke check).
const String debugTestReminderLabel = 'Send a test reminder in 1 minute';

/// Label of the debug "show now" tile.
const String debugShowNowLabel = 'Show a test notification now';

/// The snackbar after a debug test.
String testNoticeText(TestNotice result, {required bool now}) {
  if (!result.allowed) {
    return 'Notifications are off for this app. Turn them on in Android '
        'settings, then try again.';
  }
  return now
      ? 'Test notification sent. Check the notification shade.'
      : 'Test reminder set for 1 minute (${result.waiting} waiting on this '
            'phone). Android may show it a few minutes late.';
}

/// Debug-only list of every screen, so each one can be opened by hand.
class ScreenGalleryScreen extends StatelessWidget {
  const ScreenGalleryScreen({super.key});

  void _open(BuildContext context, GalleryEntry entry) {
    final Widget? stateView = entry.stateView;
    final String? routeName = entry.routeName;

    if (stateView != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(entry.name)),
            body: stateView,
          ),
        ),
      );
    } else if (routeName != null && entry.inTabs) {
      context.goNamed(routeName, pathParameters: entry.params);
    } else if (routeName != null) {
      context.pushNamed(routeName, pathParameters: entry.params);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<GalleryEntry> entries = [...galleryScreens, ...galleryExtras];

    return Scaffold(
      appBar: AppBar(title: const Text('Screen gallery')),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
        itemCount: entries.length + 3,
        itemBuilder: (context, index) {
          // Debug only (this screen is compiled out of release builds; CI
          // checks the text is gone). Real sign-out comes with Profile.
          if (index == 0) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.gutter,
              ),
              leading: const Icon(Icons.logout),
              title: const Text(debugSignOutLabel),
              onTap: () => context.read<AccountRepository>().signOut(),
            );
          }
          if (index == 1 || index == 2) {
            final bool now = index == 2;
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.gutter,
              ),
              leading: Icon(
                now
                    ? Icons.notification_add_outlined
                    : Icons.notifications_active_outlined,
              ),
              title: Text(now ? debugShowNowLabel : debugTestReminderLabel),
              subtitle: Text(
                now ? 'Should appear at once' : 'Lock the phone and wait',
              ),
              onTap: () async {
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                  context,
                );
                final ReminderRepository reminders = context
                    .read<ReminderRepository>();
                final TestNotice result = now
                    ? await reminders.showTestNow()
                    : await reminders.sendTestReminder(
                        const Duration(minutes: 1),
                      );
                messenger.showSnackBar(
                  SnackBar(content: Text(testNoticeText(result, now: now))),
                );
              },
            );
          }
          final GalleryEntry entry = entries[index - 3];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.gutter,
            ),
            leading: Text('${entry.number ?? '–'}'),
            title: Text(entry.name),
            subtitle: entry.stateView == null ? null : const Text('State'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, entry),
          );
        },
      ),
    );
  }
}
