import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// A picked city, or an empty one ("No city").
typedef CityChoice = ({String? city});

/// The bundled PH places list, with a search box. There is no free text:
/// only a row from the list can be picked (Edit profile City field).
Future<CityChoice?> showCityPickerSheet(
  BuildContext context, {
  required List<String> Function(String query) options,
  String? selected,
}) {
  return showModalBottomSheet<CityChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.cardLarge),
      ),
    ),
    builder: (_) => CityPickerSheet(options: options, selected: selected),
  );
}

class CityPickerSheet extends StatefulWidget {
  const CityPickerSheet({
    super.key,
    required this.options,
    required this.selected,
  });

  static const String title = 'Pick your city';
  static const String searchHint = 'Search your city';
  static const String none = 'No city';

  final List<String> Function(String query) options;
  final String? selected;

  @override
  State<CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<CityPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final List<String> cities = widget.options(_query);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          AppSpacing.s8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                CityPickerSheet.title,
                style: AppTextStyles.headline,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            TextField(
              onChanged: (value) => setState(() => _query = value),
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.search,
              style: AppTextStyles.body,
              decoration: InputDecoration(
                hintText: CityPickerSheet.searchHint,
                hintStyle: AppTextStyles.body.copyWith(color: AppColors.gray),
                filled: true,
                fillColor: AppColors.cardGray,
                prefixIcon: const Icon(Icons.search, color: AppColors.gray),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: AppColors.teal700,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Expanded(
              child: ListView(
                children: [
                  _CityRow(
                    label: CityPickerSheet.none,
                    selected: widget.selected == null,
                    onTap: () =>
                        Navigator.of(context).pop((city: null)),
                  ),
                  for (final String city in cities)
                    _CityRow(
                      label: city,
                      selected: city == widget.selected,
                      onTap: () => Navigator.of(context).pop((city: city)),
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

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? AppColors.teal700 : AppColors.ink,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: AppColors.teal700,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
