import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// The user's Buddy choice for the screens below (BR-27). Missing (tests,
/// screens before sign-in) = Mochi.
class BuddyScope extends InheritedWidget {
  const BuddyScope({
    super.key,
    required this.buddy,
    this.settings,
    required super.child,
  });

  /// `settings.buddy`: "mochi", "none", … (null = Mochi).
  final String? buddy;

  /// The user's settings (quiet hours for the Buddy's sleep words).
  final UserSettings? settings;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BuddyScope>()?.buddy;

  static UserSettings? settingsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BuddyScope>()?.settings;

  /// True when the user chose "None": no Buddy on the app's screens.
  static bool hidden(BuildContext context) => BuddyChoice.isHidden(of(context));

  @override
  bool updateShouldNotify(BuddyScope old) =>
      old.buddy != buddy || old.settings != settings;
}

/// [BuddyScope] that follows [session] (rebuilds when settings change).
Widget buddyScopeFor(SessionState session, Widget child) => ListenableBuilder(
  listenable: session,
  builder: (context, _) => BuddyScope(
    buddy: session.settings?.buddy,
    settings: session.settings,
    child: child,
  ),
);

/// The user's Buddy in one of its states (BR-27; P1a: all 5 Buddies).
///
/// [animated]: a small code-driven loop per state (idle breathes, remind
/// wiggles, party is each Buddy's own dance, sleep sways). Still when the
/// phone's "reduce motion" is on (BR-30). Decoration only unless
/// [announce]: then TalkBack reads "Name, your Buddy".
///
/// Hidden when the user chose "None", unless [brand] (Splash, Welcome, Log
/// in, the Choose your Buddy cards: then the Buddy is part of the brand,
/// and "None" shows Mochi).
class BuddyImage extends StatelessWidget {
  const BuddyImage({
    super.key,
    this.height = 140,
    this.state = BuddyState.idle,
    this.worried = false,
    this.animated = false,
    this.brand = false,
    this.buddy,
    this.announce = false,
  });

  /// Widget tests turn motion off (a looping animation never settles).
  static bool motion = true;

  final double height;
  final BuddyState state;

  /// The worried face (offline / error, screen 29); overrides [state].
  final bool worried;
  final bool animated;
  final bool brand;

  /// Which Buddy to draw; null = the user's choice ([BuddyScope]).
  final String? buddy;

  /// Give the image a screen reader label ("Kiki, your Buddy").
  final bool announce;

  /// TalkBack words for [buddy] (P1a).
  static String labelFor(String? buddy) =>
      '${BuddyChoice.nameOf(buddy)}, your Buddy';

  static String assetFor(
    BuddyState state, {
    bool worried = false,
    String? buddy,
  }) {
    final String id = BuddyChoice.artOf(buddy);
    final String pose = worried
        ? 'worried'
        : switch (state) {
            BuddyState.idle => 'hello',
            BuddyState.remind => 'remind',
            BuddyState.party => 'party',
            BuddyState.sleep => 'sleep',
          };
    return AppAssets.buddy(id, pose);
  }

  @override
  Widget build(BuildContext context) {
    final String? choice = buddy ?? BuddyScope.of(context);
    if (!brand && BuddyChoice.isHidden(choice)) return const SizedBox.shrink();
    final String id = BuddyChoice.artOf(choice);
    final Widget image = SvgPicture.asset(
      assetFor(state, worried: worried, buddy: id),
      height: height,
      excludeFromSemantics: true,
    );
    final bool still =
        !motion ||
        !animated ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final Widget drawn = still
        ? image
        : _BuddyMotion(
            key: ValueKey<(String, BuddyState)>((id, state)),
            buddy: id,
            state: worried ? BuddyState.remind : state,
            height: height,
            child: image,
          );
    if (!announce) return drawn;
    return Semantics(
      image: true,
      label: labelFor(id),
      excludeSemantics: true,
      child: drawn,
    );
  }
}

/// One gentle loop per state; repaints only the image.
class _BuddyMotion extends StatefulWidget {
  const _BuddyMotion({
    super.key,
    required this.buddy,
    required this.state,
    required this.height,
    required this.child,
  });

  final String buddy;
  final BuddyState state;
  final double height;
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
      BuddyState.party => _party(widget.buddy),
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
          BuddyState.party => _dance(widget.buddy, _c.value, child!),
          BuddyState.sleep => Transform.rotate(
            angle: 0.03 * math.sin(_c.value * 2 * math.pi),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        };
      },
    );
  }

  /// One party loop per Buddy (prototype screen 21 timings).
  static Duration _party(String buddy) => switch (buddy) {
    BuddyChoice.mochi => const Duration(milliseconds: 1600),
    BuddyChoice.kiki => const Duration(milliseconds: 1000),
    BuddyChoice.bun => const Duration(milliseconds: 1050),
    BuddyChoice.pip => const Duration(milliseconds: 2800),
    _ => const Duration(milliseconds: 3400),
  };

  /// Each Buddy's own dance (P1a, prototype): Mochi chases his tail, Kiki
  /// boxes, Bun does binky jumps, Pip flies loops, Shelly breakdances.
  /// Prototype px are for a 173 px tall Buddy, so they scale with [height].
  Widget _dance(String buddy, double v, Widget child) {
    final double k = widget.height / 173;
    final double wave = math.sin(v * 2 * math.pi);
    final double up = (1 - math.cos(v * 2 * math.pi)) / 2; // 0 → 1 → 0
    switch (buddy) {
      case BuddyChoice.mochi:
        // Spins round (a flip seen from the front) with a hop each half.
        return Transform.translate(
          offset: Offset(0, -10 * k * math.sin(v * 4 * math.pi).abs()),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(math.cos(v * 2 * math.pi), 1, 1),
            child: child,
          ),
        );
      case BuddyChoice.kiki:
        // Boxes left, then right.
        return Transform.translate(
          offset: Offset(-6 * k * wave, -6 * k * wave.abs()),
          child: Transform.rotate(
            angle: -0.105 * wave,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      case BuddyChoice.bun:
        // Binky: a high twisting jump.
        return Transform.translate(
          offset: Offset(0, -58 * k * up),
          child: Transform.rotate(
            angle: -0.38 * math.sin(v * 4 * math.pi) * up,
            child: child,
          ),
        );
      case BuddyChoice.pip:
        // A loop in the air.
        return Transform.translate(
          offset: Offset(24 * k * wave, -40 * k * up),
          child: Transform.rotate(angle: 0.17 * wave, child: child),
        );
      default:
        // Shelly: flips onto her shell, spins, lands.
        final double flip = v < 0.16
            ? v / 0.16 * math.pi
            : v < 0.62
            ? math.pi + (v - 0.16) / 0.46 * 6 * math.pi
            : v < 0.84
            ? math.pi * (1 - (v - 0.62) / 0.22)
            : 0;
        final double lift = v < 0.84
            ? math.sin(math.min(v / 0.16, 1) * math.pi / 2)
            : 0;
        return Transform.translate(
          offset: Offset(0, -8 * k * lift),
          child: Transform.rotate(
            angle: flip,
            alignment: const Alignment(0, 0.24),
            child: child,
          ),
        );
    }
  }
}
