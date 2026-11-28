import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';

/// A signed-in fake account with a profile, for screens that read the
/// current user (Profile, Edit profile, Privacy, Delete account…). Pass
/// both to pumpApp as authRepository / userRepository.
({AuthRepositoryFake auth, UserRepositoryFake users}) signedInAccount({
  String name = 'Ana Cruz',
  int petCount = 0,
  bool emailVerified = true,
}) {
  final UserRepositoryFake users = UserRepositoryFake(
    profiles: {
      'u1': UserProfile(
        name: name,
        email: 'ana@example.com',
        policyVersion: 'v1',
        petCount: petCount,
      ),
    },
  );
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: users,
    signedIn: AppUser(
      uid: 'u1',
      email: 'ana@example.com',
      emailVerified: emailVerified,
      providerIds: const ['password'],
    ),
  );
  return (auth: auth, users: users);
}
