import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/ui/clinics/empty_clinics_view.dart';
import 'package:furkeeper/ui/clinics/vet_map_viewmodel.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';
import 'package:furkeeper/ui/clinics/widgets/place_picker.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/utils/ph_places.dart';

/// "dogs, cats, exotics" (page 11 list line).
String speciesLine(Clinic c) {
  final List<String> parts = [
    if (c.species.contains('dog')) 'dogs',
    if (c.species.contains('cat')) 'cats',
    if (c.treatsExotics) 'exotics',
  ];
  return parts.join(', ');
}

/// "1.2 km", "850 m".
String distanceText(double km) =>
    km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

/// Vet map (screen 9, prototype v2 page 11). [sos] = opened from the SOS
/// pill (BR-22).
class VetMapScreen extends StatefulWidget {
  const VetMapScreen({super.key, this.sos = false});

  final bool sos;

  static const String searchHint = 'Search vets near you';
  static const String myLocationLabel = 'Use my location';

  /// M4: the SOS pill on the map and what TalkBack reads.
  static const String sosText = 'SOS · 24/7';
  static const String sosLabel = 'Emergency: show 24/7 clinics';

  @override
  State<VetMapScreen> createState() => _VetMapScreenState();
}

class _VetMapScreenState extends State<VetMapScreen> {
  late final VetMapViewModel _vm = context.read<VetMapViewModel>();
  final MapController _map = MapController();
  final TextEditingController _search = TextEditingController();

  /// The centre the map shows; the map moves when the view model's changes.
  /// Starts at the centre the map is first built with.
  late (double, double) _shownCentre;

  @override
  void initState() {
    super.initState();
    _shownCentre = (_vm.lat, _vm.lng);
    _vm.addListener(_onChange);
    // After the first frame: the view model notifies listeners, which must
    // not happen while its provider is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.sos) _vm.applySos();
      _vm.start();
    });
  }

  @override
  void didUpdateWidget(VetMapScreen old) {
    super.didUpdateWidget(old);
    if (widget.sos && !old.sos) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _vm.applySos();
      });
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    final (double, double) centre = (_vm.lat, _vm.lng);
    if (_shownCentre != centre) {
      _shownCentre = centre;
      _centre();
    }
    final String? message = _vm.takeMessage();
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    if (_vm.takeExplainerRequest()) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await context.pushNamed(AppRouteNames.allowLocation);
        if (mounted) await _vm.afterExplainer();
      });
    }
  }

  /// The list sheet's starting height (part of the body).
  static const double _sheetSize = 0.42;

  /// Height of the body (the map area), from the last build.
  double _bodyHeight = 0;

  /// The map hidden behind the search box/chips (top) and behind the list
  /// sheet + OSM credit (bottom): the centre goes in the space between.
  EdgeInsets get _mapPadding => EdgeInsets.only(
    top: MediaQuery.paddingOf(context).top + 236,
    bottom: _bodyHeight * _sheetSize + 56,
  );

  void _centre() {
    try {
      _map.fitCamera(ClinicMap.focus(_vm.lat, _vm.lng, _mapPadding));
    } on Object {
      // Not laid out yet: the map's initial fit centres it.
    }
  }

  Future<void> _pickPlace() async {
    final PhPlace? place = await showPlacePicker(context);
    if (place != null) await _vm.choosePlace(place);
  }

  void _open(Clinic c, {double? km}) => context.pushNamed(
    AppRouteNames.clinicDetails,
    pathParameters: {AppRouteParams.clinicId: c.id},
    extra: km,
  );

  /// M8: Google Maps' own search; nothing is read back.
  Future<void> _searchGoogle() async {
    final Uri? url = _vm.googleMapsSearchUrl;
    if (url == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open Google Maps.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            _bodyHeight = box.maxHeight;
            final double sheetTop = _bodyHeight * _sheetSize;
            final List<ClinicHit> hits = _vm.visible;
            return Stack(
              children: [
                Positioned.fill(
                  child: ClinicMap(
                    controller: _map,
                    lat: _vm.lat,
                    lng: _vm.lng,
                    showMe: _vm.nearMe,
                    hits: hits,
                    onOpen: (c) => _open(c),
                    padding: _mapPadding,
                  ),
                ),
                // M5: a soft white strip so the search box and chips don't
                // sit on pins. Decoration only: map drags pass through.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Stack(
                    children: [
                      const Positioned.fill(child: _TopFade()),
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.s16,
                            AppSpacing.s16,
                            AppSpacing.s16,
                            AppSpacing.s16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SearchBox(
                                controller: _search,
                                onChanged: _vm.setQuery,
                              ),
                              const SizedBox(height: 12),
                              _Chips(
                                selected: _vm.filter,
                                onSelected: _vm.setFilter,
                              ),
                              const SizedBox(height: 8),
                              const MapLegend(),
                              const SizedBox(height: 8),
                              // Side by side; the SOS pill goes under the
                              // area pill when big text needs the room.
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _AreaPill(
                                    label: _vm.centreLabel,
                                    onTap: _pickPlace,
                                  ),
                                  _SosButton(onTap: _vm.applySos),
                                ],
                              ),
                              const BuddyTip(
                                screen: BuddyTips.vetMap,
                                padding: EdgeInsets.only(top: 8),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: AppSpacing.s16,
                  bottom: sheetTop + 12,
                  child: FloatingActionButton.small(
                    heroTag: 'my-location',
                    tooltip: VetMapScreen.myLocationLabel,
                    backgroundColor: AppColors.white,
                    foregroundColor: AppColors.teal700,
                    onPressed: _vm.useMyLocation,
                    child: const Icon(Icons.my_location_rounded),
                  ),
                ),
                // BR-45: the OSM credit stays visible above the sheet.
                Positioned(
                  left: AppSpacing.s16,
                  bottom: sheetTop + 16,
                  child: const MapCredit(),
                ),
                DraggableScrollableSheet(
                  initialChildSize: _sheetSize,
                  minChildSize: 0.18,
                  maxChildSize: 0.9,
                  builder: (context, scroll) => _ListSheet(
                    scroll: scroll,
                    vm: _vm,
                    hits: hits,
                    onOpen: _open,
                    onClear: () {
                      _search.clear();
                      _vm.clearFilters();
                    },
                    onSearchGoogle: _searchGoogle,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      elevation: 3,
      shadowColor: const Color(0x22111827),
      borderRadius: BorderRadius.circular(999),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: VetMapScreen.searchHint,
          hintStyle: AppTextStyles.body.copyWith(color: AppColors.gray),
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.ink),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }
}

/// All / Open 24/7 / Exotics / Pet shops: selected = ink pill.
class _Chips extends StatelessWidget {
  const _Chips({required this.selected, required this.onSelected});

  final ClinicFilter selected;
  final ValueChanged<ClinicFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final ClinicFilter f in ClinicFilter.values) ...[
            Semantics(
              button: true,
              selected: f == selected,
              inMutuallyExclusiveGroup: true,
              label: f.label,
              onTap: () => onSelected(f),
              excludeSemantics: true,
              child: Material(
                color: f == selected ? AppColors.ink : AppColors.white,
                shape: const StadiumBorder(),
                elevation: f == selected ? 0 : 2,
                shadowColor: const Color(0x22111827),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelected(f),
                  child: Container(
                    height: AppSpacing.minTouchTarget,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    alignment: Alignment.center,
                    child: Text(
                      f.label,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: f == selected ? AppColors.white : AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _AreaPill extends StatelessWidget {
  const _AreaPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Area: $label. Change area',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.white,
        shape: const StadiumBorder(),
        elevation: 2,
        shadowColor: const Color(0x22111827),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.place_outlined,
                  size: 18,
                  color: AppColors.teal,
                ),
                const SizedBox(width: 6),
                // Long place names shrink instead of overflowing.
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const Icon(Icons.expand_more_rounded, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListSheet extends StatelessWidget {
  const _ListSheet({
    required this.scroll,
    required this.vm,
    required this.hits,
    required this.onOpen,
    required this.onClear,
    required this.onSearchGoogle,
  });

  final ScrollController scroll;
  final VetMapViewModel vm;
  final List<ClinicHit> hits;
  final void Function(Clinic c, {double? km}) onOpen;
  final VoidCallback onClear;
  final VoidCallback onSearchGoogle;

  @override
  Widget build(BuildContext context) {
    final error = vm.error;
    return Material(
      color: AppColors.white,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          12,
          AppSpacing.gutter,
          AppSpacing.s24,
        ),
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.dotGray,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    vm.listTitle,
                    style: AppTextStyles.headline.copyWith(fontSize: 24),
                  ),
                ),
              ),
              if (!vm.loading && error == null)
                Text(
                  vm.countText,
                  style: AppTextStyles.body.copyWith(color: AppColors.gray),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          if (vm.loading)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.s24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s16),
              child: Column(
                children: [
                  Text(
                    error.error.message,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(color: AppColors.gray),
                  ),
                  TextButton(
                    onPressed: vm.retry,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            )
          else if (hits.isEmpty)
            EmptyClinicsView(
              text: vm.emptyText,
              onClearFilters: onClear,
              onSuggest: () => context.pushNamed(AppRouteNames.sendFeedback),
              googleQuery: vm.googleMapsQuery,
              onSearchGoogle: onSearchGoogle,
              compact: true,
            )
          else
            for (final ClinicHit h in hits)
              _ClinicRow(
                hit: h,
                onTap: () => onOpen(h.clinic, km: h.distanceKm),
              ),
        ],
      ),
    );
  }
}

class _ClinicRow extends StatelessWidget {
  const _ClinicRow({required this.hit, required this.onTap});

  /// M3: the list only marks verified clinics.
  static const String verifiedBadge = 'Verified ✓';

  final ClinicHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Clinic c = hit.clinic;
    final String line = [
      distanceText(hit.distanceKm),
      if (c.kind == ClinicKind.petshop) 'pet shop',
      if (c.open247) 'open 24/7',
      if (speciesLine(c).isNotEmpty) speciesLine(c),
    ].join(' · ');
    return Semantics(
      button: true,
      label: [c.name, line, if (c.verified) 'verified'].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: AppTextStyles.title.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      line,
                      style: AppTextStyles.body.copyWith(color: AppColors.gray),
                    ),
                  ],
                ),
              ),
              if (c.verified) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.veryLightTeal,
                    border: Border.all(color: AppColors.teal700),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    verifiedBadge,
                    maxLines: 1,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.teal700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// M5: white at the top, fading out under the area row. Never takes taps.
class _TopFade extends StatelessWidget {
  const _TopFade();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF2FFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)],
            stops: [0, 0.7, 1],
          ),
        ),
      ),
    );
  }
}

/// M4: the red "SOS · 24/7" pill: Open 24/7 on, verified first (BR-22).
class _SosButton extends StatelessWidget {
  const _SosButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: VetMapScreen.sosLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.red,
        shape: const StadiumBorder(),
        elevation: 2,
        shadowColor: const Color(0x22111827),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              VetMapScreen.sosText,
              maxLines: 1,
              style: AppTextStyles.body.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
