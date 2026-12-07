import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Which screen the skeleton stands in for.
enum SkeletonLayout { home, list, details }

/// Loading skeleton (screen 19, prototype v2 page 21): gray blocks in the
/// page's layout with a slow shimmer, and Mochi "fetching your pets'
/// records…" with paws lighting up in turn. No shimmer or paw steps with
/// reduce motion (BR-30). The blocks are decorative; TalkBack hears one
/// "Loading your pets".
class LoadingSkeletonView extends StatefulWidget {
  const LoadingSkeletonView({
    super.key,
    this.layout = SkeletonLayout.home,
    this.background = true,
  });

  final SkeletonLayout layout;

  /// True: its own app background (Home). False: transparent, on the
  /// page's own background (My pets, Pet details).
  final bool background;

  /// P1: names the user's Buddy; "None" → neutral words.
  static String message(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => "$n is fetching your pets' records…",
    none: "Getting your pets' records…",
  );
  static const String semanticsLabel = 'Loading your pets';

  /// The block color.
  static const Color block = Color(0xFFF1F2F4);

  @override
  State<LoadingSkeletonView> createState() => _LoadingSkeletonViewState();
}

class _LoadingSkeletonViewState extends State<LoadingSkeletonView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // BR-30: no movement with reduce motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  Widget _blocks() => switch (widget.layout) {
    SkeletonLayout.home => const _HomeBlocks(),
    SkeletonLayout.list => const _ListBlocks(),
    SkeletonLayout.details => const _DetailsBlocks(),
  };

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget blocks = _blocks();
    if (!reduceMotion) {
      blocks = AnimatedBuilder(
        animation: _shimmer,
        child: blocks,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final double x = -1.5 + 3 * _shimmer.value;
            return LinearGradient(
              begin: Alignment(x - 0.6, -0.2),
              end: Alignment(x + 0.6, 0.2),
              colors: const [
                Color(0x00FFFFFF),
                Color(0x99FFFFFF),
                Color(0x00FFFFFF),
              ],
            ).createShader(bounds);
          },
          child: child,
        ),
      );
    }

    final Widget content = Semantics(
      liveRegion: true,
      label: LoadingSkeletonView.semanticsLabel,
      child: ExcludeSemantics(
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s32,
                AppSpacing.gutter,
                AppSpacing.s24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight.isFinite
                      ? constraints.maxHeight - AppSpacing.s32 * 2
                      : 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    blocks,
                    const SizedBox(height: AppSpacing.s32),
                    _Fetching(reduceMotion: reduceMotion, time: _shimmer),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.background ? AppBackground(child: content) : content;
  }
}

/// A gray rounded block.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: LoadingSkeletonView.block,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Home (page 21): header, Next up card, 3 task rows, the pets row.
class _HomeBlocks extends StatelessWidget {
  const _HomeBlocks();

  @override
  Widget build(BuildContext context) {
    Widget row(double first, double second) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          const SkeletonBlock(height: 28, circle: true),
          const SizedBox(width: AppSpacing.s16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBlock(width: first, height: 12),
              const SizedBox(height: 8),
              SkeletonBlock(width: second, height: 10),
            ],
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 96, height: 12),
                SizedBox(height: 10),
                SkeletonBlock(width: 140, height: 22),
              ],
            ),
            Spacer(),
            SkeletonBlock(height: 44, circle: true),
          ],
        ),
        const SizedBox(height: AppSpacing.s24),
        const SkeletonBlock(width: double.infinity, height: 128, radius: 24),
        const SizedBox(height: AppSpacing.s24),
        const SkeletonBlock(width: 70, height: 14),
        const SizedBox(height: AppSpacing.s16),
        row(210, 135),
        row(180, 120),
        row(195, 105),
        const SizedBox(height: AppSpacing.s8),
        const SkeletonBlock(width: 80, height: 14),
        const SizedBox(height: AppSpacing.s16),
        const Row(
          children: [
            SkeletonBlock(height: 56, circle: true),
            SizedBox(width: AppSpacing.s16),
            SkeletonBlock(height: 56, circle: true),
          ],
        ),
      ],
    );
  }
}

/// My pets: header + 3 tile-and-card rows.
class _ListBlocks extends StatelessWidget {
  const _ListBlocks();

  @override
  Widget build(BuildContext context) {
    Widget card() => const Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.s16),
      child: Row(
        children: [
          SkeletonBlock(width: 118, height: 132, radius: 18),
          SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 110, height: 16),
                SizedBox(height: 10),
                SkeletonBlock(width: 90, height: 12),
                SizedBox(height: 8),
                SkeletonBlock(width: 120, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 130, height: 26),
                SizedBox(height: 8),
                SkeletonBlock(width: 60, height: 12),
              ],
            ),
            Spacer(),
            SkeletonBlock(width: 84, height: 40, radius: 20),
          ],
        ),
        const SizedBox(height: AppSpacing.s24),
        card(),
        card(),
        card(),
      ],
    );
  }
}

/// Pet details: top buttons, avatar, name, stats card, tabs.
class _DetailsBlocks extends StatelessWidget {
  const _DetailsBlocks();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Row(
          children: [
            SkeletonBlock(height: 44, circle: true),
            Spacer(),
            SkeletonBlock(height: 44, circle: true),
          ],
        ),
        SizedBox(height: AppSpacing.s8),
        SkeletonBlock(height: 108, circle: true),
        SizedBox(height: 14),
        SkeletonBlock(width: 140, height: 24),
        SizedBox(height: 10),
        SkeletonBlock(width: 190, height: 12),
        SizedBox(height: AppSpacing.s24),
        SkeletonBlock(width: double.infinity, height: 72, radius: 18),
        SizedBox(height: AppSpacing.s24),
        Row(
          children: [
            SkeletonBlock(width: 44, height: 14),
            SizedBox(width: AppSpacing.s24),
            SkeletonBlock(width: 44, height: 14),
            SizedBox(width: AppSpacing.s24),
            SkeletonBlock(width: 44, height: 14),
            SizedBox(width: AppSpacing.s24),
            SkeletonBlock(width: 44, height: 14),
          ],
        ),
      ],
    );
  }
}

/// Mochi, 4 paws lighting up in turn, and the message.
class _Fetching extends StatelessWidget {
  const _Fetching({required this.reduceMotion, required this.time});

  final bool reduceMotion;
  final Animation<double> time;

  static const int paws = 4;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const BuddyImage(height: 72),
        const SizedBox(height: AppSpacing.s8),
        AnimatedBuilder(
          animation: time,
          builder: (context, _) {
            // One lit paw at a time; all lit (static) with reduce motion.
            final int lit = (time.value * paws).floor() % paws;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < paws; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.pets,
                      key: ValueKey('skeletonPaw$i'),
                      size: 14,
                      color: AppColors.teal.withValues(
                        alpha: reduceMotion || i <= lit ? 0.7 : 0.18,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          LoadingSkeletonView.message(BuddyScope.of(context)),
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.gray,
          ),
        ),
      ],
    );
  }
}
