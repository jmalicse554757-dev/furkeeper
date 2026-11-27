import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// The user's Buddy choice for the screens below (BR-27). Missing (tests,
/// screens before sign-in) = Mochi.
class BuddyScope extends InheritedWidget {
  const BuddyScope({super.key, required this.buddy, required super.child});

  /// `settings.buddy`: "mochi", "none", … (null = Mochi).
  final String? buddy;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BuddyScope>()?.buddy;

  /// True when the user chose "None": no Buddy on the app's screens.
  static bool hidden(BuildContext context) => BuddyChoice.isHidden(of(context));

  @override
  bool updateShouldNotify(BuddyScope old) => old.buddy != buddy;
}

/// [BuddyScope] that follows [session] (rebuilds when settings change).
Widget buddyScopeFor(SessionState session, Widget child) => ListenableBuilder(
  listenable: session,
  builder: (context, _) =>
      BuddyScope(buddy: session.settings?.buddy, child: child),
);

/// Mochi in one of its states. Phase 1 has Mochi only (BR-27).
///
/// [animated]: a small code-driven loop per state (idle breathes, remind
/// wiggles, party bounces, sleep sways). Still when the phone's "reduce
/// motion" is on (BR-30). Decoration only: screen readers skip it.
///
/// Hidden when the user chose "None", unless [brand] (Splash, Welcome, Log
/// in: before sign-in Mochi is part of the brand).
class BuddyImage extends StatelessWidget {
  const BuddyImage({
    super.key,
    this.height = 140,
    this.state = BuddyState.idle,
    this.worried = false,
    this.animated = false,
    this.brand = false,
  });

  /// Widget tests turn motion off (a looping animation never settles).
  static bool motion = true;

  final double height;
  final BuddyState state;

  /// The worried face (offline / error, screen 29); overrides [state].
  final bool worried;
  final bool animated;
  final bool brand;

  static String assetFor(BuddyState state, {bool worried = false}) {
    if (worried) return AppAssets.mochiWorried;
    return switch (state) {
      BuddyState.idle => AppAssets.mochiHello,
      BuddyState.remind => AppAssets.mochiRemind,
      BuddyState.party => AppAssets.mochiParty,
      BuddyState.sleep => AppAssets.mochiSleep,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!brand && BuddyScope.hidden(context)) return const SizedBox.shrink();
    final Widget image = SvgPicture.asset(
      assetFor(state, worried: worried),
      height: height,
      excludeFromSemantics: true,
    );
    final bool still =
        !motion ||
        !animated ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) return image;
    return _BuddyMotion(
      key: ValueKey<BuddyState>(state),
      state: worried ? BuddyState.remind : state,
      child: image,
    );
  }
}

/// One gentle loop per state; repaints only the image.
class _BuddyMotion extends StatefulWidget {
  const _BuddyMotion({super.key, required this.state, required this.child});

  final BuddyState state;
  final Widget child;

  @override
  State<_BuddyMotion> createState() => _BuddyMotionState();
}

class _BuddyMotionState extends State<_BuddyMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: switch (widget.state) {
      BuddyState.idle => const Duration(milliseconds: 2400),
      BuddyState.remind => const Duration(milliseconds: 900),
      BuddyState.party => const Duration(milliseconds: 700),
      BuddyState.sleep => const Duration(milliseconds: 3200),
    },
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        // Smooth ease in-out wave, 0 → 1 → 0.
        final double t = (1 - math.cos(_c.value * 2 * math.pi)) / 2;
        return switch (widget.state) {
          BuddyState.idle => Transform.scale(
            scale: 1 + 0.025 * t,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
          BuddyState.remind => Transform.rotate(
            angle: 0.06 * math.sin(_c.value * 2 * math.pi),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
          BuddyState.party => Transform.translate(
            offset: Offset(0, -8 * t),
            // Squash on landing, stretch in the air.
            child: Transform.scale(
              scaleX: 1 + 0.04 * (1 - t),
              scaleY: 1 - 0.04 * (1 - t),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
          BuddyState.sleep => Transform.rotate(
            angle: 0.03 * math.sin(_c.value * 2 * math.pi),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        };
      },
    );
  }
}
