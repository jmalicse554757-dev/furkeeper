import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/records/widgets/record_visuals.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/ui/reminders/notifications_viewmodel.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Notifications (screen 22, prototype v2 page 24).
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static const String markAllLabel = 'Mark all read';
  static const String offTitle = 'Reminders are off';

  /// P1: names the user's Buddy; "None" → neutral words.
  static String offBody(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => "Turn them on so $n can remind you of your pets' due dates.",
    none: "Turn them on to get reminders of your pets' due dates.",
  );

  /// The list card title (P1).
  static String checkedTitle(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => '$n checked your list',
    none: 'We checked your list',
  );
  static const String emptyTitle = "You're all caught up";
  static const String emptyBody =
      'New reminders and updates will show up here — 3 days before, 1 day '
      'before and on the day.';

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.home);
    }
  }

  Future<void> _open(
    BuildContext context,
    NotificationsViewModel vm,
    FeedEntry entry,
  ) async {
    await vm.open(entry);
    if (!context.mounted) return;
    final String? petId = entry.petId;
    final String? recordId = entry.recordId;
    final String? link = entry.link;
    if (petId != null && recordId != null) {
      context.pushNamed(
        AppRouteNames.recordDetails,
        pathParameters: {
          AppRouteParams.petId: petId,
          AppRouteParams.recordId: recordId,
        },
      );
    } else if (link != null) {
      context.push(link);
    }
  }

  @override
  Widget build(BuildContext context) {
    final NotificationsViewModel vm = context.read<NotificationsViewModel>();
    return Scaffold(
      body: AppBackground(
        icons: false,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([vm, vm.markAllRead, vm.turnOn]),
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s24,
                AppSpacing.gutter,
                AppSpacing.s32,
              ),
              children: [
                _Header(
                  onBack: () => _back(context),
                  action: vm.hasUnread
                      ? TextLink(
                          label: markAllLabel,
                          onPressed: vm.markAllRead.running
                              ? null
                              : () => vm.markAllRead.execute(),
                        )
                      : null,
                ),
                const SizedBox(height: AppSpacing.s24),
                // B8: the caught-up empty state carries its own Buddy, so the
                // status card would just repeat it.
                if (!vm.loading && !vm.isEmpty)
                  _MochiCard(line: vm.mochiLine, urgent: vm.needYouCount > 0),
                if (vm.remindersAllowed == false) ...[
                  const SizedBox(height: AppSpacing.s16),
                  _OffCard(
                    busy: vm.turnOn.running,
                    onTurnOn: () => vm.turnOn.execute(),
                  ),
                ],
                const SizedBox(height: AppSpacing.s24),
                _Filters(selected: vm.filter, onSelected: vm.setFilter),
                const SizedBox(height: AppSpacing.s16),
                if (vm.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpacing.s32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (vm.isEmpty)
                  const _Empty()
                else ...[
                  if (vm.today.isNotEmpty) ...[
                    const _Section('Today'),
                    for (final FeedEntry e in vm.today)
                      _Row(
                        entry: e,
                        now: vm.feed.now,
                        onTap: () => _open(context, vm, e),
                      ),
                  ],
                  if (vm.earlier.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.s16),
                    const _Section('Earlier'),
                    for (final FeedEntry e in vm.earlier)
                      _Row(
                        entry: e,
                        now: vm.feed.now,
                        onTap: () => _open(context, vm, e),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Back button + "Notifications" + optional action. The one-word title scales
/// down instead of breaking a letter per line; when the font is large the
/// action stacks under the title instead of overlapping it.
class _Header extends StatelessWidget {
  const _Header({required this.onBack, this.action});

  final VoidCallback onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final Widget title = Expanded(
      child: Semantics(
        header: true,
        child: FittedTitle(
          'Notifications',
          style: AppTextStyles.display.copyWith(fontSize: 28),
        ),
      ),
    );
    final Widget back = RoundBackButton(onPressed: onBack);
    const SizedBox gap = SizedBox(width: AppSpacing.s16);
    final Widget? act = action;
    if (act == null) return Row(children: [back, gap, title]);
    if (scale > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [back, gap, title]),
          Align(alignment: Alignment.centerRight, child: act),
        ],
      );
    }
    return Row(children: [back, gap, title, act]);
  }
}

class _MochiCard extends StatelessWidget {
  const _MochiCard({required this.line, required this.urgent});

  final String line;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            const BuddyImage(height: 72),
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    NotificationsScreen.checkedTitle(BuddyScope.of(context)),
                    style: AppTextStyles.title.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: AppTextStyles.body.copyWith(
                      color: urgent ? const Color(0xFFC2410C) : AppColors.gray,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OffCard extends StatelessWidget {
  const _OffCard({required this.busy, required this.onTurnOn});

  final bool busy;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.cardGray,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.notifications_off_outlined,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    NotificationsScreen.offTitle,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    NotificationsScreen.offBody(BuddyScope.of(context)),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.gray,
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextLink(label: 'Turn on', onPressed: busy ? null : onTurnOn),
        ],
      ),
    );
  }
}

/// All / Reminders / Updates: selected = ink pill, white text.
class _Filters extends StatelessWidget {
  const _Filters({required this.selected, required this.onSelected});

  final FeedFilter selected;
  final ValueChanged<FeedFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.s8,
      children: [
        for (final FeedFilter f in FeedFilter.values)
          Semantics(
            button: true,
            selected: f == selected,
            inMutuallyExclusiveGroup: true,
            label: f.label,
            onTap: () => onSelected(f),
            excludeSemantics: true,
            child: Material(
              color: f == selected ? AppColors.ink : AppColors.buttonGray,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onSelected(f),
                child: Container(
                  height: AppSpacing.minTouchTarget,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  child: Text(
                    f.label,
                    style: AppTextStyles.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: f == selected
                          ? AppColors.white
                          : AppColors.fieldLabel,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.gray,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.now, required this.onTap});

  final FeedEntry entry;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool update = entry.kind == FeedKind.update;
    final bool done = entry.key.startsWith('done|');
    final Color tint = update
        ? const Color(0xFFEFF6FF)
        : entry.overdue
        ? AppColors.lightCoral
        : done
        ? AppColors.veryLightTeal
        : const Color(0xFFFFF7ED);
    final IconData icon = update
        ? Icons.build_outlined
        : done
        ? Icons.check_rounded
        : recordTypeIcon(entry.recordType ?? RecordType.vaccine);
    final String time = feedTime(entry.at, now);
    return Semantics(
      button: true,
      label: [
        if (!entry.read) 'Unread',
        entry.title,
        entry.body,
        time,
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  color: entry.overdue ? AppColors.red : AppColors.teal700,
                ),
              ),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: AppTextStyles.title.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.body,
                      style: AppTextStyles.body.copyWith(
                        fontSize: 15,
                        color: AppColors.gray,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      time,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
              if (!entry.read)
                Container(
                  margin: const EdgeInsets.only(left: 8, top: 6),
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: AppColors.coral,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    // At big text, trim the Buddy and top space so the "caught up" title stays
    // in view instead of being pushed below the fold (fix/small-screen-text).
    final bool big = scale > 1.3;
    return Padding(
      padding: EdgeInsets.only(top: big ? AppSpacing.s16 : AppSpacing.s32),
      child: Column(
        children: [
          ExcludeSemantics(child: BuddyImage(height: big ? 64 : 96)),
          const SizedBox(height: AppSpacing.s16),
          Text(
            NotificationsScreen.emptyTitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            NotificationsScreen.emptyBody,
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: AppColors.gray),
          ),
        ],
      ),
    );
  }
}
