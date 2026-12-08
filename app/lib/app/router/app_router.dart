import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/ui/share/share_pdf_viewmodel.dart';
import 'package:furkeeper/ui/auth/consent_screen.dart';
import 'package:furkeeper/ui/auth/consent_viewmodel.dart';
import 'package:furkeeper/ui/auth/forgot_password_viewmodel.dart';
import 'package:furkeeper/ui/auth/log_in_viewmodel.dart';
import 'package:furkeeper/ui/auth/sign_up_viewmodel.dart';
import 'package:furkeeper/ui/legal/legal_screen.dart';
import 'package:furkeeper/ui/auth/forgot_password_screen.dart';
import 'package:furkeeper/ui/auth/log_in_screen.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/auth/sign_up_screen.dart';
import 'package:furkeeper/ui/birthday/birthday_screen.dart';
import 'package:furkeeper/ui/birthday/birthday_viewmodel.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_screen.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_screen.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_viewmodel.dart';
import 'package:furkeeper/ui/clinics/allow_location_screen.dart';
import 'package:furkeeper/ui/clinics/allow_location_viewmodel.dart';
import 'package:furkeeper/ui/clinics/clinic_details_screen.dart';
import 'package:furkeeper/ui/clinics/clinic_details_viewmodel.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';
import 'package:furkeeper/ui/clinics/vet_map_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/app_shell.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/dev/theme_preview_screen.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';
import 'package:furkeeper/ui/guide/guide_article_screen.dart';
import 'package:furkeeper/ui/guide/guide_article_viewmodel.dart';
import 'package:furkeeper/ui/guide/guide_screen.dart';
import 'package:furkeeper/ui/guide/guide_viewmodel.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/onboarding/splash_screen.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';
import 'package:furkeeper/ui/onboarding/welcome_screen.dart';
import 'package:furkeeper/ui/onboarding/welcome_viewmodel.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/add_pet_screen.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';
import 'package:furkeeper/ui/pets/edit_pet_screen.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/ui/profile/privacy_data_screen.dart';
import 'package:furkeeper/ui/profile/profile_screen.dart';
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/share_record_screen.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_screen.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_viewmodel.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/ui/reminders/notifications_screen.dart';
import 'package:furkeeper/ui/reminders/notifications_viewmodel.dart';
import 'package:furkeeper/ui/reports/my_reports_screen.dart';
import 'package:furkeeper/ui/reports/report_problem_screen.dart';
import 'package:furkeeper/ui/reports/send_feedback_screen.dart';

/// The Notifications feed (list and Home bell dot).
NotificationFeed _feed(BuildContext context) => NotificationFeed(
  pets: context.read<PetRepository>(),
  records: context.read<RecordRepository>(),
  users: context.read<UserRepository>(),
  auth: context.read<AuthRepository>(),
  notifications: context.read<NotificationRepository>(),
);

GoRoute _page(String path, String name, Widget screen) {
  return GoRoute(path: path, name: name, builder: (_, _) => screen);
}

/// Every page location in [matches], base first, top (pushed) last.
List<String> _pageLocations(List<RouteMatchBase> matches) => [
  for (final RouteMatchBase match in matches)
    if (match is ShellRouteMatch)
      ..._pageLocations(match.matches)
    else
      match.matchedLocation,
];

/// Builds the app router. Create it once (it listens to the session).
/// Screens with the tab bar live in the shell; all others are full-screen
/// and opened with `push`.
///
/// [splashMinDisplay] is only changed by tests.
GoRouter createAppRouter({
  required SessionState session,
  required SignUpDraft signUpDraft,
  bool includeDevRoutes = kDebugMode,

  /// Debug builds log route changes (paths only; they hold no user data).
  bool logRoutes = false,
  Duration splashMinDisplay = SplashViewModel.defaultMinDisplay,

  /// Tests pin the date (D8 birthdays on Home and the celebration page).
  DateTime Function()? clock,
}) {
  // The redirect reads the router's own current pages (see guardLocation).
  GoRouter? self;
  String location(GoRouterState state) {
    final RouteMatchList? current = self?.routerDelegate.currentConfiguration;
    if (current == null || current.isEmpty) return state.matchedLocation;
    return guardLocation(
      requested: state.matchedLocation,
      currentBase: current.uri.path,
      currentPages: _pageLocations(current.matches),
    );
  }

  return self = GoRouter(
    initialLocation: AppPaths.splash,
    debugLogDiagnostics: logRoutes,
    refreshListenable: Listenable.merge([session, signUpDraft]),
    redirect: (_, state) => redirectFor(
      session,
      hasSignUpDraft: signUpDraft.hasDraft,
      signUpFinishing: signUpDraft.finishing,
      // The page on screen, not go_router's base location (pushed pages).
      location: location(state),
    ),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppPaths.home,
                name: AppRouteNames.home,
                builder: (_, _) => ChangeNotifierProvider(
                  create: (context) => HomeViewModel(
                    feed: _feed(context),
                    reminders: context.read<ReminderRepository>(),
                    birthdays: context.read<BirthdayRepository>(),
                    clock: clock,
                    petRepository: context.read<PetRepository>(),
                    recordRepository: context.read<RecordRepository>(),
                    deleteQueue: context.read<PetDeleteQueue>(),
                    session: session,
                  ),
                  child: const HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppPaths.pets,
                name: AppRouteNames.pets,
                builder: (_, _) => ChangeNotifierProvider(
                  create: (context) => MyPetsViewModel(
                    petRepository: context.read<PetRepository>(),
                    recordRepository: context.read<RecordRepository>(),
                    deleteQueue: context.read<PetDeleteQueue>(),
                    session: session,
                  ),
                  child: const MyPetsScreen(),
                ),
                routes: [
                  GoRoute(
                    path: AppPaths.petDetails,
                    name: AppRouteNames.petDetails,
                    builder: (_, state) => ChangeNotifierProvider(
                      create: (context) => PetDetailsViewModel(
                        petId: state.pathParameters[AppRouteParams.petId]!,
                        petRepository: context.read<PetRepository>(),
                        recordRepository: context.read<RecordRepository>(),
                        deleteQueue: context.read<PetDeleteQueue>(),
                      ),
                      child: const PetDetailsScreen(),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppPaths.vets,
                name: AppRouteNames.vets,
                // ?sos=1 from the SOS pill (BR-22).
                builder: (_, state) => ChangeNotifierProvider(
                  create: (context) => VetMapViewModel(
                    clinics: context.read<ClinicRepository>(),
                    location: context.read<LocationRepository>(),
                  ),
                  child: VetMapScreen(
                    sos: state.uri.queryParameters['sos'] == '1',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _page(
                AppPaths.profile,
                AppRouteNames.profile,
                const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppPaths.splash,
        name: AppRouteNames.splash,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => SplashViewModel(
            session: session,
            minDisplay: splashMinDisplay,
            connection: context.read<ConnectionStatus>(),
          ),
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.welcome,
        name: AppRouteNames.welcome,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => WelcomeViewModel(
            onboardingRepository: context.read<OnboardingRepository>(),
          ),
          child: const WelcomeScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.signUp,
        name: AppRouteNames.signUp,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => SignUpViewModel(
            authRepository: context.read<AuthRepository>(),
            draft: signUpDraft,
          ),
          child: const SignUpScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.consent,
        name: AppRouteNames.consent,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => ConsentViewModel(
            session: session,
            authRepository: context.read<AuthRepository>(),
            userRepository: context.read<UserRepository>(),
            draft: signUpDraft,
          ),
          child: const ConsentScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.logIn,
        name: AppRouteNames.logIn,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) =>
              LogInViewModel(authRepository: context.read<AuthRepository>()),
          child: const LogInScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.forgotPassword,
        name: AppRouteNames.forgotPassword,
        builder: (_, state) => ChangeNotifierProvider(
          create: (context) => ForgotPasswordViewModel(
            authRepository: context.read<AuthRepository>(),
          ),
          child: ForgotPasswordScreen(
            // In `extra`, not the URL: the email never enters the route log.
            initialEmail: switch (state.extra) {
              ForgotPasswordPrefill(:final String email) => email,
              _ => '',
            },
          ),
        ),
      ),
      _page(
        AppPaths.legalTerms,
        AppRouteNames.legalTerms,
        const LegalScreen(document: LegalDocument.terms),
      ),
      _page(
        AppPaths.legalPrivacy,
        AppRouteNames.legalPrivacy,
        const LegalScreen(document: LegalDocument.privacy),
      ),
      GoRoute(
        path: AppPaths.addPet,
        name: AppRouteNames.addPet,
        builder: (_, state) {
          // In `extra`, not the URL: only Consent sends it; lost after an
          // app restart, which gives the normal mode.
          final Object? extra = state.extra;
          final bool firstTime = extra is AddPetFirstTime;
          return ChangeNotifierProvider(
            create: (context) => PetFormViewModel(
              petRepository: context.read<PetRepository>(),
              photos: context.read<PetPhotoService>(),
              reminders: context.read<ReminderRepository>(),
              mode: firstTime ? PetFormMode.addFirstTime : PetFormMode.add,
            ),
            child: AddPetScreen(
              showVerifyEmail: extra is AddPetFirstTime && extra.verifyEmail,
            ),
          );
        },
      ),
      GoRoute(
        path: AppPaths.editPet,
        name: AppRouteNames.editPet,
        builder: (_, state) =>
            EditPetScreen(petId: state.pathParameters[AppRouteParams.petId]!),
      ),
      GoRoute(
        path: AppPaths.addRecord,
        name: AppRouteNames.addRecord,
        builder: (_, state) {
          final Map<String, String> query = state.uri.queryParameters;
          return AddRecordScreen(
            petId: query[AppRouteParams.petQuery],
            recordId: query[AppRouteParams.recordQuery],
            initialType: RecordType.fromWire(query[AppRouteParams.typeQuery]),
            initialTitle: query[AppRouteParams.titleQuery],
          );
        },
      ),
      GoRoute(
        path: AppPaths.recordDetails,
        name: AppRouteNames.recordDetails,
        builder: (_, state) => RecordDetailsScreen(
          petId: state.pathParameters[AppRouteParams.petId]!,
          recordId: state.pathParameters[AppRouteParams.recordId]!,
          fromReminder: switch (state.extra) {
            RecordDetailsArgs(:final bool fromReminder) => fromReminder,
            _ => false,
          },
          settings: () => session.settings,
        ),
      ),
      GoRoute(
        path: AppPaths.petBirthday,
        name: AppRouteNames.petBirthday,
        builder: (_, state) => ChangeNotifierProvider(
          create: (context) => BirthdayViewModel(
            petId: state.pathParameters[AppRouteParams.petId]!,
            petRepository: context.read<PetRepository>(),
            recordRepository: context.read<RecordRepository>(),
            birthdays: context.read<BirthdayRepository>(),
            clock: clock,
          ),
          child: const BirthdayScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.shareRecord,
        name: AppRouteNames.shareRecord,
        // Share with vet (24): the ViewModel is made here from the pet id;
        // the screen reads it with context.watch<SharePdfViewModel>().
        builder: (_, state) => ChangeNotifierProvider(
          create: (context) => SharePdfViewModel(
            petId: state.pathParameters[AppRouteParams.petId]!,
            auth: context.read<AuthRepository>(),
            users: context.read<UserRepository>(),
            pets: context.read<PetRepository>(),
            records: context.read<RecordRepository>(),
            renderer: context.read<SharePdfRenderer>(),
            share: context.read<FileShareService>(),
          ),
          child: const ShareRecordScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.clinicDetails,
        name: AppRouteNames.clinicDetails,
        builder: (_, state) => ChangeNotifierProvider(
          create: (context) => ClinicDetailsViewModel(
            clinicId: state.pathParameters[AppRouteParams.clinicId]!,
            clinics: context.read<ClinicRepository>(),
            share: context.read<FileShareService>(),
            // The distance from the map list (in `extra`, never the URL).
            distanceKm: state.extra is double ? state.extra! as double : null,
          ),
          child: const ClinicDetailsScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.allowNotifications,
        name: AppRouteNames.allowNotifications,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => AllowNotificationsViewModel(
            reminders: context.read<ReminderRepository>(),
          ),
          child: const AllowNotificationsScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.allowLocation,
        name: AppRouteNames.allowLocation,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => AllowLocationViewModel(
            location: context.read<LocationRepository>(),
          ),
          child: const AllowLocationScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.notifications,
        name: AppRouteNames.notifications,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => NotificationsViewModel(
            feed: _feed(context),
            reminders: context.read<ReminderRepository>(),
          ),
          child: const NotificationsScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.chooseBuddy,
        name: AppRouteNames.chooseBuddy,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => ChooseBuddyViewModel(
            users: context.read<UserRepository>(),
            auth: context.read<AuthRepository>(),
            session: session,
            tips: context.read<BuddyTipsRepository>(),
            voice: context.read<BuddyVoiceRepository>(),
          ),
          child: const ChooseBuddyScreen(),
        ),
      ),
      // P1a: the playground's ViewModel (P1c's layout reads it; lazy, so
      // the current screen is unchanged until it does).
      GoRoute(
        path: AppPaths.buddyPlayground,
        name: AppRouteNames.buddyPlayground,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => BuddyPlaygroundViewModel(
            pets: context.read<PetRepository>(),
            records: context.read<RecordRepository>(),
            session: session,
          ),
          child: const BuddyPlaygroundScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.reportProblem,
        name: AppRouteNames.reportProblem,
        builder: (_, state) => ReportProblemScreen(
          initialCategory: switch (state.extra) {
            ReportProblemArgs(:final ReportCategory? category) => category,
            _ => null,
          },
        ),
      ),
      _page(
        AppPaths.myReports,
        AppRouteNames.myReports,
        const MyReportsScreen(),
      ),
      _page(
        AppPaths.sendFeedback,
        AppRouteNames.sendFeedback,
        const SendFeedbackScreen(),
      ),
      _page(
        AppPaths.editProfile,
        AppRouteNames.editProfile,
        const EditProfileScreen(),
      ),
      _page(
        AppPaths.privacyData,
        AppRouteNames.privacyData,
        const PrivacyDataScreen(),
      ),
      _page(
        AppPaths.deleteAccount,
        AppRouteNames.deleteAccount,
        const DeleteAccountScreen(),
      ),
      GoRoute(
        path: AppPaths.guide,
        name: AppRouteNames.guide,
        builder: (_, _) => ChangeNotifierProvider(
          create: (context) => GuideViewModel(
            pets: context.read<PetRepository>(),
            guides: context.read<GuideRepository>(),
          ),
          child: const GuideScreen(),
        ),
      ),
      GoRoute(
        path: AppPaths.guideArticle,
        name: AppRouteNames.guideArticle,
        builder: (_, state) => ChangeNotifierProvider(
          create: (context) => GuideArticleViewModel(
            guideId: state.pathParameters[AppRouteParams.articleId]!,
            petId: state.uri.queryParameters[AppRouteParams.petQuery],
            guides: context.read<GuideRepository>(),
            pets: context.read<PetRepository>(),
            records: context.read<RecordRepository>(),
          ),
          child: const GuideArticleScreen(),
        ),
      ),
      // kDebugMode is a compile-time constant, so release builds drop this code.
      if (kDebugMode && includeDevRoutes) ...[
        _page(
          AppPaths.gallery,
          AppRouteNames.gallery,
          const ScreenGalleryScreen(),
        ),
        _page(
          AppPaths.themePreview,
          AppRouteNames.themePreview,
          const ThemePreviewScreen(),
        ),
      ],
    ],
  );
}
