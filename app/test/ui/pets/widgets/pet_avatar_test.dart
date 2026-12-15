import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';

const Pet _dog = Pet(id: 'd1', name: 'Kaido', species: Species.dog);
const Pet _cat = Pet(id: 'c1', name: 'Muning', species: Species.cat);
const Pet _bird = Pet(id: 'b1', name: 'Tweety', species: Species.bird);

Future<void> _pump(WidgetTester tester, Widget child, {PetRepository? repo}) =>
    tester.pumpWidget(
      Provider<PetRepository>.value(
        value: repo ?? PetRepositoryFake(),
        child: MaterialApp(home: Center(child: child)),
      ),
    );

String _asset(WidgetTester tester) =>
    (tester.widget<SvgPicture>(find.byType(SvgPicture)).bytesLoader
            as SvgAssetLoader)
        .assetName;

BoxDecoration? _ring(WidgetTester tester) {
  final Finder rings = find.byWidgetPredicate(
    (w) => w is Container && w.decoration is BoxDecoration,
  );
  if (rings.evaluate().isEmpty) return null;
  return tester.widget<Container>(rings.first).decoration as BoxDecoration?;
}

void main() {
  test('faces: dog and cat drawings, a paw for the rest', () {
    expect(faceAsset(Species.dog), AppAssets.faceDog);
    expect(faceAsset(Species.cat), AppAssets.faceCat);
    for (final Species s in [
      Species.rabbit,
      Species.bird,
      Species.hamster,
      Species.reptile,
      Species.other,
    ]) {
      expect(faceAsset(s), AppAssets.facePaw);
    }
    expect(faceBackground(Species.dog), const Color(0xFFF0FDFA));
    expect(faceBackground(Species.cat), const Color(0xFFF5F6F7));
    expect(faceBackground(Species.bird), const Color(0xFFF0FDFA));
  });

  testWidgets('no photo: the face at 75 % (72 in 96, 42 in 56)', (
    tester,
  ) async {
    await _pump(tester, const PetAvatar(pet: _dog, size: 96));
    await tester.pump();
    expect(_asset(tester), AppAssets.faceDog);
    expect(tester.getSize(find.byType(SvgPicture)), const Size(72, 72));

    await _pump(tester, const PetAvatar(pet: _cat, size: 56));
    await tester.pump();
    expect(_asset(tester), AppAssets.faceCat);
    expect(tester.getSize(find.byType(SvgPicture)), const Size(42, 42));
  });

  testWidgets('ring only when asked: teal, grey once passed away', (
    tester,
  ) async {
    await _pump(tester, const PetAvatar(pet: _dog, size: 96));
    expect(_ring(tester), isNull);

    await _pump(tester, const PetAvatar(pet: _dog, size: 96, ring: true));
    expect((_ring(tester)!.border! as Border).top.color, AppColors.teal);
    expect((_ring(tester)!.border! as Border).top.width, 3);
    expect(tester.getSize(find.byType(PetAvatar)), const Size(108, 108));

    await _pump(
      tester,
      PetAvatar(pet: _dog.copyWith(passedAway: true), size: 96, ring: true),
    );
    expect((_ring(tester)!.border! as Border).top.color, passedAwayRing);
  });

  testWidgets('a photo on the phone is shown as a file image', (tester) async {
    final PetRepositoryFake repo = PetRepositoryFake()..withPhoto.add('d1');
    await _pump(tester, const PetAvatar(pet: _dog, size: 96), repo: repo);
    await tester.pump();

    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
    expect(image.fit, BoxFit.cover);
    expect(image.errorBuilder, isNotNull); // a broken file shows the face
  });

  testWidgets('after Edit pet (new updatedAt) the photo is read again', (
    tester,
  ) async {
    final PetRepositoryFake repo = PetRepositoryFake()..withPhoto.add('d1');
    final Pet before = _dog.copyWith(updatedAt: DateTime(2026, 12, 8, 9));
    await _pump(tester, PetAvatar(pet: before, size: 96), repo: repo);
    await tester.pump();
    final Key? first = tester.widget<Image>(find.byType(Image)).key;
    final State firstState = tester.state(find.byType(Image));

    // A rebuild with the same pet keeps the picture (no flicker).
    await _pump(tester, PetAvatar(pet: before, size: 96), repo: repo);
    await tester.pump();
    expect(tester.widget<Image>(find.byType(Image)).key, first);
    expect(identical(tester.state(find.byType(Image)), firstState), isTrue);

    // Saved over the same file: same path, but a new Image reads it again.
    final Pet after = before.copyWith(updatedAt: DateTime(2026, 12, 8, 10));
    await _pump(tester, PetAvatar(pet: after, size: 96), repo: repo);
    await tester.pump();
    final Image image = tester.widget<Image>(find.byType(Image));
    expect((image.image as FileImage).file.path, 'pets/d1.jpg');
    expect(image.key, isNot(first));
    expect(identical(tester.state(find.byType(Image)), firstState), isFalse);
  });

  testWidgets('My pets tile: 118×132; memorial = greyscale, full opacity', (
    tester,
  ) async {
    await _pump(tester, const PetTile(pet: _bird));
    await tester.pump();
    expect(tester.getSize(find.byType(PetTile)), const Size(118, 132));
    expect(_asset(tester), AppAssets.facePaw);
    expect(find.byType(Opacity), findsNothing);

    await _pump(tester, PetTile(pet: _bird.copyWith(passedAway: true)));
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
  });

  // Dec 15 demo bug: the My pets card showed the face even with a photo.
  testWidgets('My pets tile shows the saved photo; the face is the fallback', (
    tester,
  ) async {
    final PetRepositoryFake repo = PetRepositoryFake()..withPhoto.add('d1');
    await _pump(tester, const PetTile(pet: _dog), repo: repo);
    await tester.pump();

    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
    expect((image.image as FileImage).file.path, 'pets/d1.jpg');
    expect(image.fit, BoxFit.cover);
    expect(image.errorBuilder, isNotNull); // a broken file shows the face
    expect(find.byType(SvgPicture), findsNothing);

    // A pet with no photo on this phone: the species face instead.
    await _pump(tester, const PetTile(pet: _cat));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(_asset(tester), AppAssets.faceCat);
  });

  testWidgets('Home avatar row shows the saved photo too', (tester) async {
    final PetRepositoryFake repo = PetRepositoryFake()..withPhoto.add('d1');
    await _pump(tester, const PetAvatar(pet: _dog, size: 56), repo: repo);
    await tester.pump();
    expect(
      (tester.widget<Image>(find.byType(Image)).image as FileImage).file.path,
      'pets/d1.jpg',
    );
  });

  testWidgets('avatars are decorative (not read by TalkBack)', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester, const PetAvatar(pet: _dog, size: 96, ring: true));
    expect(find.semantics.byPredicate((n) => n.label.isNotEmpty), findsNothing);
    semantics.dispose();
  });
}
