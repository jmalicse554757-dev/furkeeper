import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';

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

/// The vet map: OSM tiles, the centre dot and one marker per clinic.
/// 24/7 = ink "24/7" bubble; vet = teal dot; pet shop = coral dot.
class ClinicMap extends StatelessWidget {
  const ClinicMap({
    super.key,
    required this.controller,
    required this.lat,
    required this.lng,
    required this.showMe,
    required this.hits,
    required this.onOpen,
  });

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
          initialCenter: LatLng(lat, lng),
          initialZoom: 14,
          minZoom: 5,
          maxZoom: 18,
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
          MarkerLayer(
            markers: [
              if (showMe)
                Marker(
                  point: LatLng(lat, lng),
                  width: 28,
                  height: 28,
                  child: const _MeDot(),
                ),
              for (final ClinicHit h in hits)
                Marker(
                  point: LatLng(h.clinic.lat, h.clinic.lng),
                  width: h.clinic.open247 ? 56 : 36,
                  height: h.clinic.open247 ? 56 : 36,
                  child: _ClinicMarker(
                    clinic: h.clinic,
                    onTap: () => onOpen(h.clinic),
                  ),
                ),
            ],
          ),
          RichAttributionWidget(
            alignment: AttributionAlignment.bottomLeft,
            showFlutterMapAttribution: false,
            attributions: [
              TextSourceAttribution(
                MapTiles.credit,
                onTap: () => launchUrl(
                  MapTiles.copyright,
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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

class _ClinicMarker extends StatelessWidget {
  const _ClinicMarker({required this.clinic, required this.onTap});

  final Clinic clinic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool shop = clinic.kind == ClinicKind.petshop;
    return Semantics(
      button: true,
      label: clinic.open247 ? '${clinic.name}, open 24/7' : clinic.name,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: clinic.open247
            ? Container(
                decoration: const BoxDecoration(
                  color: AppColors.ink,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0x33000000), blurRadius: 8),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  '24/7',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            : Container(
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0x33000000), blurRadius: 6),
                  ],
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: shop ? AppColors.coral : AppColors.teal700,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
      ),
    );
  }
}
