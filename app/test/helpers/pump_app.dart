import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_fake.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/services/location_service.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository_fake.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/offline/offline_banner.dart';

import 'fake_connectivity.dart';

import 'fake_local_prefs.dart';
import 'fake_voice.dart';
import 'fake_location_service.dart';
import 'fake_pet_photo_service.dart';
import 'fake_export_service.dart';
import 'fake_profile_photo_service.dart';
import 'fake_share_pdf_renderer.dart';
import 'fake_report_repositories.dart';
import 'fake_report_service.dart';
import 'fake_session.dart';

/// Pumps the whole app with fakes (no Firebase, no prefs plugin, no
/// network). Starts at Splash, like the real app.
///
/// By default the session is ready, so the app settles on Home.
Future<GoRouter> pumpApp(
  WidgetTester tester, {
  SessionState? session,
  SignUpDraft? signUpDraft,
  bool includeDevRoutes = true,
  OnboardingRepository? onboardingRepository,
  AuthRepository? authRepository,
  UserRepository? userRepository,
  PetRepository? petRepository,
  RecordRepository? recordRepository,
  ReminderRepository? reminderRepository,
  NotificationRepository? notificationRepository,
  ClinicRepository? clinicRepository,
  LocationService? locationService,
  bool locationExplainerShown = true,
  BuddyTipsRepository? buddyTipsRepository,
  BuddyVoiceRepository? buddyVoiceRepository,
  GuideRepository? guideRepository,
  FakeConnectivityService? connectivity,
  PendingWrites? pendingWrites,
  PetPhotoService? petPhotoService,
  PetDeleteQueue? petDeleteQueue,
  ReportRepository? reportRepository,
  FeedbackRepository? feedbackRepository,
  DeviceInfoService? deviceInfoService,
  DeviceRepository? deviceRepository,
  DataExportRepository? dataExportRepository,
  AccountRepository? accountRepository,
  AccountNotices? accountNotices,
  ProfilePhotoService? profilePhotoService,
  SharePdfRenderer? sharePdfRenderer,
  FileShareService? fileShareService,
  BirthdayRepository? birthdayRepository,
  DateTime Function()? clock,
  bool settle = true,
}) async {
  final SignUpDraft draft = signUpDraft ?? SignUpDraft();
  final UserRepository users = userRepository ?? UserRepositoryFake();
  final AuthRepository auth =
      authRepository ?? AuthRepositoryFake(users: users);
  final PetRepository pets = petRepository ?? PetRepositoryFake();
  final SessionState sessionState = session ?? FakeSession();
  final GoRouter router = createAppRouter(
    session: sessionState,
    signUpDraft: draft,
    includeDevRoutes: includeDevRoutes,
    splashMinDisplay: Duration.zero,
    clock: clock,
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<OnboardingRepository>.value(
          value: onboardingRepository ?? OnboardingRepositoryFake(seen: true),
        ),
        Provider<PetRepository>.value(value: pets),
        Provider<RecordRepository>.value(
          value: recordRepository ?? RecordRepositoryFake(),
        ),
        Provider<ClinicRepository>.value(
          value: clinicRepository ?? ClinicRepositoryFake(),
        ),
        ChangeNotifierProvider<ConnectionStatus>(
          create: (_) => ConnectionStatus(
            service: connectivity ?? FakeConnectivityService(),
          ),
        ),
        ChangeNotifierProvider<PendingWrites>.value(
          value: pendingWrites ?? PendingWrites(),
        ),
        Provider<GuideRepository>.value(
          value: guideRepository ?? GuideRepositoryFake(),
        ),
        // Tips off unless a test turns them on (BR-28 tests).
        Provider<BuddyVoiceRepository>.value(
          value:
              buddyVoiceRepository ??
              BuddyVoiceRepository(
                prefs: FakeLocalPrefsService(),
                tts: FakeTtsService(),
                sound: FakeSoundModeService(),
              ),
        ),
        Provider<BuddyTipsRepository>.value(
          value:
              buddyTipsRepository ??
              BuddyTipsRepository(
                prefs: FakeLocalPrefsService()
                  ..values[BuddyTipsRepository.tipsOnKey] = false,
              ),
        ),
        Provider<LocationRepository>.value(
          value: LocationRepository(
            service: locationService ?? FakeLocationService(),
            // Explainer (16) already shown: the map opens on the place list.
            prefs: FakeLocalPrefsService()
              ..values['location.explainerShown'] = locationExplainerShown,
          ),
        ),
        Provider<NotificationRepository>.value(
          value: notificationRepository ?? NotificationRepositoryFake(),
        ),
        Provider<ReminderRepository>.value(
          // Explainer already shown: flows that add a pet go on as before.
          value: reminderRepository ?? ReminderRepositoryFake(shown: true),
        ),
        // D8: every birthday card already seen unless a test passes one.
        Provider<BirthdayRepository>.value(
          value: birthdayRepository ?? BirthdayRepositoryFake(seenAll: true),
        ),
        Provider<PetPhotoService>.value(
          value: petPhotoService ?? FakePetPhotoService([]),
        ),
        // M9: Report a problem (12), My reports (26), Send feedback (27).
        Provider<ReportRepository>.value(
          value: reportRepository ?? FakeReportRepository(),
        ),
        Provider<FeedbackRepository>.value(
          value: feedbackRepository ?? FakeFeedbackRepository(),
        ),
        Provider<DeviceInfoService>.value(
          value: deviceInfoService ?? FakeDeviceInfoService(),
        ),
        // M10 (BR-06).
        Provider<DeviceRepository>.value(
          value: deviceRepository ?? DeviceRepositoryFake(),
        ),
        Provider<DataExportRepository>.value(
          value: dataExportRepository ?? DataExportRepositoryFake(),
        ),
        Provider<AccountRepository>.value(
          value: accountRepository ?? AccountRepositoryFake(auth),
        ),
        ChangeNotifierProvider<AccountNotices>.value(
          value: accountNotices ?? AccountNotices(),
        ),
        Provider<ProfilePhotoService>.value(
          value: profilePhotoService ?? FakeProfilePhotoService(),
        ),
        Provider<SharePdfRenderer>.value(
          value: sharePdfRenderer ?? FakeSharePdfRenderer(),
        ),
        Provider<FileShareService>.value(
          value: fileShareService ?? FakeFileShareService(),
        ),
        Provider<UserRepository>.value(value: users),
        Provider<AuthRepository>.value(value: auth),
        ChangeNotifierProvider<SignUpDraft>.value(value: draft),
        if (petDeleteQueue != null)
          ChangeNotifierProvider<PetDeleteQueue>.value(value: petDeleteQueue)
        else
          ChangeNotifierProvider<PetDeleteQueue>(
            create: (_) => PetDeleteQueue(repository: pets, auth: auth),
          ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (context, child) => buddyScopeFor(
          sessionState,
          OfflineFrame(child: child ?? const SizedBox.shrink()),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}
