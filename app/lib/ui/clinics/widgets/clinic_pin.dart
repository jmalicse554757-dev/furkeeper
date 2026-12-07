import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';

/// Map pins: vet = teal circle with a cross, pet shop = coral circle with a
/// paw. Drawn [size] wide inside a 48 dp tap area.
class ClinicPin extends StatelessWidget {
  const ClinicPin({super.key, required this.kind, this.size = 32});

  /// The vet cross and the shop paw.
  static IconData icon(ClinicKind kind) =>
      kind == ClinicKind.petshop ? Icons.pets_rounded : Icons.add_rounded;

  static Color color(ClinicKind kind) =>
      kind == ClinicKind.petshop ? AppColors.coral : AppColors.teal700;

  final ClinicKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bool shop = kind == ClinicKind.petshop;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color(kind),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: size / 16),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
      ),
      alignment: Alignment.center,
      child: Icon(
        icon(kind),
        size: size * (shop ? 0.5 : 0.7),
        color: AppColors.white,
      ),
    );
  }
}

/// Several close clinics: a teal circle with the count.
class ClusterPin extends StatelessWidget {
  const ClusterPin({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.teal900,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
      ),
      alignment: Alignment.center,
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            count > 99 ? '99+' : '$count',
            textScaler: TextScaler.noScaling,
            style: AppTextStyles.body.copyWith(
              color: AppColors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// "✚ Vet · 🐾 Pet shop" under the filter chips.
class MapLegend extends StatelessWidget {
  const MapLegend({super.key});

  static const String label =
      'Map key: teal cross pins are vets, coral paw pins are pet shops.';

  @override
  Widget build(BuildContext context) {
    final TextStyle style = AppTextStyles.bodySmall.copyWith(
      color: AppColors.ink,
      fontWeight: FontWeight.w600,
    );
    Widget item(ClinicKind kind, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClinicPin(kind: kind, size: 18),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: style)),
      ],
    );
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: AppSpacing.s8 / 2,
        ),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            item(ClinicKind.vet, 'Vet'),
            Text('·', style: style),
            item(ClinicKind.petshop, 'Pet shop'),
          ],
        ),
      ),
    );
  }
}
