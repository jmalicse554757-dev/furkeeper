import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';

/// Map pins: a teardrop that points at the spot. Vet = teal drop with a
/// white medical cross, pet shop = coral drop with a white paw. The round
/// head is [size] across; the whole pin is a little taller for the point.
class ClinicPin extends StatelessWidget {
  const ClinicPin({super.key, required this.kind, this.size = 30});

  /// The vet cross and the shop paw.
  static IconData icon(ClinicKind kind) =>
      kind == ClinicKind.petshop ? Icons.pets_rounded : Icons.local_hospital;

  static Color color(ClinicKind kind) =>
      kind == ClinicKind.petshop ? AppColors.coral : AppColors.teal700;

  final ClinicKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bool shop = kind == ClinicKind.petshop;
    // A rounded square turned 45°: three corners stay round (the head), the
    // fourth is sharp and ends up at the bottom (the point). The icon rides
    // on top, upright.
    final double box = size * math.sqrt2;
    return SizedBox(
      width: box,
      height: box,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: color(kind),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(size / 2),
                  topRight: Radius.circular(size / 2),
                  bottomLeft: Radius.circular(size / 2),
                  bottomRight: const Radius.circular(4),
                ),
                border: Border.all(color: AppColors.white, width: size / 14),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 6),
                ],
              ),
            ),
          ),
          Icon(
            icon(kind),
            size: size * (shop ? 0.5 : 0.56),
            color: AppColors.white,
          ),
        ],
      ),
    );
  }
}

/// Several close clinics: a small, flat teal circle with the count.
class ClusterPin extends StatelessWidget {
  const ClusterPin({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.teal900,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 4)],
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

/// "✚ Vet · 🐾 Pet shop": a small key chip in the map's corner.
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
        ClinicPin(kind: kind, size: 16),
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
          boxShadow: const [BoxShadow(color: Color(0x1A111827), blurRadius: 6)],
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
