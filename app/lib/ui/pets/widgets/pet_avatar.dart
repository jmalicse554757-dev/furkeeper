import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';

// A pet's picture: its photo on this phone, or the prototype face. All of
// these are decorative (the name is always shown as text next to them).

/// The face drawing for [species]: dog, cat, or a paw for the others.
String faceAsset(Species species) => switch (species) {
  Species.dog => AppAssets.faceDog,
  Species.cat => AppAssets.faceCat,
  _ => AppAssets.facePaw,
};

/// The color behind a face: very light teal, light gray for cats.
Color faceBackground(Species species) =>
    species == Species.cat ? AppColors.cardGray : AppColors.veryLightTeal;

/// Grey ring of a passed-away pet (BR-10).
const Color passedAwayRing = Color(0xFF9CA3AF);

/// Turns colors to gray (passed-away pets in lists).
const ColorFilter greyscale = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// The prototype face for a pet without a photo.
class PetFace extends StatelessWidget {
  const PetFace({super.key, required this.species, required this.size});

  final Species species;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    faceAsset(species),
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

/// The pet's photo filling the box, or the face (75 % of the box) on its
/// background. Loads the file once per pet id and update time.
class PetPicture extends StatefulWidget {
  const PetPicture({super.key, required this.pet, required this.faceSize});

  final Pet pet;
  final double faceSize;

  @override
  State<PetPicture> createState() => _PetPictureState();
}

class _PetPictureState extends State<PetPicture> {
  late Future<File?> _photo = _load();

  /// Counts loads. Edit pet saves over the same file (and drops it from the
  /// image cache), but an Image keeps its decoded picture while its
  /// FileImage path is the same: a new key per load makes it read again.
  int _loads = 0;

  Future<File?> _load() {
    _loads++;
    return context.read<PetRepository>().photoFor(widget.pet.id);
  }

  @override
  void didUpdateWidget(PetPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pet.id != widget.pet.id ||
        oldWidget.pet.updatedAt != widget.pet.updatedAt) {
      _photo = _load();
    }
  }

  Widget get _face => ColoredBox(
    color: faceBackground(widget.pet.species),
    child: Center(
      child: PetFace(species: widget.pet.species, size: widget.faceSize),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _photo,
      builder: (context, snapshot) {
        final File? file = snapshot.data;
        if (file == null) return _face;
        return Image.file(
          file,
          key: ValueKey<int>(_loads),
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          // A missing or broken file falls back to the face.
          errorBuilder: (_, _, _) => _face,
        );
      },
    );
  }
}

/// A round avatar (Pet details 96, Home 56). [ring] adds the 3 px white +
/// 3 px teal ring of Pet details (grey once passed away).
class PetAvatar extends StatelessWidget {
  const PetAvatar({
    super.key,
    required this.pet,
    required this.size,
    this.ring = false,
  });

  final Pet pet;
  final double size;
  final bool ring;

  static const double ringWidth = 3;

  @override
  Widget build(BuildContext context) {
    final Widget circle = ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: PetPicture(pet: pet, faceSize: size * 0.75),
      ),
    );
    if (!ring) return ExcludeSemantics(child: circle);
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(ringWidth),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.white,
          border: Border.all(
            color: pet.passedAway ? passedAwayRing : AppColors.teal,
            width: ringWidth,
          ),
        ),
        child: circle,
      ),
    );
  }
}

/// The big rounded photo tile of a My pets card (prototype v2 page 7).
class PetTile extends StatelessWidget {
  const PetTile({super.key, required this.pet});

  final Pet pet;

  static const double width = 118;
  static const double height = 132;
  static const double radius = 18;

  @override
  Widget build(BuildContext context) {
    Widget tile = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: PetPicture(pet: pet, faceSize: 84),
      ),
    );
    // Memorial: greyscale only, full opacity.
    if (pet.passedAway) {
      tile = ColorFiltered(colorFilter: greyscale, child: tile);
    }
    return ExcludeSemantics(child: tile);
  }
}
