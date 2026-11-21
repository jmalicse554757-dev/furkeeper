/// Paths of the image assets. Sources live in design/.
abstract final class AppAssets {
  static const String logo = 'assets/brand/furkeeper_logo.svg';

  /// Mochi waving hello, happy face. Still image; animation comes in M8.
  static const String mochiHello = 'assets/buddy/mochi_hello.svg';

  /// Faint line icons of AppBackground (24×24, Teal 700 stroke).
  static const String decorPaw = 'assets/decor/paw.svg';
  static const String decorHeart = 'assets/decor/heart.svg';
  static const String decorSyringe = 'assets/decor/syringe.svg';
  static const String decorBone = 'assets/decor/bone.svg';
  static const String decorStethoscope = 'assets/decor/stethoscope.svg';
  static const String decorBell = 'assets/decor/bell.svg';
  static const String decorPill = 'assets/decor/pill.svg';

  static const List<String> decor = [
    decorPaw,
    decorHeart,
    decorSyringe,
    decorBone,
    decorStethoscope,
    decorBell,
    decorPill,
  ];

  /// Pet faces for pets without a photo (prototype v2, 48×48).
  static const String faceDog = 'assets/pets/dog.svg';
  static const String faceCat = 'assets/pets/cat.svg';
  static const String facePaw = 'assets/pets/paw.svg';

  static const List<String> faces = [faceDog, faceCat, facePaw];

  static const List<String> all = [logo, mochiHello, ...decor, ...faces];

  /// Google's official Light "G" tile, 40×40 dp, unmodified (PNG, with
  /// 2.0x-4.0x variants). Only its centre 20×20 dp is shown.
  static const String googleG = 'assets/brand/google/g_light.png';

  static const String legalTerms = 'assets/legal/terms.md';
  static const String legalPrivacy = 'assets/legal/privacy_policy.md';
}
