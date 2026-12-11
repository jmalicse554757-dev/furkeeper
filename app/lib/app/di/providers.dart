import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_local.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/guide/draft_guides.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/crash_reporting_service.dart';
import 'package:furkeeper/data/services/connectivity_service.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_firebase.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository_firestore.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository_firestore.dart';
import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_local.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_firestore.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_firestore.dart';
import 'package:furkeeper/data/repositories/crash/crash_reporting_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository_firestore.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_firestore.dart';
import 'package:furkeeper/data/services/guide_firestore_service.dart';
import 'package:furkeeper/data/services/auth_service.dart';
import 'package:furkeeper/data/services/google_sign_in_service.dart';
import 'package:furkeeper/data/services/clinic_firestore_service.dart';
import 'package:furkeeper/data/services/local_notification_service.dart';
import 'package:furkeeper/data/services/sound_mode_service.dart';
import 'package:furkeeper/data/services/tts_service.dart';
import 'package:furkeeper/data/services/location_service.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/notification_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/record_firestore_service.dart';
import 'package:furkeeper/data/services/report_firestore_service.dart';
import 'package:furkeeper/data/services/device_firestore_service.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/data/services/export_firestore_service.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/data/services/firestore_cache_cleaner.dart';
import 'package:furkeeper/data/services/user_firestore_service.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/core/session/account_watcher.dart';
import 'package:furkeeper/ui/share/share_pdf_layout.dart';
import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

/// App-wide services, repositories and session state, wired to the real
/// Firebase project of the flavor. Tests use fakes instead.
///
/// [googleSignIn] is created and initialized once in the flavor's main.
/// Screen ViewModels are created per screen, in the router.
///
/// [draftGuides]: Plan B, the unreviewed tools/guides_seed drafts in the
/// guide. Only the dev entry turns it on, and only debug builds use it
/// (`kDebugMode`), so release builds never contain the drafts.
List<SingleChildWidget> appProviders({
  required GoogleSignInService googleSignIn,
  bool draftGuides = false,
}) => [
  // Services: one per outside system.
  Provider<LocalPrefsService>(create: (_) => LocalPrefsService()),
  Provider<AuthService>(
    create: (_) => FirebaseAuthService(FirebaseAuth.instance),
  ),
  Provider<GoogleSignInService>.value(value: googleSignIn),
  Provider<UserFirestoreService>(
    create: (_) => FirestoreUserService(FirebaseFirestore.instance),
  ),
  Provider<PetFirestoreService>(
    create: (_) => FirestorePetService(FirebaseFirestore.instance),
  ),
  // Pet photos stay on this phone in Phase 1 (no Cloud Storage).
  Provider<LocalPetPhotoService>(create: (_) => LocalPetPhotoService.device()),
  Provider<PetPhotoService>(
    create: (context) => context.read<LocalPetPhotoService>(),
  ),
  Provider<ProfilePhotoService>(
    create: (context) => context.read<LocalPetPhotoService>(),
  ),
  Provider<RecordPhotoService>(
    create: (context) => context.read<LocalPetPhotoService>(),
  ),
  // M5: reminders are scheduled on this phone (no server in Phase 1).
  Provider<LocalNotificationService>(
    create: (_) => FlutterLocalNotificationService(),
  ),
  // M6: clinics from Firestore; location from the phone only (BR-23).
  Provider<ClinicFirestoreService>(
    create: (_) => FirestoreClinicService(FirebaseFirestore.instance),
  ),
  Provider<LocationService>(create: (_) => GeolocatorLocationService()),
  Provider<ConnectivityService>(create: (_) => PlusConnectivityService()),
  // M12: published guides only (read-only).
  Provider<GuideFirestoreService>(
    create: (_) => FirestoreGuideService(FirebaseFirestore.instance),
  ),
  Provider<NotificationFirestoreService>(
    create: (_) => FirestoreNotificationService(FirebaseFirestore.instance),
  ),
  Provider<RecordFirestoreService>(
    create: (_) => FirestoreRecordService(FirebaseFirestore.instance),
  ),
  // M9: reports, feedback and their daily counters; the phone facts a
  // report attaches (BR-33).
  Provider<ReportFirestoreService>(
    create: (_) => FirestoreReportService(FirebaseFirestore.instance),
  ),
  Provider<DeviceInfoService>(create: (_) => PlusDeviceInfoService()),
  Provider<CrashReportingService>(
    create: (_) => FirebaseCrashReportingService(FirebaseCrashlytics.instance),
  ),
  // M10 (BR-35): Download my data reads + the share sheet.
  Provider<ExportFirestoreService>(
    create: (_) => FirestoreExportService(FirebaseFirestore.instance),
  ),
  Provider<FileShareService>(create: (_) => SharePlusFileShareService()),
  // Share with vet PDF layout (BR-26: built on the phone). The designed
  // layout (C11); BasicSharePdfRenderer stays as the plain fallback.
  Provider<SharePdfRenderer>(create: (_) => const SharePdfLayoutRenderer()),
  // M10 (BR-06): users/{uid}/devices.
  Provider<DeviceFirestoreService>(
    create: (_) => FirestoreDeviceService(FirebaseFirestore.instance),
  ),

  // Repositories.
  // D8: birthday celebrations already shown on this phone.
  Provider<BirthdayRepository>(
    create: (context) =>
        BirthdayRepositoryLocal(prefs: context.read<LocalPrefsService>()),
  ),
  Provider<OnboardingRepository>(
    create: (context) =>
        OnboardingRepositoryLocal(prefs: context.read<LocalPrefsService>()),
  ),
  ChangeNotifierProvider<ConnectionStatus>(
    create: (context) =>
        ConnectionStatus(service: context.read<ConnectivityService>()),
  ),
  Provider<UserRepository>(
    create: (context) => UserRepositoryFirestore(
      service: context.read<UserFirestoreService>(),
      wake: context.read<ConnectionStatus>().backOnline,
    ),
  ),
  Provider<AuthRepository>(
    create: (context) => AuthRepositoryFirebase(
      auth: context.read<AuthService>(),
      google: context.read<GoogleSignInService>(),
      users: context.read<UserRepository>(),
      // 15.7: clear the cache a sign-out asked for, before signing in.
      beforeSignIn: () => clearFirestoreCacheBeforeSignIn(
        prefs: context.read<LocalPrefsService>(),
        terminateAndClear: terminateAndClearFirestore,
      ),
    ),
  ),
  // M11: changes waiting to sync and sync errors (BR-38); before the
  // repositories that feed it.
  ChangeNotifierProvider<PendingWrites>(
    create: (context) =>
        PendingWrites(users: context.read<AuthRepository>().watchUser()),
  ),
  Provider<PetRepository>(
    create: (context) => PetRepositoryFirestore(
      service: context.read<PetFirestoreService>(),
      photos: context.read<PetPhotoService>(),
      auth: context.read<AuthRepository>(),
      recordPhotos: context.read<RecordPhotoService>(),
      pending: context.read<PendingWrites>(),
      wake: context.read<ConnectionStatus>().backOnline,
    ),
  ),
  Provider<RecordRepository>(
    create: (context) => RecordRepositoryFirestore(
      service: context.read<RecordFirestoreService>(),
      photos: context.read<RecordPhotoService>(),
      auth: context.read<AuthRepository>(),
      pending: context.read<PendingWrites>(),
      wake: context.read<ConnectionStatus>().backOnline,
    ),
  ),

  Provider<GuideRepository>(
    create: (context) {
      final GuideRepository published = GuideRepositoryFirestore(
        service: context.read<GuideFirestoreService>(),
      );
      return kDebugMode && draftGuides
          ? DraftGuidesRepository(inner: published)
          : published;
    },
  ),
  Provider<ClinicRepository>(
    create: (context) => ClinicRepositoryFirestore(
      service: context.read<ClinicFirestoreService>(),
      auth: context.read<AuthRepository>(),
      connectivity: context.read<ConnectivityService>(),
    ),
  ),
  Provider<LocationRepository>(
    create: (context) => LocationRepository(
      service: context.read<LocationService>(),
      prefs: context.read<LocalPrefsService>(),
    ),
  ),
  Provider<DeviceRepository>(
    create: (context) => DeviceRepositoryFirestore(
      service: context.read<DeviceFirestoreService>(),
      info: context.read<DeviceInfoService>(),
      prefs: context.read<LocalPrefsService>(),
    ),
  ),
  // M10: one-time account messages (Welcome back, signed out on a 4th
  // device, deletion scheduled…).
  ChangeNotifierProvider<AccountNotices>(create: (_) => AccountNotices()),
  Provider<AccountRepository>(
    create: (context) => AccountRepositoryImpl(
      auth: context.read<AuthRepository>(),
      users: context.read<UserRepository>(),
      devices: context.read<DeviceRepository>(),
      pets: context.read<PetRepository>(),
      petPhotos: context.read<PetPhotoService>(),
      recordPhotos: context.read<RecordPhotoService>(),
      profilePhotos: context.read<ProfilePhotoService>(),
      share: context.read<FileShareService>(),
      prefs: context.read<LocalPrefsService>(),
    ),
  ),
  // M10: device limit, grace-period cancel and email copy for the signed-in
  // user, for the whole app run (not lazy).
  Provider<AccountWatcher>(
    lazy: false,
    create: (context) => AccountWatcher(
      auth: context.read<AuthRepository>(),
      users: context.read<UserRepository>(),
      devices: context.read<DeviceRepository>(),
      account: context.read<AccountRepository>(),
      notices: context.read<AccountNotices>(),
    ),
    dispose: (_, AccountWatcher w) => w.dispose(),
  ),
  Provider<DataExportRepository>(
    create: (context) => DataExportRepositoryFirestore(
      auth: context.read<AuthRepository>(),
      service: context.read<ExportFirestoreService>(),
      petPhotos: context.read<PetPhotoService>(),
      recordPhotos: context.read<RecordPhotoService>(),
      share: context.read<FileShareService>(),
    ),
  ),
  Provider<ReportRepository>(
    create: (context) => ReportRepositoryFirestore(
      service: context.read<ReportFirestoreService>(),
      device: context.read<DeviceInfoService>(),
      auth: context.read<AuthRepository>(),
      pending: context.read<PendingWrites>(),
      wake: context.read<ConnectionStatus>().backOnline,
    ),
  ),
  Provider<FeedbackRepository>(
    create: (context) => FeedbackRepositoryFirestore(
      service: context.read<ReportFirestoreService>(),
      auth: context.read<AuthRepository>(),
      pending: context.read<PendingWrites>(),
    ),
  ),
  Provider<NotificationRepository>(
    create: (context) => NotificationRepositoryFirestore(
      service: context.read<NotificationFirestoreService>(),
      auth: context.read<AuthRepository>(),
      prefs: context.read<LocalPrefsService>(),
    ),
  ),
  // F2: crash reports only while the signed-in user's settings.crash is on.
  Provider<CrashReportingRepository>(
    lazy: false,
    create: (context) => CrashReportingRepository(
      auth: context.read<AuthRepository>(),
      users: context.read<UserRepository>(),
      service: context.read<CrashReportingService>(),
    )..start(),
    dispose: (_, repository) => repository.dispose(),
  ),
  // BR-17–20: keeps the phone's reminders equal to the records, from app
  // start to sign-out.
  Provider<ReminderRepository>(
    lazy: false,
    create: (context) => ReminderRepositoryLocal(
      auth: context.read<AuthRepository>(),
      pets: context.read<PetRepository>(),
      records: context.read<RecordRepository>(),
      users: context.read<UserRepository>(),
      notifications: context.read<LocalNotificationService>(),
      prefs: context.read<LocalPrefsService>(),
      // Caught background errors go to Crashlytics as non-fatal (only while
      // the user's crash consent is on; PII-free).
      reportError: context.read<CrashReportingRepository>().recordNonFatal,
    )..start(),
    dispose: (_, repository) => repository.dispose(),
  ),

  // App-wide state.
  // BR-09: the 10 s undo must outlive the page that started a delete.
  ChangeNotifierProvider<PetDeleteQueue>(
    create: (context) => PetDeleteQueue(
      repository: context.read<PetRepository>(),
      auth: context.read<AuthRepository>(),
    ),
  ),
  // M8: Buddy tips on this phone (BR-28).
  Provider<BuddyTipsRepository>(
    create: (context) =>
        BuddyTipsRepository(prefs: context.read<LocalPrefsService>()),
  ),
  // P1d: "Buddy speaks my reminders" (this phone; offline voice only).
  Provider<BuddyVoiceRepository>(
    create: (context) => BuddyVoiceRepository(
      prefs: context.read<LocalPrefsService>(),
      tts: FlutterTtsService(),
      sound: PlatformSoundModeService(),
    ),
  ),
  ChangeNotifierProvider<SessionViewModel>(
    lazy: false,
    create: (context) => SessionViewModel(
      authRepository: context.read<AuthRepository>(),
      userRepository: context.read<UserRepository>(),
      onboardingRepository: context.read<OnboardingRepository>(),
      logTransitions: kDebugMode,
    ),
  ),
  ChangeNotifierProvider<SignUpDraft>(create: (_) => SignUpDraft()),
];
