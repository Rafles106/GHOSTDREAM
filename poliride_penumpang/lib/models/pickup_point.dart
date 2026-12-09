import 'dart:math' as math;

class CampusLocation {
  final String name;
  final double lat;
  final double lng;

  const CampusLocation({
    required this.name,
    required this.lat,
    required this.lng,
  });

  String get coordinatesLabel =>
      '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'lat': lat,
      'lng': lng,
    };
  }

  /// Menghitung jarak garis lurus (Haversine) ke koordinat tertentu dalam meter.
  double distanceInMetersTo(double targetLat, double targetLng) {
    const earthRadiusMeters = 6371000.0;
    final dLat = _degToRad(targetLat - lat);
    final dLng = _degToRad(targetLng - lng);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat)) *
            math.cos(_degToRad(targetLat)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}

const List<CampusLocation> kPolinelaLocations = [
  CampusLocation(name: 'GERBANG SAMPING', lat: -5.358223596252575, lng: 105.23624718315571),
  CampusLocation(name: 'LAB. PERJALANAN WISATA', lat: -5.3581664286511375, lng: 105.23581676299919),
  CampusLocation(name: 'PEMANCINGAN', lat: -5.35808051968387, lng: 105.23518562515304),
  CampusLocation(name: 'PATI SERI', lat: -5.357901992161431, lng: 105.23445737525837),
  CampusLocation(name: 'FOTOCOPY', lat: -5.357908668386335, lng: 105.23434136971838),
  CampusLocation(name: 'UKM BIDANG SENI', lat: -5.357919350345999, lng: 105.2342521862704),
  CampusLocation(name: 'KANTIN SUDIYO', lat: -5.357914676988665, lng: 105.23411740527007),
  CampusLocation(name: 'GEDUNG DOSEN', lat: -5.357902659781907, lng: 105.23389411136463),
  CampusLocation(name: 'MASJID AL-BANNA', lat: -5.357870355598364, lng: 105.23355662745291),
  CampusLocation(name: 'POLIHIDRO FARM', lat: -5.358187416069405, lng: 105.23401945745378),
  CampusLocation(name: 'GEDUNG KHD', lat: -5.358335095581448, lng: 105.23363652376554),
  CampusLocation(name: 'GEDUNG SMART FOOD SECURITY (SFS)', lat: -5.354629927846315, lng: 105.22892616497201),
  CampusLocation(name: 'GEDUNG AKADEMIK', lat: -5.358884304273132, lng: 105.23305182368179),
  CampusLocation(name: 'GEDUNG CB', lat: -5.358422442657888, lng: 105.23351747886583),
  CampusLocation(name: 'LAB PRODUKSI TANAMAN PERKEBUNAN', lat: -5.358417684389706, lng: 105.23352584238371),
  CampusLocation(name: 'MASJID AL-BANNA AKHWAT', lat: -5.357231960957643, lng: 105.23282150489077),
  CampusLocation(name: 'GEDUNG GSG', lat: -5.356945239219037, lng: 105.23251487747646),
  CampusLocation(name: 'GEDUNG SAKURA', lat: -5.3564884274851785, lng: 105.23234460985559),
  CampusLocation(name: 'LAB ANALISIS', lat: -5.356035335944275, lng: 105.23191888930901),
  CampusLocation(name: 'GEDUNG SEROJA', lat: -5.355934361414063, lng: 105.23172948395973),
  CampusLocation(name: 'GEDUNG PPA', lat: -5.356181481323732, lng: 105.23141380317298),
  CampusLocation(name: 'GEDUNG H', lat: -5.356694212717434, lng: 105.23255511061087),
  CampusLocation(name: 'GEDUNG PERIKANAN', lat: -5.357363128003322, lng: 105.23210102562126),
  CampusLocation(name: 'GEDUNG QB', lat: -5.3573655365030355, lng: 105.23207376565003),
  CampusLocation(name: 'GEDUNG LAB A PEMBENIHAN IKAN', lat: -5.35735396255232, lng: 105.23163268547594),
  CampusLocation(name: 'LAB KESEHATAN DAN LINGKUNGAN PERIKANAN', lat: -5.357670164995646, lng: 105.2310248962256),
  CampusLocation(name: 'LAB MEKANISASI PERTANIAN', lat: -5.3576564065818735, lng: 105.23105473117721),
  CampusLocation(name: 'LAHAN PEMBIBITAN', lat: -5.356748727639922, lng: 105.23085337102563),
  CampusLocation(name: 'TEKNOLOGI PERBENIHAN STEFA', lat: -5.356453612934253, lng: 105.2294791997642),
  CampusLocation(name: 'GEDUNG PILOT PLANT AGROINDUSTRI', lat: -5.356307407491903, lng: 105.22886568744003),
  CampusLocation(name: 'LAB TRKI', lat: -5.35603110250002, lng: 105.22880915596421),
  CampusLocation(name: 'LAB TRE', lat: -5.355784798832764, lng: 105.2287915270597),
  CampusLocation(name: 'LAHAN TPTH', lat: -5.356780751226952, lng: 105.23072296275862),
  CampusLocation(name: 'GEDUNG GKB', lat: -5.355062478801173, lng: 105.22923949817176),
  CampusLocation(name: 'KANTIN GKB', lat: -5.355495007606113, lng: 105.2287280036061),
  CampusLocation(name: 'EMBUNG', lat: -5.354441603152821, lng: 105.22926709438437),
  CampusLocation(name: 'PURA PURA KAFE', lat: -5.3537279813418035, lng: 105.22889600478425),
  CampusLocation(name: 'POLINELA ORGANIC FARM (POF)', lat: -5.35303520692937, lng: 105.22893998625165),
  CampusLocation(name: 'KANDANG PETERNAKAN', lat: -5.353125031855636, lng: 105.2289862231796),
  CampusLocation(name: 'KANTOR BELAKANG', lat: -5.35118581244122, lng: 105.22760436235144),
  CampusLocation(name: 'PENANGKARAN SAWIT', lat: -5.351850915570422, lng: 105.22859802402175),
  CampusLocation(name: 'LAB OTOMOTIF', lat: -5.356991447204609, lng: 105.23115857916243),
  CampusLocation(name: 'GERBANG DEPAN', lat: -5.359194506823326, lng: 105.23332278990448),
  CampusLocation(name: 'GERBANG BELAKANG', lat: -5.350732357661432, lng: 105.22727798214751),
];

List<CampusLocation> searchPolinelaLocations(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return kPolinelaLocations;
  return kPolinelaLocations
      .where((loc) => loc.name.toLowerCase().contains(q))
      .toList();
}

CampusLocation findNearestPolinelaLocation(double lat, double lng) {
  CampusLocation nearest = kPolinelaLocations.first;
  double minDistance = nearest.distanceInMetersTo(lat, lng);

  for (final loc in kPolinelaLocations.skip(1)) {
    final dist = loc.distanceInMetersTo(lat, lng);
    if (dist < minDistance) {
      minDistance = dist;
      nearest = loc;
    }
  }
  return nearest;
}