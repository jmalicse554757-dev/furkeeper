import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/ui/clinics/widgets/clinic_pin.dart';
import 'package:furkeeper/ui/clinics/widgets/pin_clusters.dart';

/// OpenStreetMap tiles and credit (BR-45, OSM tile usage policy).
abstract final class MapTiles {
  static const String url = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String userAgentPackage = 'com.joshuamalicse.furkeeper';
  static const String credit = 'OpenStreetMap contributors';
  static final Uri copyright = Uri.parse(
    'https://www.openstreetmap.org/copyright',
  );

  /// Widget tests turn tiles off (no network in tests).
  static bool enabled = true;
}

/// The vet map: OSM tiles, the centre dot and the clinic pins (vet = teal
/// cross, pet shop = coral paw; close pins share a count circle).
class ClinicMap extends StatelessWidget {
  const ClinicMap({
    super.key,
    required this.controller,
    required this.lat,
    required this.lng,
    required this.showMe,
    required this.hits,
    required this.onOpen,
    this.padding = EdgeInsets.zero,
  });

  /// Map zoom when it centres on a point.
  static const double zoom = 14;

  /// Centres [lat]/[lng] in the part of the map not covered by [padding]
  /// (the search box and chips on top, the list sheet below).
  static CameraFit focus(LatLng at, double zoom, EdgeInsets padding) =>
      CameraFit.coordinates(
        coordinates: [at],
        padding: padding,
        minZoom: zoom,
        maxZoom: zoom,
      );

  /// The parts of the map hidden behind other widgets.
  final EdgeInsets padding;

  final MapController controller;
  final double lat;
  final double lng;

  /// The blue dot is the phone's location (not shown for a picked place).
  final bool showMe;
  final List<ClinicHit> hits;
  final ValueChanged<Clinic> onOpen;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Map of nearby clinics. The list below has the same clinics.',
      child: FlutterMap(
        mapController: controller,
        options: MapOptions(
          // Applied by flutter_map once the map has its size.
          initialCameraFit: focus(LatLng(lat, lng), zoom, padding),
          minZoom: 5,
          maxZoom: pinClusterMaxZoom,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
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
          if (showMe)
            MarkerLayer(
              markers: [
                Marker(
                  point: LatLng(lat, lng),
                  width: 28,
                  height: 28,
                  child: const _MeDot(),
                ),
              ],
            ),
          _PinLayer(hits: hits, onOpen: onOpen, padding: padding),
        ],
      ),
    );
  }
}

/// "© OpenStreetMap contributors", always visible on the map (BR-45; the
/// screen places it above the list sheet). Tap → the OSM copyright page.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  /// The most the credit's text grows with the phone's text size.
  static const double maxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      label: '© ${MapTiles.credit}',
      onTap: _open,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _open,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '© ${MapTiles.credit}',
            // Wraps to the width it gets; grows with the text setting up to
            // 130 % so it still fits between the strip and the list on a
            // small phone at 200 % (TalkBack reads the label above).
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: MapCredit.maxTextScale),
            style: AppTextStyles.caption.copyWith(color: AppColors.ink),
          ),
        ),
      ),
    );
  }

  static Future<void> _open() =>
      launchUrl(MapTiles.copyright, mode: LaunchMode.externalApplication);
}

class _MeDot extends StatelessWidget {
  const _MeDot();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'You are here',
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.white, width: 4),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
        ),
      ),
    );
  }
}

/// The clinic pins, grouped when closer than 48 dp (M1). The groups are
/// worked out again a moment after the zoom stops changing (debounced).
class _PinLayer extends StatefulWidget {
  const _PinLayer({
    required this.hits,
    required this.onOpen,
    required this.padding,
  });

  final List<ClinicHit> hits;
  final ValueChanged<Clinic> onOpen;
  final EdgeInsets padding;

  @override
  State<_PinLayer> createState() => _PinLayerState();
}

class _PinLayerState extends State<_PinLayer> {
  static const Duration _debounce = Duration(milliseconds: 150);

  double? _zoom;
  Timer? _timer;
  List<PinGroup>? _groups;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final double zoom = MapCamera.of(context).zoom;
    if (_zoom == null) {
      _zoom = zoom;
    } else if (zoom != _zoom) {
      _timer?.cancel();
      _timer = Timer(_debounce, () {
        if (!mounted) return;
        setState(() {
          _zoom = MapCamera.of(context).zoom;
          _groups = null;
        });
      });
    }
  }

  @override
  void didUpdateWidget(_PinLayer old) {
    super.didUpdateWidget(old);
    if (!identical(old.hits, widget.hits)) _groups = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Zooms in until the group's clinics fit (at least one step closer).
  /// Zooms in on a group: far enough that its pins split (at least one
  /// step), no further than needed to keep them all in the visible band,
  /// with the group's middle in the middle of that band.
  void _zoomTo(PinGroup g) {
    final MapController map = MapController.of(context);
    final MapCamera camera = MapCamera.of(context);
    final double zoom = groupZoom(
      g,
      zoom: camera.zoom,
      view: camera.nonRotatedSize,
      padding: widget.padding,
    );
    map.fitCamera(ClinicMap.focus(g.centre, zoom, widget.padding));
  }

  @override
  Widget build(BuildContext context) {
    final List<PinGroup> groups = _groups ??= groupPins(
      widget.hits,
      _zoom ?? ClinicMap.zoom,
    );
    return MarkerLayer(
      markers: [
        for (final PinGroup g in groups)
          Marker(
            point: g.centre,
            width: AppSpacing.minTouchTarget,
            height: AppSpacing.minTouchTarget,
            child: g.single
                ? _Tap(
                    label: _pinLabel(g.hits.first.clinic),
                    onTap: () => widget.onOpen(g.hits.first.clinic),
                    child: ClinicPin(kind: g.hits.first.clinic.kind),
                  )
                : _Tap(
                    label: '${g.hits.length} clinics, tap to zoom in',
                    onTap: () => _zoomTo(g),
                    child: ClusterPin(count: g.hits.length),
                  ),
          ),
      ],
    );
  }

  static String _pinLabel(Clinic c) => [
    c.name,
    if (c.kind == ClinicKind.petshop) 'pet shop',
    if (c.open247) 'open 24/7',
  ].join(', ');
}

/// A 48 dp tap area around a pin.
class _Tap extends StatelessWidget {
  const _Tap({required this.label, required this.onTap, required this.child});

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Center(child: child),
      ),
    );
  }
}
