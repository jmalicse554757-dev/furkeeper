import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/ui/clinics/clinic_details_viewmodel.dart';
import 'package:furkeeper/ui/clinics/vet_map_screen.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// Clinic details (screen 10, prototype v2 page 12): a small map, badges,
/// Directions · Call · Share, details. Missing fields are hidden (no
/// blanks, no "N/A"). Photos come later.
class ClinicDetailsScreen extends StatelessWidget {
  const ClinicDetailsScreen({super.key});

  static const String goneMessage = 'This clinic is no longer listed.';
  static const String reportLabel = 'Report wrong info';
  static const String hoursNotChecked = 'Hours not checked';
  static const String mayBeOutdated = 'May be outdated';
  static const String verifiedLabel = 'Verified by FurKeeper';
  static const String reportThanks = 'Thanks! We will check this clinic.';

  /// The one line an unverified clinic gets (M6; no extra pills or rows).
  static const String notCheckedLine =
      'Not checked by FurKeeper yet · call before you go';
  static const String osmCredit = '© ${MapTiles.credit}';

  /// The same words the reports screens use for a write waiting to sync.
  static const String savedOnPhone =
      'Saved on this phone. We’ll send it when you’re back online.';

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.vets);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ClinicDetailsViewModel vm = context.read<ClinicDetailsViewModel>();
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final Clinic? c = vm.clinic;
        if (c == null) {
          return AuthScaffold(
            onBack: () => _back(context),
            children: [
              if (vm.loading)
                const Center(child: CircularProgressIndicator())
              else ...[
                Text(
                  vm.error?.error.message ?? goneMessage,
                  style: AppTextStyles.body.copyWith(color: AppColors.gray),
                ),
                if (vm.error != null)
                  TextButton(
                    onPressed: vm.load,
                    child: const Text('Try again'),
                  ),
              ],
            ],
          );
        }
        return _Details(clinic: c, vm: vm, onBack: () => _back(context));
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({
    required this.clinic,
    required this.vm,
    required this.onBack,
  });

  final Clinic clinic;
  final ClinicDetailsViewModel vm;
  final VoidCallback onBack;

  Future<void> _launch(BuildContext context, Uri? url) async {
    if (url == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open that on this phone.")),
      );
    }
  }

  Future<void> _shareClinic(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!await vm.share()) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open sharing on this phone.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final double? km = vm.distanceKm;
    final String kindLine = [
      clinic.kind.label,
      if (km != null) '${distanceText(km)} away',
    ].join(' · ');
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s16,
            AppSpacing.gutter,
            AppSpacing.s32,
          ),
          children: [
            Row(children: [RoundBackButton(onPressed: onBack)]),
            const SizedBox(height: AppSpacing.s16),
            _MiniMap(clinic: clinic),
            const SizedBox(height: AppSpacing.s16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (clinic.open247)
                  const _Badge(
                    'Open 24/7',
                    dot: true,
                    color: Color(0xFF15803D),
                  ),
                if (clinic.verified)
                  const _Badge(
                    ClinicDetailsScreen.verifiedLabel,
                    icon: Icons.verified_user_outlined,
                    color: AppColors.teal700,
                  ),
                if (vm.mayBeOutdated)
                  const _Badge(
                    ClinicDetailsScreen.mayBeOutdated,
                    color: AppColors.amber,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            Semantics(
              header: true,
              child: Text(
                clinic.name,
                style: AppTextStyles.display.copyWith(fontSize: 28),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              kindLine,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
            if (vm.notVerified) ...[
              const SizedBox(height: AppSpacing.s8),
              const _NotCheckedLine(),
            ],
            const SizedBox(height: AppSpacing.s24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Action(
                    icon: Icons.near_me_outlined,
                    label: 'Directions',
                    filled: vm.callUrl == null,
                    onTap: () => _launch(context, vm.directionsUrl),
                  ),
                ),
                if (vm.callUrl != null)
                  Expanded(
                    child: _Action(
                      icon: Icons.call_outlined,
                      label: 'Call',
                      filled: true,
                      onTap: () => _launch(context, vm.callUrl),
                    ),
                  ),
                Expanded(
                  child: _Action(
                    icon: Icons.share_outlined,
                    label: 'Share',
                    onTap: () => _shareClinic(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s32),
            const _Section('Details'),
            if (clinic.address != null)
              _Row(
                icon: Icons.place_outlined,
                text: clinic.address!,
                sub: clinic.landmark == null ? null : 'Near ${clinic.landmark}',
              ),
            if (clinic.phone != null)
              _Row(icon: Icons.call_outlined, text: clinic.phone!),
            if (clinic.open247)
              const _Row(icon: Icons.schedule_rounded, text: 'Open 24 hours')
            else if (clinic.verified && clinic.hours != null)
              _Row(icon: Icons.schedule_rounded, text: clinic.hours!)
            // Unverified: the line under the name already says it.
            else if (clinic.verified)
              const _Row(
                icon: Icons.schedule_rounded,
                text: ClinicDetailsScreen.hoursNotChecked,
                sub: 'Call before you go.',
              ),
            if (clinic.species.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s24),
              const _Section('Pets they treat'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final String s in clinic.species)
                    Chip(
                      label: Text(_speciesLabel(s)),
                      backgroundColor: AppColors.buttonGray,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.s24),
            Center(
              child: TextButton.icon(
                onPressed: () => _showReport(context, vm),
                icon: const Icon(Icons.flag_outlined),
                label: const Text(ClinicDetailsScreen.reportLabel),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.gray,
                  minimumSize: const Size(0, AppSpacing.minTouchTarget),
                ),
              ),
            ),
            if (vm.showOsmCredit)
              Center(
                child: Semantics(
                  link: true,
                  label: ClinicDetailsScreen.osmCredit,
                  excludeSemantics: true,
                  onTap: () => _launch(context, MapTiles.copyright),
                  child: InkWell(
                    onTap: () => _launch(context, MapTiles.copyright),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            ClinicDetailsScreen.osmCredit,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.gray,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _speciesLabel(String wire) {
    final Species? s = Species.fromWire(wire);
    return s == null ? wire : '${s.label}s';
  }
}

/// BR-24: the reason list and an optional note, then "Thanks" or the error.
Future<void> _showReport(
  BuildContext context,
  ClinicDetailsViewModel vm,
) async {
  final ReportInput? input = await showModalBottomSheet<ReportInput>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _ReportSheet(),
  );
  if (input == null || !context.mounted) return;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  await vm.report.execute(input);
  final String text = switch (vm.report.result) {
    // Firestore keeps the write on the phone and sends it later.
    Ok(value: FlagSend.queued) => ClinicDetailsScreen.savedOnPhone,
    Ok() => ClinicDetailsScreen.reportThanks,
    Error(error: final ClinicException e)
        when e.error == ClinicError.notAllowed =>
      'You already reported this clinic. Thanks!',
    Error(error: final ClinicException e) => e.error.message,
    _ => ClinicError.unknown.message,
  };
  messenger.showSnackBar(SnackBar(content: Text(text)));
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet();

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  FlagReason? _reason;
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        0,
        AppSpacing.gutter,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.s24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'What is wrong?',
              style: AppTextStyles.title.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            RadioGroup<FlagReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final FlagReason r in FlagReason.values)
                    RadioListTile<FlagReason>(
                      value: r,
                      title: Text(r.label),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            TextField(
              controller: _note,
              maxLines: 3,
              inputFormatters: [Utf16LengthLimitingFormatter(flagNoteLimit)],
              decoration: InputDecoration(
                hintText: 'Add a note (optional)',
                filled: true,
                fillColor: AppColors.cardGray,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            FilledButton(
              onPressed: _reason == null
                  ? null
                  : () => Navigator.of(context).pop((
                      reason: _reason!,
                      note: _note.text.trim().isEmpty ? null : _note.text,
                    )),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.teal700,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              child: const Text('Send report'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small map of the clinic's spot (M6): OSM tiles, its pin, the OSM
/// credit inside. Doesn't move; Directions opens the real map.
class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.clinic});

  final Clinic clinic;

  @override
  Widget build(BuildContext context) {
    final LatLng at = LatLng(clinic.lat, clinic.lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 160,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Small map showing where ${clinic.name} is',
                image: true,
                excludeSemantics: true,
                child: IgnorePointer(
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: at,
                      initialZoom: 16,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.none,
                      ),
                    ),
                    children: [
                      if (MapTiles.enabled)
                        TileLayer(
                          urlTemplate: MapTiles.url,
                          userAgentPackageName: MapTiles.userAgentPackage,
                          maxNativeZoom: 19,
                        )
                      else
                        const ColoredBox(color: Color(0xFFF3F4F6)),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: at,
                            width: 40,
                            height: 40,
                            child: ClinicPin(kind: clinic.kind, size: 36),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Positioned(right: 8, bottom: 8, child: MapCredit()),
          ],
        ),
      ),
    );
  }
}

/// "Not checked by FurKeeper yet · call before you go" (unverified only).
class _NotCheckedLine extends StatelessWidget {
  const _NotCheckedLine();

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ClinicDetailsScreen.notCheckedLine,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.gray,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.color, this.dot = false, this.icon});

  final String text;
  final Color color;
  final bool dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          if (icon != null) ...[
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: filled ? AppColors.teal700 : AppColors.veryLightTeal,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: filled ? AppColors.white : AppColors.teal700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: AppTextStyles.bodySmall.copyWith(
          color: AppColors.gray,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.text, this.sub});

  final IconData icon;
  final String text;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, color: AppColors.teal)),
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: AppTextStyles.body.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub!,
                      style: AppTextStyles.body.copyWith(color: AppColors.gray),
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
