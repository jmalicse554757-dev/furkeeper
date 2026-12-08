import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/profile_viewmodel.dart';

import '../../helpers/fake_profile_photo_service.dart';
import '../../helpers/fake_report_repositories.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late AccountRepositoryFake account;
  late AccountNotices notices;
  late FakeProfilePhotoService photos;
  late FakeReportRepository reports;

  const UserProfile profile = UserProfile(
    name: 'Ana Cruz',
    email: 'ana@example.com',
    policyVersion: 'v1',
    petCount: 2,
    city: 'Davao City',
    settings: UserSettings(remindAt: '07:30', buddy: 'none'),
  );

  Pet pet(String id) => Pet(id: id, name: id, species: Species.dog);

  final DateTime today = DateTime(2026, 11, 28);

  ProfileViewModel make({
    UserProfile p = profile,
    List<PetRecord> records = const [],
    bool verified = true,
  }) {
    users = UserRepositoryFake(profiles: {'u1': p});
    auth = AuthRepositoryFake(
      users: users,
      signedIn: AppUser(
        uid: 'u1',
        email: 'ana@example.com',
        emailVerified: verified,
      ),
    );
    account = AccountRepositoryFake(auth);
    notices = AccountNotices();
    photos = FakeProfilePhotoService({'u1/profile': 'p.jpg'});
    reports = FakeReportRepository();
    final ProfileViewModel vm = ProfileViewModel(
      auth: auth,
      users: users,
      pets: PetRepositoryFake(pets: [pet('p1'), pet('p2')]),
      records: RecordRepositoryFake(records: records),
      reports: reports,
      photos: photos,
      account: account,
      notices: notices,
      resendCooldown: const Duration(seconds: 2),
      now: () => today,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  PetRecord record(String id, {DateTime? nextDue, DateTime? doneAt}) =>
      PetRecord(
        id: id,
        petId: 'p1',
        type: RecordType.vaccine,
        title: 'Shot $id',
        dateGiven: DateTime(2026, 1, 1),
        nextDue: nextDue,
        doneAt: doneAt,
      );

  test('profile card: name, email, subtitle with city, photo', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    expect(vm.loading, isFalse);
    expect(vm.name, 'Ana Cruz');
    expect(vm.email, 'ana@example.com');
    expect(vm.subtitle, 'Fur parent of 2 · Davao City');
    expect(vm.photo!.path, 'p.jpg');
    expect(vm.cover, isNull);
  });

  test('subtitle: 1 pet, no city, 0 pets', () async {
    ProfileViewModel vm = make(p: profile.copyWith(petCount: 1, city: null));
    await pumpEventQueue();
    expect(vm.subtitle, 'Fur parent of 1');
    vm = make(p: profile.copyWith(petCount: 0));
    await pumpEventQueue();
    expect(vm.subtitle, 'Welcome to FurKeeper');
  });

  test('stats: up to date %, tasks done, pets', () async {
    final ProfileViewModel vm = make(
      records: [
        record('a', nextDue: DateTime(2026, 12, 20)), // upcoming
        record('b', nextDue: DateTime(2026, 11, 1)), // overdue
        record('c', doneAt: DateTime(2026, 10, 1)), // done
      ],
    );
    await pumpEventQueue();
    expect(vm.upToDateLabel, '50%');
    expect(vm.tasksDone, 1);
    expect(vm.petCount, 2);
  });

  test('stats with no records: "—" and 0', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    expect(vm.upToDateLabel, '—');
    expect(vm.tasksDone, 0);
  });

  test('settings rows: reminder time pill and Buddy', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    expect(vm.reminderTimeLabel, '7:30 AM');
    expect(vm.buddyLabel, 'None');
    expect(formatClockTime('22:05'), '10:05 PM');
    expect(formatClockTime('00:00'), '12:00 AM');
    expect(formatClockTime('12:00'), '12:00 PM');
  });

  test('setReminderTimes saves and the pill follows', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    await vm.setReminderTimes.execute((
      remindAt: '09:15',
      quietFrom: null,
      quietTo: null,
    ));
    await pumpEventQueue();
    expect(users.profileOf('u1')!.settings.remindAt, '09:15');
    expect(vm.reminderTimeLabel, '9:15 AM');
  });

  test('My reports pill counts reports in review', () async {
    final ProfileViewModel vm = make();
    const DeviceInfo device = DeviceInfo(
      appVersion: '1',
      androidVersion: '14',
      model: 'X',
    );
    reports.setReports(const [
      Report(
        id: 'a',
        category: ReportCategory.crash,
        text: 't',
        device: device,
      ),
      Report(
        id: 'b',
        category: ReportCategory.crash,
        text: 't',
        device: device,
        status: ReportStatus.inReview,
      ),
    ]);
    await pumpEventQueue();
    expect(vm.reportsInReview, 1);
  });

  test('not verified: resend works once, then the cooldown', () async {
    final ProfileViewModel vm = make(verified: false);
    await pumpEventQueue();
    expect(vm.emailVerified, isFalse);
    await vm.resendVerification.execute();
    expect(auth.calls['resendVerificationEmail'], 1);
    expect(vm.resendSecondsLeft, greaterThan(0));
    await vm.resendVerification.execute();
    expect(auth.calls['resendVerificationEmail'], 1, reason: 'cooldown');
  });

  test('Log out signs out through the account repository', () async {
    final ProfileViewModel vm = make();
    await vm.signOut.execute();
    expect(account.calls['signOut'], 1);
    expect(account.lastAllDevices, isFalse);
    expect(auth.currentUser, isNull);
  });

  test('Sign out of all devices: notice set; on failure withdrawn', () async {
    ProfileViewModel vm = make();
    await vm.signOutAllDevices.execute();
    expect(account.lastAllDevices, isTrue);
    expect(notices.pending, AccountNotice.signedOutEverywhere);

    vm = make();
    account.failNext = AuthError.needsOnline;
    await vm.signOutAllDevices.execute();
    expect(notices.pending, isNull);
    expect(vm.error, AuthError.needsOnline.message);
  });

  test('reloadPhotos picks up a new photo (back from Edit profile)', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    photos.saved['u1/cover'] = 'c.jpg';
    await vm.reloadPhotos();
    expect(vm.cover!.path, 'c.jpg');
    expect(ProfilePhotoKind.values, hasLength(2));
  });

  test('B7: every reloadPhotos bumps photosVersion (same file path)', () async {
    final ProfileViewModel vm = make();
    await pumpEventQueue();
    final int before = vm.photosVersion;
    await vm.reloadPhotos();
    expect(vm.photo!.path, 'p.jpg');
    expect(vm.photosVersion, before + 1);
    await vm.reloadPhotos();
    expect(vm.photosVersion, before + 2);
  });
}
