import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:furkeeper/ui/core/widgets/app_assets.dart';

/// The user's Buddy as a still image. Phase 1 has Mochi only (BR-27);
/// M8 adds the other Buddies, "None" and the states.
///
/// Decoration only, so screen readers skip it.
class BuddyImage extends StatelessWidget {
  const BuddyImage({super.key, this.height = 140});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      AppAssets.mochiHello,
      height: height,
      excludeFromSemantics: true,
    );
  }
}
