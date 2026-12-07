import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// The 4 bottom tabs around the Home, Pets, Vets and Profile screens.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _selectTab(int index) {
    // Tapping the current tab returns to that tab's first screen.
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: AppTabBar(
        currentIndex: navigationShell.currentIndex,
        onSelected: _selectTab,
      ),
    );
  }
}

/// One tab of [AppTabBar].
class AppTab {
  const AppTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The bottom tab bar (prototype v2, pages 6–8): outline icons with 11 px
/// labels under them; the active icon is Teal #0D9488 and its label Teal 700
/// #0F766E (4.5:1 on white, F27), the others secondary gray 600. White bar, 1 px #F3F4F6 top line, 78 px, no
/// Material indicator pill.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const List<AppTab> tabs = [
    AppTab('Home', Icons.home_outlined),
    AppTab('Pets', Icons.favorite_border_rounded),
    AppTab('Vets', Icons.location_on_outlined),
    AppTab('Profile', Icons.person_outline_rounded),
  ];

  /// The bar's height (more on phones with a tall gesture area).
  static const double height = 78;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: math.max(height, 62 + bottom),
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.buttonGray)),
      ),
      child: Row(
        children: [
          for (int i = 0; i < tabs.length; i++)
            Expanded(
              child: _TabItem(
                tab: tabs[i],
                active: i == currentIndex,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  final AppTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color iconColor = active ? AppColors.teal : AppColors.gray;
    // Teal 700 keeps the 11 px label at WCAG AA on white (F27).
    final Color labelColor = active ? AppColors.teal700 : AppColors.gray;
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      // excludeSemantics drops the InkResponse's action: give TalkBack one.
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(tab.icon, size: 26, color: iconColor),
            const SizedBox(height: 4),
            // One line even with very big text (AUDIT M3).
            Text(
              tab.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: 11,
                height: 1.2,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: labelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
