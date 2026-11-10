import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';

/// App-wide repositories. ViewModels are created per screen, in the router.
List<SingleChildWidget> get appProviders => [
  Provider<PetRepository>(create: (_) => PetRepositoryFake()),
];
