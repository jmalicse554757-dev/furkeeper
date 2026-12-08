import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/ui/buddy/buddy_help_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/utils/buddy_help.dart';

/// D6: opens the Buddy help sheet for [screen] (the Buddy on Home, or the
/// help button in a main tab's top bar).
Future<void> showBuddyHelp(BuildContext context, HelpScreen screen) {
  final GoRouter router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    builder: (sheetContext) => ChangeNotifierProvider(
      create: (_) => BuddyHelpViewModel(
        screen: screen,
        voice: context.read<BuddyVoiceRepository>(),
        device: context.read<DeviceInfoService>(),
      ),
      child: BuddyHelpSheet(
        onEmergency: () {
          Navigator.of(sheetContext).pop();
          router.goNamed(AppRouteNames.vets, queryParameters: {'sos': '1'});
        },
      ),
    ),
  );
}

/// The sheet: 3–5 Q&As, Read aloud, Contact us, and the emergency line.
class BuddyHelpSheet extends StatefulWidget {
  const BuddyHelpSheet({super.key, required this.onEmergency});

  /// Closes the sheet and opens Vets with SOS on.
  final VoidCallback onEmergency;

  @override
  State<BuddyHelpSheet> createState() => _BuddyHelpSheetState();
}

class _BuddyHelpSheetState extends State<BuddyHelpSheet>
    with WidgetsBindingObserver {
  late final BuddyHelpViewModel _vm = context.read<BuddyHelpViewModel>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm.addListener(_showMessage);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Foreground only: leaving the app stops reading.
    if (state != AppLifecycleState.resumed) _vm.stop();
  }

  void _showMessage() {
    final String? message = _vm.takeMessage();
    if (message == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_showMessage);
    super.dispose();
  }

  static bool _inFront() {
    final AppLifecycleState? s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  @override
  Widget build(BuildContext context) {
    final BuddyHelpViewModel vm = context.watch<BuddyHelpViewModel>();
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          AppSpacing.s24,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const BuddyImage(height: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        BuddyHelp.title,
                        style: AppTextStyles.headline,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),
              for (final HelpQa qa in vm.items) _Qa(qa: qa),
              const SizedBox(height: AppSpacing.s8),
              SecondaryButton(
                label: vm.speaking
                    ? BuddyHelp.stopLabel
                    : BuddyHelp.readAloudLabel,
                icon: vm.speaking
                    ? Icons.stop_rounded
                    : Icons.volume_up_outlined,
                onPressed: () => vm.toggleRead(inFront: _inFront),
              ),
              const SizedBox(height: AppSpacing.s8),
              SecondaryButton(
                label: BuddyHelp.contactLabel,
                icon: Icons.mail_outline_rounded,
                onPressed: vm.contact,
              ),
              const SizedBox(height: AppSpacing.s16),
              _EmergencyLink(onTap: widget.onEmergency),
            ],
          ),
        ),
      ),
    );
  }
}

class _Qa extends StatelessWidget {
  const _Qa({required this.qa});

  final HelpQa qa;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s16),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(qa.question, style: AppTextStyles.title),
            const SizedBox(height: 4),
            Text(
              qa.answer,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}

/// "For emergencies, call a vet now" → Vets with SOS on (BR-22).
class _EmergencyLink extends StatelessWidget {
  const _EmergencyLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      label: BuddyHelp.emergency,
      hint: 'Opens Vets, open 24/7 first',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.lightCoral,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: 12,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_hospital_outlined,
                    color: AppColors.red,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      BuddyHelp.emergency,
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.red,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.red),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
