import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/utils/ph_places.dart';

/// "Choose your area": the bundled place list with a search box (location
/// off or denied; no geocoding, never Nominatim). Returns the place.
Future<PhPlace?> showPlacePicker(BuildContext context) =>
    showModalBottomSheet<PhPlace>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _PlacePicker(),
    );

class _PlacePicker extends StatefulWidget {
  const _PlacePicker();

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final List<PhPlace> places = searchPlaces(_query);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.gutter,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  'Choose your area',
                  style: AppTextStyles.title.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.gutter,
              ),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search a city or Davao district',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: AppColors.cardGray,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Expanded(
              child: places.isEmpty
                  ? Center(
                      child: Text(
                        'No place by that name in the list.',
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: places.length,
                      itemBuilder: (context, i) => ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.gutter,
                        ),
                        leading: const Icon(
                          Icons.place_outlined,
                          color: AppColors.teal,
                        ),
                        title: Text(places[i].name),
                        subtitle: Text(places[i].region),
                        onTap: () => Navigator.of(context).pop(places[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
