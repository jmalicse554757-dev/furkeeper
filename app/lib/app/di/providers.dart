import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_local.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';

/// App-wide services and repositories. ViewModels are created per screen,
/// in the router.
List<SingleChildWidget> get appProviders => [
  Provider<LocalPrefsService>(create: (_) => LocalPrefsService()),
  Provider<OnboardingRepository>(
    create: (context) =>
        OnboardingRepositoryLocal(prefs: context.read<LocalPrefsService>()),
  ),
  Provider<PetRepository>(create: (_) => PetRepositoryFake()),
];
