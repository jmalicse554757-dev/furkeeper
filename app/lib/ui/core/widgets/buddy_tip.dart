import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// The tips of Phase 1 (one per screen, BR-28).
abstract final class BuddyTips {
  static const String home = 'home';
  static const String vetMap = 'vetMap';
  static const String addRecord = 'addRecord';

  /// Every Phase 1 tip screen.
  static const List<String> screens = [home, vetMap, addRecord];

  /// Raw words with a `{buddy}` slot: private so nothing can show the slot
  /// itself; read them only through [textFor].
  static const Map<String, String> _text = {
    home:
        "Hi! I'm {buddy}. Tap a pet to see its records. I'll remind you before "
        'anything is due.',
    vetMap: 'In an emergency, tap the red SOS button: 24/7 vets show first.',
    addRecord:
        "Not sure of the next date? I suggest one, but your vet's date always "
        'wins.',
  };

  /// The tip for [screen] with the user's Buddy's name (P1). Tips never
  /// show with "None" (BR-27), so a name is always there.
  static String? textFor(String screen, String? buddy) =>
      _text[screen]?.replaceAll('{buddy}', BuddyChoice.nameOf(buddy));
}

/// Mochi's tip card: at most once per screen, only with tips on and a
/// Buddy chosen; never blocks the screen and closes with ✕ (BR-28).
class BuddyTip extends StatefulWidget {
  const BuddyTip({
    super.key,
    required this.screen,
    this.padding = EdgeInsets.zero,
  });

  /// One of [BuddyTips].
  final String screen;

  /// Space around the card, only while it shows (no gap when hidden).
  final EdgeInsets padding;

  static const String closeLabel = 'Close tip';

  @override
  State<BuddyTip> createState() => _BuddyTipState();
}

class _BuddyTipState extends State<BuddyTip> {
  bool _show = false;
  BuddyTipsRepository? _repo;

  @override
  void initState() {
    super.initState();
    try {
      _repo = context.read<BuddyTipsRepository>();
    } on ProviderNotFoundException {
      _repo = null; // screen tests without tips
    }
    unawaited(_check());
  }

  Future<void> _check() async {
    final BuddyTipsRepository? repo = _repo;
    if (repo == null || !await repo.shouldShow(widget.screen)) return;
    if (!mounted) return;
    setState(() => _show = true);
    // Shown once: seen as soon as it appears.
    await repo.markSeen(widget.screen);
  }

  @override
  Widget build(BuildContext context) {
    final String? text = BuddyTips.textFor(
      widget.screen,
      BuddyScope.of(context),
    );
    if (!_show || text == null || BuddyScope.hidden(context)) {
      return const SizedBox.shrink();
    }
    return Padding(padding: widget.padding, child: _card(text));
  }

  Widget _card(String text) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.veryLightTeal,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BuddyImage(height: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.teal900,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: BuddyTip.closeLabel,
            onPressed: () => setState(() => _show = false),
            icon: const Icon(Icons.close_rounded, size: 20),
            color: AppColors.teal900,
          ),
        ],
      ),
    );
  }
}
