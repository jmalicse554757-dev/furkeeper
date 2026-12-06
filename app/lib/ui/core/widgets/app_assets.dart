import 'package:furkeeper/utils/buddy_mood.dart';

/// Paths of the image assets. Sources live in design/.
abstract final class AppAssets {
  static const String logo = 'assets/brand/furkeeper_logo.svg';

  /// Mochi's states (M8, BR-29). Hello = idle. Made from the same body in
  /// design/buddy/; motion is code-driven (BuddyImage).
  static const String mochiHello = 'assets/buddy/mochi_hello.svg';
  static const String mochiRemind = 'assets/buddy/mochi_remind.svg';
  static const String mochiParty = 'assets/buddy/mochi_party.svg';
  static const String mochiSleep = 'assets/buddy/mochi_sleep.svg';

  /// Offline / error face (screen 29, M11).
  static const String mochiWorried = 'assets/buddy/mochi_worried.svg';

  static const List<String> mochi = [
    mochiHello,
    mochiRemind,
    mochiParty,
    mochiSleep,
    mochiWorried,
  ];

  /// The other Buddies (P1a), cut from the prototype's front rigs
  /// (docs/handoff/buddy_art/BuddyStates.dc.html) with the same viewBox as
  /// Mochi: `<id>_<pose>.svg`.
  static const List<String> buddyPoses = [
    'hello',
    'remind',
    'party',
    'sleep',
    'worried',
  ];

  /// Splash parade walkers, side view (P1b, prototype Main.dc.html).
  static final List<String> walkers = [
    for (final String id in BuddyChoice.buddies) buddy(id, 'walk'),
  ];

  static String buddy(String id, String pose) => 'assets/buddy/${id}_$pose.svg';

  static final List<String> buddies = [
    for (final String id in BuddyChoice.buddies)
      if (id != BuddyChoice.mochi)
        for (final String pose in buddyPoses) buddy(id, pose),
  ];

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

  static final List<String> all = [
    logo,
    ...mochi,
    ...buddies,
    ...walkers,
    ...decor,
    ...faces,
  ];

  /// Google's official Light "G" tile, 40×40 dp, unmodified (PNG, with
  /// 2.0x-4.0x variants). Only its centre 20×20 dp is shown.
  static const String googleG = 'assets/brand/google/g_light.png';

  static const String legalTerms = 'assets/legal/terms.md';
  static const String legalPrivacy = 'assets/legal/privacy_policy.md';
}
