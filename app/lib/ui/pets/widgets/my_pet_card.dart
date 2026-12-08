import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/pet_summary.dart';

// One pet on My pets (prototype v2 page 7) and its care chip.

/// One pet on My pets: the photo tile with a white details card overlapping
/// it on the right. The whole card is one tap target.
class MyPetCard extends StatelessWidget {
  const MyPetCard({
    super.key,
    required this.pet,
    required this.onTap,
    this.status,
  });

  final Pet pet;
  final VoidCallback onTap;

  /// The care chip (M4); null hides it (memorial, or still loading).
  final PetCareChip? status;

  /// How far the card reaches over the tile.
  static const double overlap = 15;

  static const List<BoxShadow> shadow = [
    BoxShadow(color: Color(0x0D111827), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F111827), blurRadius: 20, offset: Offset(0, 8)),
  ];

  @override
  Widget build(BuildContext context) {
    final String? ageWeight = ageWeightLine(pet, DateTime.now());
    final TextStyle line = AppTextStyles.bodySmall.copyWith(
      color: AppColors.gray,
      fontWeight: FontWeight.w500,
    );
    final Widget details = Container(
      constraints: const BoxConstraints(minHeight: PetTile.height - 20),
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pet.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (pet.sex case final Sex sex)
                Icon(
                  sex == Sex.male ? Icons.male : Icons.female,
                  size: 22,
                  color: sex == Sex.male
                      ? AppColors.maleText
                      : AppColors.femaleText,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            speciesBreedLine(pet),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: line,
          ),
          if (pet.passedAway)
            Text(
              'Forever loved',
              style: line.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
            )
          else if (ageWeight != null)
            Text(ageWeight, style: line),
          if (status case final PetCareChip chip) ...[
            const SizedBox(height: 6),
            chip,
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Flexible: wraps at 200% text in a narrow card (D6 audit).
              Flexible(
                child: Text(
                  'View details',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.teal700,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.teal700,
              ),
            ],
          ),
        ],
      ),
    );
    final PetCareChip? chip = status;
    return Semantics(
      button: true,
      label: chip == null
          ? petCardLabel(pet)
          : '${petCardLabel(pet)}, ${chip.label}',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            PetTile(pet: pet),
            Padding(
              padding: const EdgeInsets.only(left: PetTile.width - overlap),
              child: SizedBox(width: double.infinity, child: details),
            ),
          ],
        ),
      ),
    );
  }
}

/// My pets status chip (prototype v2 page 7): amber "Deworming due Fri",
/// red "Heartworm overdue", or green "All up to date".
class PetCareChip extends StatelessWidget {
  const PetCareChip({super.key, required this.text, required this.status});

  static const String allGood = 'All up to date';

  /// Null = all up to date.
  final String? text;
  final CareStatus? status;

  String get label => text ?? allGood;

  @override
  Widget build(BuildContext context) {
    final (Color tint, Color dot, Color ink) = switch (status) {
      CareStatus.overdue => (
        AppColors.lightCoral,
        const Color(0xFFDC2626),
        AppColors.red,
      ),
      CareStatus.dueSoon => (
        const Color(0xFFFEF3C7),
        const Color(0xFFF59E0B),
        AppColors.amber,
      ),
      _ => (
        const Color(0xFFDCFCE7),
        const Color(0xFF16A34A),
        const Color(0xFF15803D),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
