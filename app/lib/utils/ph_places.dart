/// A place to centre the vet map on when location is off (M6, Decisions
/// Nov 16): bundled in the app, no geocoding API, never Nominatim.
/// Coordinates are approximate centres (enough for a ≤ 4.8 / 10 km search).
class PhPlace {
  const PhPlace(this.name, this.region, this.lat, this.lng);

  final String name;

  /// Shown under the name ("Davao City", "Mindanao", "Metro Manila"...).
  final String region;
  final double lat;
  final double lng;

  /// "Talomo, Davao City".
  String get label => '$name, $region';
}

/// Davao City first (its districts), then cities across the Philippines.
const List<PhPlace> phPlaces = [
  // Davao City districts.
  PhPlace('Poblacion (downtown)', 'Davao City', 7.0731, 125.6128),
  PhPlace('Agdao', 'Davao City', 7.0870, 125.6220),
  PhPlace('Buhangin', 'Davao City', 7.1100, 125.6100),
  PhPlace('Talomo', 'Davao City', 7.0450, 125.5750),
  PhPlace('Toril', 'Davao City', 7.0170, 125.4980),
  PhPlace('Tugbok', 'Davao City', 7.0870, 125.5300),
  PhPlace('Bunawan', 'Davao City', 7.2300, 125.6400),
  PhPlace('Calinan', 'Davao City', 7.1900, 125.4550),
  PhPlace('Baguio District', 'Davao City', 7.1700, 125.4000),
  PhPlace('Paquibato', 'Davao City', 7.3200, 125.4700),
  PhPlace('Marilog', 'Davao City', 7.4800, 125.2600),
  // Mindanao.
  PhPlace('Island Garden City of Samal', 'Davao del Norte', 7.0730, 125.7090),
  PhPlace('Panabo', 'Davao del Norte', 7.3080, 125.6840),
  PhPlace('Tagum', 'Davao del Norte', 7.4478, 125.8078),
  PhPlace('Digos', 'Davao del Sur', 6.7497, 125.3572),
  PhPlace('Mati', 'Davao Oriental', 6.9550, 126.2170),
  PhPlace('General Santos', 'South Cotabato', 6.1164, 125.1716),
  PhPlace('Koronadal', 'South Cotabato', 6.5031, 124.8469),
  PhPlace('Kidapawan', 'Cotabato', 7.0083, 125.0894),
  PhPlace('Cotabato City', 'Mindanao', 7.2236, 124.2464),
  PhPlace('Cagayan de Oro', 'Misamis Oriental', 8.4542, 124.6319),
  PhPlace('Iligan', 'Lanao del Norte', 8.2280, 124.2452),
  PhPlace('Malaybalay', 'Bukidnon', 8.1575, 125.1278),
  PhPlace('Valencia', 'Bukidnon', 7.9064, 125.0942),
  PhPlace('Butuan', 'Agusan del Norte', 8.9475, 125.5406),
  PhPlace('Surigao City', 'Surigao del Norte', 9.7840, 125.4880),
  PhPlace('Zamboanga City', 'Mindanao', 6.9214, 122.0790),
  PhPlace('Pagadian', 'Zamboanga del Sur', 7.8257, 123.4370),
  PhPlace('Dipolog', 'Zamboanga del Norte', 8.5883, 123.3409),
  // Visayas.
  PhPlace('Cebu City', 'Cebu', 10.3157, 123.8854),
  PhPlace('Mandaue', 'Cebu', 10.3236, 123.9223),
  PhPlace('Lapu-Lapu', 'Cebu', 10.3103, 123.9494),
  PhPlace('Tagbilaran', 'Bohol', 9.6500, 123.8500),
  PhPlace('Dumaguete', 'Negros Oriental', 9.3068, 123.3054),
  PhPlace('Bacolod', 'Negros Occidental', 10.6765, 122.9509),
  PhPlace('Iloilo City', 'Iloilo', 10.7202, 122.5621),
  PhPlace('Tacloban', 'Leyte', 11.2433, 125.0040),
  // Luzon.
  PhPlace('Manila', 'Metro Manila', 14.5995, 120.9842),
  PhPlace('Quezon City', 'Metro Manila', 14.6760, 121.0437),
  PhPlace('Makati', 'Metro Manila', 14.5547, 121.0244),
  PhPlace('Pasig', 'Metro Manila', 14.5764, 121.0851),
  PhPlace('Taguig', 'Metro Manila', 14.5176, 121.0509),
  PhPlace('Marikina', 'Metro Manila', 14.6507, 121.1029),
  PhPlace('Caloocan', 'Metro Manila', 14.6507, 120.9673),
  PhPlace('Parañaque', 'Metro Manila', 14.4793, 121.0198),
  PhPlace('Las Piñas', 'Metro Manila', 14.4445, 120.9939),
  PhPlace('Muntinlupa', 'Metro Manila', 14.4081, 121.0415),
  PhPlace('Antipolo', 'Rizal', 14.5860, 121.1761),
  PhPlace('Bacoor', 'Cavite', 14.4590, 120.9290),
  PhPlace('Imus', 'Cavite', 14.4297, 120.9367),
  PhPlace('Dasmariñas', 'Cavite', 14.3294, 120.9367),
  PhPlace('Calamba', 'Laguna', 14.2117, 121.1653),
  PhPlace('Batangas City', 'Batangas', 13.7565, 121.0583),
  PhPlace('Lipa', 'Batangas', 13.9411, 121.1622),
  PhPlace('Lucena', 'Quezon', 13.9373, 121.6170),
  PhPlace('Angeles', 'Pampanga', 15.1450, 120.5887),
  PhPlace('San Fernando', 'Pampanga', 15.0286, 120.6898),
  PhPlace('Olongapo', 'Zambales', 14.8292, 120.2828),
  PhPlace('Tarlac City', 'Tarlac', 15.4802, 120.5979),
  PhPlace('Cabanatuan', 'Nueva Ecija', 15.4868, 120.9670),
  PhPlace('Dagupan', 'Pangasinan', 16.0433, 120.3333),
  PhPlace('Baguio City', 'Benguet', 16.4023, 120.5960),
  PhPlace('Laoag', 'Ilocos Norte', 18.1977, 120.5936),
  PhPlace('Tuguegarao', 'Cagayan', 17.6131, 121.7270),
  PhPlace('Naga', 'Camarines Sur', 13.6218, 123.1948),
  PhPlace('Legazpi', 'Albay', 13.1391, 123.7438),
  PhPlace('Puerto Princesa', 'Palawan', 9.7392, 118.7353),
];

/// The map's starting point before any location: downtown Davao City.
const PhPlace defaultPlace = PhPlace(
  'Poblacion (downtown)',
  'Davao City',
  7.0731,
  125.6128,
);

/// Places whose name or region contains [query] (any case), Davao first.
List<PhPlace> searchPlaces(String query) {
  final String q = query.trim().toLowerCase();
  if (q.isEmpty) return phPlaces;
  return [
    for (final PhPlace p in phPlaces)
      if (p.name.toLowerCase().contains(q) ||
          p.region.toLowerCase().contains(q))
        p,
  ];
}
