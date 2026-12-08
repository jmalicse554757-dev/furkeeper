import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/ui/profile/profile_screen.dart';

import '../../helpers/fake_profile_photo_service.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<GoRouter> _open(
  WidgetTester tester,
  FakeProfilePhotoService photos,
) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final UserRepositoryFake users = UserRepositoryFake(
    profiles: {
      'u1': const UserProfile(
        name: 'Joshua Malicse',
        email: 'joshua@example.com',
        policyVersion: '2026-11-12',
      ),
    },
  );
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: users,
    signedIn: const AppUser(
      uid: 'u1',
      email: 'joshua@example.com',
      emailVerified: true,
      providerIds: ['password'],
    ),
  );
  final GoRouter router = await pumpApp(
    tester,
    session: FakeSession(),
    userRepository: users,
    authRepository: auth,
    accountRepository: AccountRepositoryFake(auth),
    profilePhotoService: photos,
  );
  router.goNamed(AppRouteNames.profile);
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return router;
}

/// The Image.file widgets on Profile for [path].
Finder _imageOf(String path) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is FileImage &&
      (w.image as FileImage).file.path == path,
);

void main() {
  testWidgets('B5: no cover → the teal band; a cover → the photo', (
    tester,
  ) async {
    await _open(tester, FakeProfilePhotoService());
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(_imageOf('cover.jpg'), findsNothing);
  });

  testWidgets('B5: the saved cover photo shows on Profile', (tester) async {
    await _open(tester, FakeProfilePhotoService({'u1/cover': 'cover.jpg'}));
    expect(_imageOf('cover.jpg'), findsOneWidget);
  });

  testWidgets('B7: back from Edit profile, the photo is read again '
      '(old image dropped from the cache, new image key)', (tester) async {
    final FakeProfilePhotoService photos = FakeProfilePhotoService({
      'u1/profile': 'me.jpg',
      'u1/cover': 'cover.jpg',
    });
    final GoRouter router = await _open(tester, photos);
    expect(_imageOf('me.jpg'), findsOneWidget);
    final Key? before = tester.widget<Image>(_imageOf('me.jpg')).key;
    final Key? coverBefore = tester.widget<Image>(_imageOf('cover.jpg')).key;

    // The old decoded photos are in the cache under the same paths.
    final Map<String, ImageStreamCompleter> old = {};
    await tester.runAsync(() async {
      for (final String p in ['me.jpg', 'cover.jpg']) {
        final ImageInfo info = ImageInfo(image: await createTestImage());
        imageCache.evict(FileImage(File(p)));
        old[p] = imageCache.putIfAbsent(
          FileImage(File(p)),
          () => OneFrameImageStreamCompleter(Future.value(info)),
        )!;
      }
    });

    await tester.tap(find.text(ProfileScreen.editLabel));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileScreen), findsOneWidget);
    // Edit profile saves over the same files, then goes back.
    router.pop();
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(ProfileScreen), findsOneWidget);
    // The old entries are gone (the screen may already be reading the
    // file again under the same path, as a new entry).
    for (final String p in ['me.jpg', 'cover.jpg']) {
      final ImageStreamCompleter? now = imageCache.putIfAbsent(
        FileImage(File(p)),
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      expect(identical(now, old[p]), isFalse, reason: p);
    }
    expect(tester.widget<Image>(_imageOf('me.jpg')).key, isNot(before));
    expect(tester.widget<Image>(_imageOf('cover.jpg')).key, isNot(coverBefore));
    imageCache.clear();
  });
}
