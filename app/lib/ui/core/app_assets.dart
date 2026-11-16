/// Paths of the image assets. Sources live in design/.
abstract final class AppAssets {
  static const String logo = 'assets/brand/furkeeper_logo.svg';

  /// Mochi waving hello, happy face. Still image; animation comes in M8.
  static const String mochiHello = 'assets/buddy/mochi_hello.svg';

  static const List<String> all = [logo, mochiHello];

  /// Google's official Light "G" tile, 40×40 dp, unmodified (PNG, with
  /// 2.0x-4.0x variants). Only its centre 20×20 dp is shown.
  static const String googleG = 'assets/brand/google/g_light.png';

  static const String legalTerms = 'assets/legal/terms.md';
  static const String legalPrivacy = 'assets/legal/privacy_policy.md';
}
