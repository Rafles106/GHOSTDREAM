import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import '../models/ride_model.dart';
import 'tarif_service.dart';

class CampusLocation {
  final String id;
  final String name;
  final String category;
  final String description;
  final String distance;
  final double fare;
  final bool isPopular;

  const CampusLocation({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    this.distance = '500 m',
    this.fare = 1250.0,
    this.isPopular = false,
  });
}

class DriverEtaEstimate {
  final int minutes;
  final double distanceMeters;
  final String formattedText;
  final String arrivalClock;

  const DriverEtaEstimate({
    required this.minutes,
    required this.distanceMeters,
    required this.formattedText,
    required this.arrivalClock,
  });
}

class RideService {
  static const Distance _distanceCalc = Distance();

  /// Area kampus Polinela
  static bool _isInsidePolinela(LatLng p) {
    return p.latitude >= -5.35910 &&
        p.latitude <= -5.35050 &&
        p.longitude >= 105.22680 &&
        p.longitude <= 105.23650;
  }

  /// Daftar spot populer di lingkungan Kampus Politeknik Negeri Lampung (Polinela)
  static final List<CampusLocation> campusSpots = [
    const CampusLocation(
      id: 'LOC-01',
      name: 'Gedung Kuliah Bersama (GKB)',
      category: 'Perkuliahan',
      description: '450 m dari posisi Anda • Parkiran Timur GKB',
      distance: '450 m',
      fare: 1250.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-02',
      name: 'Gedung Ki Hajar Dewantara',
      category: 'Gedung Kuliah & Lab',
      description: '620 m dari posisi Anda • Lobby Gedung',
      distance: '620 m',
      fare: 1750.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-03',
      name: 'GSD Polineks',
      category: 'Fasilitas Mahasiswa',
      description: '300 m dari posisi Anda • Pintu Masuk Hall',
      distance: '300 m',
      fare: 750.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-04',
      name: 'Kantin Perikanan',
      category: 'Kuliner & Istirahat',
      description: '850 m dari posisi Anda • Pangkalan Ojek Kantin',
      distance: '850 m',
      fare: 2250.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-05',
      name: 'Gerbang Depan',
      category: 'Pintu Masuk Utama',
      description: '1.2 km dari posisi Anda • Pos Satpam Utama',
      distance: '1.2 km',
      fare: 3000.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-06',
      name: 'Gedung GFS',
      category: 'Gedung Administrasi',
      description: 'Depan lobby utama • Tersedia ruang tunggu berteduh',
      distance: '150 m',
      fare: 500.0,
      isPopular: true,
    ),
    const CampusLocation(
      id: 'LOC-07',
      name: 'Gerbang Samping',
      category: 'Akses Kampus',
      description: 'Pintu keluar arah kos mahasiswa',
      distance: '350 m',
      fare: 1000.0,
      isPopular: false,
    ),
    const CampusLocation(
      id: 'LOC-08',
      name: 'Kantin Pusat Polineks',
      category: 'Pusat Kuliner',
      description: 'Area pujasera & stand makanan mahasiswa',
      distance: '500 m',
      fare: 1250.0,
      isPopular: false,
    ),
    const CampusLocation(
      id: 'LOC-09',
      name: 'Lobby Gedung Rektorat',
      category: 'Layanan Rektorat',
      description: 'Pusat birokrasi & akademik kampus',
      distance: '700 m',
      fare: 1750.0,
      isPopular: false,
    ),
  ];

  /// Backward compatibility for existing references
  static List<CampusLocation> get polinelaSpotList => campusSpots;

  /// Pesanan Berlangsung (Active Order) - Dikosongkan untuk koneksi database
  static final RideOrder? activeOrder = null;

  /// Riwayat Selesai (Completed Orders) - Dikosongkan untuk koneksi database
  static final List<RideOrder> completedOrders = [];

  /// Riwayat Dibatalkan (Cancelled Orders) - Dikosongkan untuk koneksi database
  static final List<RideOrder> cancelledOrders = [];

  static double calculateFare(
      String pickup,
      String destination, {
        double distanceMeters = 100.0,
      }) {
    if (pickup == destination) return 0.0;
    return TarifService.hitungEstimasiBiaya(distanceMeters).toDouble();
  }

  /// Menghitung Estimasi Waktu Tiba (ETA) driver ke titik jemput atau tujuan
  static DriverEtaEstimate calculateEta({
    required LatLng currentCoord,
    required LatLng targetCoord,
    double campusSpeedKmh = 20.0,
    int bufferMinutes = 1,
    DateTime? now,
  }) {
    final baseTime = now ?? DateTime.now();
    final directMeters =
    _distanceCalc.as(LengthUnit.Meter, currentCoord, targetCoord);

    if (directMeters < 5) {
      final arrival = baseTime.add(const Duration(minutes: 1));
      return DriverEtaEstimate(
        minutes: 1,
        distanceMeters: directMeters,
        formattedText: 'Kurang dari 1 menit',
        arrivalClock:
        '${arrival.hour.toString().padLeft(2, '0')}.${arrival.minute.toString().padLeft(2, '0')}',
      );
    }

    final factor =
    _isInsidePolinela(currentCoord) && _isInsidePolinela(targetCoord)
        ? 1.35
        : 1.30;
    final effectiveMeters = max(10.0, directMeters * factor);
    final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
    final rawMinutes = effectiveMeters / metersPerMinute;
    final totalMinutes = (rawMinutes.round() + bufferMinutes).clamp(1, 180);
    final arrival = baseTime.add(Duration(minutes: totalMinutes));

    return DriverEtaEstimate(
      minutes: totalMinutes,
      distanceMeters: effectiveMeters,
      formattedText:
      totalMinutes <= 1 ? 'Kurang dari 1 menit' : '~$totalMinutes menit',
      arrivalClock:
      '${arrival.hour.toString().padLeft(2, '0')}.${arrival.minute.toString().padLeft(2, '0')}',
    );
  }

  /// Mengirim posisi driver terkini + ETA ke dokumen order di Firestore
  static Future<DriverEtaEstimate> updateDriverLocationAndEta({
    required String orderId,
    required LatLng driverCoord,
    required LatLng targetCoord,
    FirebaseFirestore? firestore,
  }) async {
    final eta = calculateEta(
      currentCoord: driverCoord,
      targetCoord: targetCoord,
    );

    final db = firestore ?? FirebaseFirestore.instance;
    await db.collection('orders').doc(orderId).set({
      'driverCurrentLat': driverCoord.latitude,
      'driverCurrentLng': driverCoord.longitude,
      'etaMinutes': eta.minutes,
      'etaFormatted': eta.formattedText,
      'etaArrivalClock': eta.arrivalClock,
      'duration': eta.formattedText.replaceAll('~', ''),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return eta;
  }
}