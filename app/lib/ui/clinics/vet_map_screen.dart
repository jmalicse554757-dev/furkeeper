import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/ui/clinics/empty_clinics_view.dart';
import 'package:furkeeper/ui/clinics/vet_map_viewmodel.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/utils/buddy_help.dart';
import 'package:furkeeper/ui/core/widgets/buddy_help_button.dart';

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

  /// Test handles for the layout checks (strip, list sheet).
  static const Key stripKey = Key('vet-map-strip');
  static const Key sheetKey = Key('vet-map-sheet');

  /// The list sheet's handle + header (tap: Show list / Show map).
  static const Key sheetHeaderKey = Key('vet-map-sheet-header');
  static const String showListLabel = 'Show list';
  static const String showMapLabel = 'Show map';

  /// A clinic card in the list sheet (tests).
  static Key rowKey(String clinicId) =>
      ValueKey<String>('clinic-row:$clinicId');
  /// M4: the round SOS button on the map and what TalkBack reads.
  static const String sosLabel = 'SOS, find a 24/7 vet now';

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
    _liveSheet.dispose();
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

  /// The list sheet's starting height (part of the body) on a roomy
  /// screen; less when big text makes the top strip tall.
  static const double _defaultSheet = 0.42;
  static const double _minSheet = 0.18;
  static const double _maxSheet = 0.9;

  /// The list's top padding (above the handle).
  static const double _sheetTopPad = 12;

  /// Room the focused pin needs between the strip and the credit.
  static const double _pinRoom = 48 + 16;

  /// Space between the credit / my-location button and the sheet.
  static const double _aboveSheet = 12;

  /// The sheet's starting size, worked out from the measured strip.
  double _sheetSize = _defaultSheet;

  /// What the sheet starts at: [_sheetSize], or [_maxSheet] after "Show
  /// list". A new value makes a new sheet ([_sheetGen] in its key).
  double _sheetTarget = _defaultSheet;
  int _sheetGen = 0;

  /// The sheet's size now (the owner drags it); the credit and the
  /// my-location button ride on top of it.
  final ValueNotifier<double> _liveSheet = ValueNotifier(_defaultSheet);

  /// Height of the body (the map area), from the last build.
  double _bodyHeight = 0;

  /// Measured heights of the top strip (with the status bar) and of the
  /// OSM credit (it wraps at big text). 0 until the first layout.
  double _stripHeight = 0;
  double _creditHeight = 0;

  /// The map hidden behind the strip (top) and behind the list sheet +
  /// OSM credit (bottom): the centre goes in the visible band between.
  EdgeInsets get _mapPadding => EdgeInsets.only(
    top: _stripHeight > 0
        ? _stripHeight + 8
        : MediaQuery.paddingOf(context).top + 236,
    bottom: _bodyHeight * _sheetSize + _aboveSheet + _creditHeight + 8,
  );

  /// Text at 150 % or more (the phone's font size setting): the map key
  /// and the Buddy tip move from the strip into the list sheet.
  static bool _bigText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) >= 15;

  void _onStripSize(Size size) {
    if (size.height == _stripHeight) return;
    _stripHeight = size.height;
    _fitSheet();
  }

  void _onCreditSize(Size size) {
    if (size.height == _creditHeight) return;
    _creditHeight = size.height;
    _fitSheet();
  }

  /// Big text makes the strip tall: start the sheet lower so the pin and
  /// the credit still have a visible band (never above 42 %, never below
  /// the sheet's smallest size).
  void _fitSheet() {
    if (!mounted || _bodyHeight <= 0 || _stripHeight <= 0) return;
    final double free =
        _bodyHeight - _stripHeight - _pinRoom - _creditHeight - _aboveSheet;
    final double size = (free / _bodyHeight).clamp(_minSheet, _defaultSheet);
    if ((size - _sheetSize).abs() > 0.001) {
      // A new starting size makes a new sheet (keyed by its size).
      final bool expanded = _sheetTarget == _maxSheet;
      setState(() {
        _sheetSize = size;
        if (!expanded) {
          _sheetTarget = size;
          _sheetGen++;
        }
      });
      if (!expanded) _liveSheet.value = size;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _centre();
    });
  }

  /// Tap on the sheet header (or TalkBack's "Show list"): the list opens
  /// tall, no drag needed; again ("Show map") back to the start size.
  void _toggleSheet() {
    final bool open = _liveSheet.value < _maxSheet - 0.05;
    setState(() {
      _sheetTarget = open ? _maxSheet : _sheetSize;
      _sheetGen++;
    });
    _liveSheet.value = _sheetTarget;
  }

  void _centre() {
    try {
      _map.fitCamera(
        ClinicMap.focus(LatLng(_vm.lat, _vm.lng), ClinicMap.zoom, _mapPadding),
      );
    } on Object {
      // Not laid out yet: the map's initial fit centres it.
    }
  }

  void _open(Clinic c, {double? km}) => context.pushNamed(
    AppRouteNames.clinicDetails,
    pathParameters: {AppRouteParams.clinicId: c.id},
    extra: km,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            if (box.maxHeight != _bodyHeight) {
              _bodyHeight = box.maxHeight;
              WidgetsBinding.instance.addPostFrameCallback((_) => _fitSheet());
            }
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
                // The map key: a small chip in the top-left corner, just
                // under the strip (always on screen since Dec 15).
                Positioned(
                  left: AppSpacing.s16,
                  right: AppSpacing.s16,
                  top: _mapPadding.top,
                  // Decoration only: a tap meant for a pin under it still
                  // lands (TalkBack still reads the key).
                  child: const IgnorePointer(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: MapLegend(),
                    ),
                  ),
                ),
                // M5: a solid white strip so the search box and chips don't
                // sit on pins. Decoration only: never takes taps.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _MeasureSize(
                    onChange: _onStripSize,
                    child: Stack(
                      key: VetMapScreen.stripKey,
                      children: [
                        const Positioned.fill(child: _TopStrip()),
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
                                Row(
                                  children: [
                                    Expanded(
                                      child: _SearchBox(
                                        controller: _search,
                                        onChanged: _vm.setQuery,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const BuddyHelpButton(
                                      screen: HelpScreen.vets,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                // One filter row (declutter, Dec 15): the
                                // map key moved to a corner chip and the SOS
                                // bar became a button on the map.
                                _Chips(
                                  filter: _vm.filter,
                                  nearMe: _vm.nearMe,
                                  onFilter: _vm.setFilter,
                                  onNearYou: _vm.useMyLocation,
                                ),
                                if (!_bigText(context))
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
                ),
                // The my-location button and the OSM credit (BR-45) ride
                // just above the sheet, wherever the owner drags it.
                ValueListenableBuilder<double>(
                  valueListenable: _liveSheet,
                  builder: (context, sheet, _) {
                    final double sheetTop = _bodyHeight * sheet + _aboveSheet;
                    return Stack(
                      children: [
                        // M4: a round red SOS button on the map, above the
                        // my-location button: opens Open 24/7 (BR-22).
                        Positioned(
                          right: AppSpacing.s16,
                          bottom:
                              sheetTop +
                              AppSpacing.minTouchTarget +
                              AppSpacing.s8,
                          child: _SosButton(onTap: _vm.applySos),
                        ),
                        Positioned(
                          right: AppSpacing.s16,
                          bottom: sheetTop,
                          child: FloatingActionButton.small(
                            heroTag: 'my-location',
                            tooltip: VetMapScreen.myLocationLabel,
                            backgroundColor: AppColors.white,
                            foregroundColor: AppColors.teal700,
                            onPressed: _vm.useMyLocation,
                            child: const Icon(Icons.my_location_rounded),
                          ),
                        ),
                        // BR-45: the credit stays on screen: as wide as the space
                        // left of the button, wrapping at big text.
                        Positioned(
                          left: AppSpacing.s16,
                          right: AppSpacing.s16 + 40 + AppSpacing.s8,
                          bottom: sheetTop,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            heightFactor: 1,
                            child: _MeasureSize(
                              onChange: _onCreditSize,
                              child: const MapCredit(),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                NotificationListener<DraggableScrollableNotification>(
                  onNotification: (n) {
                    _liveSheet.value = n.extent;
                    return false;
                  },
                  child: DraggableScrollableSheet(
                    key: ValueKey<int>(_sheetGen),
                    initialChildSize: _sheetTarget,
                    minChildSize: _minSheet,
                    maxChildSize: _maxSheet,
                    builder: (context, scroll) => _ListSheet(
                      scroll: scroll,
                      expanded: _sheetTarget == _maxSheet,
                      onToggle: _toggleSheet,
                      vm: _vm,
                      hits: hits,
                      onOpen: _open,
                      onClear: () {
                        _search.clear();
                        _vm.clearFilters();
                      },
                    ),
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

/// The one filter row (same pill look as the Care tab): All · Near you ·
/// Open 24/7 · Exotics · Pet shops. "Near you" is a location toggle (GPS);
/// the other four pick a single filter.
class _Chips extends StatelessWidget {
  const _Chips({
    required this.filter,
    required this.nearMe,
    required this.onFilter,
    required this.onNearYou,
  });

  final ClinicFilter filter;
  final bool nearMe;
  final ValueChanged<ClinicFilter> onFilter;
  final VoidCallback onNearYou;

  @override
  Widget build(BuildContext context) {
    Widget filterChip(ClinicFilter f) => ChoicePill(
      label: f.label,
      selected: filter == f,
      onTap: () => onFilter(f),
    );
    // One line that scrolls sideways when the chips don't all fit.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          filterChip(ClinicFilter.all),
          const SizedBox(width: AppSpacing.s8),
          ChoicePill(
            label: 'Near you',
            selected: nearMe,
            mutuallyExclusive: false,
            onTap: onNearYou,
          ),
          const SizedBox(width: AppSpacing.s8),
          filterChip(ClinicFilter.open247),
          const SizedBox(width: AppSpacing.s8),
          filterChip(ClinicFilter.exotics),
          const SizedBox(width: AppSpacing.s8),
          filterChip(ClinicFilter.petShops),
        ],
      ),
    );
  }
}

class _ListSheet extends StatelessWidget {
  const _ListSheet({
    required this.scroll,
    required this.expanded,
    required this.onToggle,
    required this.vm,
    required this.hits,
    required this.onOpen,
    required this.onClear,
  });

  final ScrollController scroll;

  /// Opened tall with "Show list".
  final bool expanded;
  final VoidCallback onToggle;
  final VetMapViewModel vm;
  final List<ClinicHit> hits;
  final void Function(Clinic c, {double? km}) onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final error = vm.error;
    return Material(
      key: VetMapScreen.sheetKey,
      color: AppColors.white,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          _VetMapScreenState._sheetTopPad,
          AppSpacing.gutter,
          AppSpacing.s24,
        ),
        children: [
          // The handle, the header and the first card (Dec 9).
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tap the handle or the header to open the list (TalkBack:
              // "Show list"), so nobody needs a drag gesture.
              Semantics(
                button: true,
                label: expanded
                    ? VetMapScreen.showMapLabel
                    : VetMapScreen.showListLabel,
                onTap: onToggle,
                child: GestureDetector(
                  key: VetMapScreen.sheetHeaderKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggle,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      const SizedBox(height: AppSpacing.s8),
                      // Title, then the count: side by side when they fit,
                      // the count under the title at big text (Dec 9).
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.s8,
                        runSpacing: 4,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              vm.listTitle,
                              style: AppTextStyles.headline.copyWith(
                                fontSize: 24,
                              ),
                            ),
                          ),
                          if (!vm.loading && error == null)
                            Text(
                              vm.countText,
                              style: AppTextStyles.body.copyWith(
                                color: AppColors.gray,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              if (!vm.loading && error == null && hits.isNotEmpty)
                _ClinicRow(
                  hit: hits.first,
                  onTap: () =>
                      onOpen(hits.first.clinic, km: hits.first.distanceKm),
                ),
            ],
          ),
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
              compact: true,
            )
          else
            for (final ClinicHit h in hits.skip(1))
              _ClinicRow(
                hit: h,
                onTap: () => onOpen(h.clinic, km: h.distanceKm),
              ),
          // Big text: the Buddy tip lives here, after the list (the map key
          // is a corner chip), so the first card shows at the start.
          if (_VetMapScreenState._bigText(context)) ...[
            const SizedBox(height: AppSpacing.s16),
            const BuddyTip(
              screen: BuddyTips.vetMap,
              padding: EdgeInsets.only(top: AppSpacing.s8),
            ),
          ],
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
    // Compact (Dec 9): name, the Verified badge under it, then the
    // distance line in at most 2 lines.
    final Widget badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
    );
    return Semantics(
      key: VetMapScreen.rowKey(hit.clinic.id),
      button: true,
      label: [c.name, line, if (c.verified) 'verified'].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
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
              if (c.verified) ...[const SizedBox(height: 4), badge],
              const SizedBox(height: 4),
              Text(
                line,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// M5: a solid white strip behind the search box and the filter chips, so
/// the map doesn't show through. Never takes taps.
class _TopStrip extends StatelessWidget {
  const _TopStrip();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Color(0x1A111827),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }
}

/// M4: a small round red SOS button on the map (above my-location). Opens
/// the map with Open 24/7 on, verified clinics first (BR-22).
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
      child: SizedBox(
        width: AppSpacing.minTouchTarget,
        height: AppSpacing.minTouchTarget,
        child: Material(
          color: AppColors.red,
          shape: const CircleBorder(),
          elevation: 3,
          shadowColor: const Color(0x33000000),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const Center(
              child: Icon(Icons.emergency_rounded, color: AppColors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports its child's size after each layout that changes it.
class _MeasureSize extends SingleChildRenderObjectWidget {
  const _MeasureSize({required this.onChange, required super.child});

  final ValueChanged<Size> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureSize(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureSize renderObject,
  ) => renderObject.onChange = onChange;
}

class _RenderMeasureSize extends RenderProxyBox {
  _RenderMeasureSize(this.onChange);

  ValueChanged<Size> onChange;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final Size now = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange(now));
  }
}
