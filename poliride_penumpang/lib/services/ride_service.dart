import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../models/campus_spot_model.dart';
import '../models/ride_model.dart';
import 'notification_service.dart';
import 'routing_service.dart';

class RideService extends ChangeNotifier {
  static final RideService _instance = RideService._internal();
  factory RideService() => _instance;

  RideService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference get _ordersRef => _firestore.collection('orders');

  /// Koordinat Pusat Polinela
  static const LatLng polinelaCenter = LatLng(-5.3578, 105.2335);

  static const Distance _etaDistanceCalc = Distance();

  static bool _isInsidePolinelaEta(LatLng p) {
    return p.latitude >= -5.35910 &&
        p.latitude <= -5.35050 &&
        p.longitude >= 105.22680 &&
        p.longitude <= 105.23650;
  }

  /// Menghitung Estimasi Waktu Tiba (ETA) lokal yang sinkron dengan sisi driver
  static ({
  int minutes,
  double distanceMeters,
  String formattedText,
  String arrivalClock,
  }) calculateEta({
    required LatLng currentCoord,
    required LatLng targetCoord,
    double campusSpeedKmh = 20.0,
    int bufferMinutes = 1,
    DateTime? now,
  }) {
    final baseTime = now ?? DateTime.now();
    final directMeters =
    _etaDistanceCalc.as(LengthUnit.Meter, currentCoord, targetCoord);

    if (directMeters < 5) {
      final arrival = baseTime.add(const Duration(minutes: 1));
      return (
      minutes: 1,
      distanceMeters: directMeters,
      formattedText: 'Kurang dari 1 menit',
      arrivalClock:
      '${arrival.hour.toString().padLeft(2, '0')}.${arrival.minute.toString().padLeft(2, '0')}',
      );
    }

    final factor =
    _isInsidePolinelaEta(currentCoord) && _isInsidePolinelaEta(targetCoord)
        ? 1.35
        : 1.30;
    final effectiveMeters = max(10.0, directMeters * factor);
    final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
    final rawMinutes = effectiveMeters / metersPerMinute;
    final totalMinutes = (rawMinutes.round() + bufferMinutes).clamp(1, 180);
    final arrival = baseTime.add(Duration(minutes: totalMinutes));

    return (
    minutes: totalMinutes,
    distanceMeters: effectiveMeters,
    formattedText:
    totalMinutes <= 1 ? 'Kurang dari 1 menit' : '~$totalMinutes menit',
    arrivalClock:
    '${arrival.hour.toString().padLeft(2, '0')}.${arrival.minute.toString().padLeft(2, '0')}',
    );
  }

  /// Tarif Rp 250 per kelipatan 100 meter
  static double calculateFareFromMeters(double distanceMeters) {
    if (distanceMeters <= 0) return 250.0;
    const double stepMeters = 100.0;
    const double farePerStep = 250.0;
    final int steps = (distanceMeters / stepMeters).ceil();
    return (steps * farePerStep).toDouble();
  }

  /// Menghitung total panjang jalur (dalam meter) dari daftar titik rute
  static double calculateRouteMeters(List<LatLng> points) {
    if (points.length < 2) return 0.0;
    const distanceCalc = Distance();
    double total = 0.0;
    for (int i = 0; i < points.length - 1; i++) {
      total += distanceCalc.as(
        LengthUnit.Meter,
        points[i],
        points[i + 1],
      );
    }
    return total;
  }

  /// Daftar Spot Kampus Politeknik Negeri Lampung (Polinela)
  static final List<CampusSpot> campusSpots = [
    const CampusSpot(
      id: 'LOC-01',
      name: 'Gedung Kuliah Bersama (GKB)',
      category: 'Perkuliahan',
      description: 'Lobby & Parkiran Timur GKB • Pos Satpam',
      distance: '250 m',
      fare: 750.0,
      isPopular: true,
      coordinate: LatLng(-5.3582, 105.2341),
    ),
    const CampusSpot(
      id: 'LOC-02',
      name: 'SFS (Smart Food Security)',
      category: 'Gedung Administrasi & Kuliah',
      description: 'Depan lobby utama • Ruang tunggu berteduh',
      distance: '150 m',
      fare: 500.0,
      isPopular: true,
      coordinate: LatLng(-5.3570, 105.2330),
    ),
    const CampusSpot(
      id: 'LOC-03',
      name: 'Gedung Serba Guna (GSG)',
      category: 'Fasilitas & Acara',
      description: 'Lobby gedung serba guna • Pangkalan ojek aktif',
      distance: '300 m',
      fare: 750.0,
      isPopular: true,
      coordinate: LatLng(-5.3565, 105.2325),
    ),
    const CampusSpot(
      id: 'LOC-04',
      name: 'Kantin Perikanan / Pujasera',
      category: 'Kuliner Kampus',
      description: 'Samping stand jus • Area tunggu mahasiswa',
      distance: '450 m',
      fare: 1250.0,
      isPopular: true,
      coordinate: LatLng(-5.3595, 105.2350),
    ),
    const CampusSpot(
      id: 'LOC-05',
      name: 'Gerbang Utama (Jl. Soekarno Hatta)',
      category: 'Pintu Masuk Utama',
      description: 'Pos satpam gerbang depan kampus',
      distance: '900 m',
      fare: 2250.0,
      isPopular: true,
      coordinate: LatLng(-5.3550, 105.2315),
    ),
    const CampusSpot(
      id: 'LOC-06',
      name: 'Gerbang Samping (Kos Mahasiswa Barat)',
      category: 'Akses Kos',
      description: 'Pintu keluar arah gang kos mahasiswa Rajabasa',
      distance: '500 m',
      fare: 1250.0,
      isPopular: true,
      coordinate: LatLng(-5.3605, 105.2320),
    ),
    const CampusSpot(
      id: 'LOC-07',
      name: 'Jurusan Teknologi Informasi (Lab TI)',
      category: 'Gedung Jurusan',
      description: 'Lab TRPL & MI • Parkiran barat TI',
      distance: '350 m',
      fare: 1000.0,
      isPopular: true,
      coordinate: LatLng(-5.3575, 105.2355),
    ),
    const CampusSpot(
      id: 'LOC-08',
      name: 'Gedung Rektorat Polinela',
      category: 'Birokrasi & Layanan',
      description: 'Lobby Rektorat & Gedung Pengelola Kampus',
      distance: '400 m',
      fare: 1000.0,
      isPopular: false,
      coordinate: LatLng(-5.3560, 105.2338),
    ),
    const CampusSpot(
      id: 'LOC-09',
      name: 'Gedung Ki Hajar Dewantara',
      category: 'Gedung Kuliah & Lab',
      description: 'Lobby tengah lantai dasar',
      distance: '320 m',
      fare: 1000.0,
      isPopular: false,
      coordinate: LatLng(-5.3588, 105.2328),
    ),
  ];

  RideOrder? _activeOrder;
  RideOrder? get activeOrder => _activeOrder;

  EtaEstimate? _currentEta;
  EtaEstimate? get currentEta => _currentEta;

  final Set<String> _nearArrivalNotifiedOrders = <String>{};

  void _checkAndNotifyAcceptedOrder(String orderId, Map<String, dynamic> data) {
    final status = (data['status'] ?? '').toString().trim().toLowerCase();
    final driverId = (data['driverId'] ?? data['driverUid'] ?? '').toString().trim();
    final driverName = (data['driverName'] ?? '').toString().trim();

    if ((status == 'diterima' || status == 'accepted') &&
        (driverId.isNotEmpty || driverName.isNotEmpty)) {
      NotificationService().notifyOrderAcceptedByDriver(
        orderId: orderId,
        driverName: driverName.isNotEmpty ? driverName : 'Driver PoliRide',
      );
    }
  }

  /// Hitung & perbarui ETA untuk pesanan (menuju titik jemput atau tujuan)
  Future<EtaEstimate> refreshEtaForOrder({
    required String orderId,
    required LatLng currentCoord,
    required LatLng targetCoord,
    bool isHeadingToPickup = true,
  }) async {
    final eta = await RoutingService.estimateArrival(
      start: currentCoord,
      end: targetCoord,
    );

    _currentEta = eta;

    final notifKey = '${orderId}_${isHeadingToPickup ? 'pickup' : 'dropoff'}';
    if (isHeadingToPickup &&
        eta.minutes <= 1 &&
        !_nearArrivalNotifiedOrders.contains(notifKey)) {
      _nearArrivalNotifiedOrders.add(notifKey);
      NotificationService().notifyDriverAlmostArrived(etaMinutes: eta.minutes);
    }

    try {
      await _ordersRef.doc(orderId).set({
        'etaMinutes': eta.minutes,
        'etaFormatted': eta.formattedText,
        'etaArrivalClock': eta.formattedClock,
        'etaUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('DEBUG UPDATE ETA WARN: $e');
    }

    notifyListeners();
    return eta;
  }

  /// Stream real-time 1 dokumen order di koleksi `orders`
  Stream<DocumentSnapshot> watchOrder(String orderId) {
    return _ordersRef.doc(orderId).snapshots().map((snap) {
      final raw = snap.data();
      if (snap.exists && raw is Map<String, dynamic>) {
        _checkAndNotifyAcceptedOrder(snap.id, raw);
      }
      return snap;
    });
  }

  /// Stream daftar order milik penumpang saat ini
  /// (tanpa orderBy di query Firestore agar tidak mensyaratkan composite index)
  Stream<QuerySnapshot> watchMyOrders() {
    final uid = _auth.currentUser?.uid;
    final stream = (uid == null || uid.isEmpty)
        ? _ordersRef.limit(30).snapshots()
        : _ordersRef.where('passengerId', isEqualTo: uid).snapshots();

    return stream.map((snap) {
      for (final doc in snap.docs) {
        final raw = doc.data();
        if (raw is Map<String, dynamic>) {
          _checkAndNotifyAcceptedOrder(doc.id, raw);
        }
      }
      return snap;
    });
  }

  /// Memastikan ada sesi FirebaseAuth (anonim jika belum login) agar Firestore rules lolos
  Future<User?> _ensureAuthUser() async {
    User? user = _auth.currentUser;
    if (user != null) return user;
    try {
      final cred = await _auth.signInAnonymously();
      return cred.user;
    } catch (e) {
      debugPrint('DEBUG ANONYMOUS SIGN-IN WARN: $e');
      return _auth.currentUser;
    }
  }

  /// Buat Pesanan Baru ke Cloud Firestore (`orders`)
  Future<RideOrder> createOrder({
    required String pickup,
    required LatLng pickupCoord,
    required String destination,
    required LatLng destinationCoord,
    required RideType type,
    required String paymentMethod,
    String? pickupNote,
    double? distanceMeters,
    double? customFare,
    List<LatLng>? routePoints,
  }) async {
    final double routeMeters =
    (routePoints != null && routePoints.length >= 2)
        ? calculateRouteMeters(routePoints)
        : 0.0;

    final double resolvedMeters = (distanceMeters != null && distanceMeters > 0)
        ? distanceMeters
        : (routeMeters > 0
        ? routeMeters
        : _calculateDistanceKm(pickupCoord, destinationCoord) * 1000.0);

    final double distanceKm =
    double.parse(max(0.1, resolvedMeters / 1000.0).toStringAsFixed(2));

    final double fare = (customFare != null && customFare > 0)
        ? customFare
        : calculateFareFromMeters(resolvedMeters);

    final etaEstimate = await RoutingService.estimateArrival(
      start: pickupCoord,
      end: destinationCoord,
    );
    final int durationMin = etaEstimate.minutes;
    _currentEta = etaEstimate;

    final user = await _ensureAuthUser();

    final docRef = _ordersRef.doc();
    final orderId = docRef.id;

    debugPrint('DEBUG CREATE ORDER START: $orderId | uid=${user?.uid}');

    try {
      String passengerName = user?.displayName ?? 'Penumpang';
      String passengerPhone = user?.phoneNumber ?? '';

      if (user != null) {
        try {
          final passengerDoc =
          await _firestore.collection('passengers').doc(user.uid).get();
          if (passengerDoc.exists) {
            final rawData = passengerDoc.data();
            if (rawData is Map<String, dynamic>) {
              passengerName = (rawData['name'] ?? passengerName).toString();
              passengerPhone = (rawData['phone'] ?? passengerPhone).toString();
            }
          }
        } catch (e) {
          debugPrint('DEBUG READ PASSENGER DOC WARN: $e');
        }
      }

      final orderData = <String, dynamic>{
        'id': orderId,
        'passengerId': user?.uid,
        'passengerName': passengerName,
        'passengerPhone': passengerPhone,
        'driverId': null,
        'driverName': null,
        'driverPhone': null,
        'vehicleInfo': null,
        'plateNumber': null,
        'driverRating': null,
        'driverTrips': null,
        'driverCurrentLat': null,
        'driverCurrentLng': null,
        'type': type.name,
        'title': 'Perjalanan PoliRide',
        'pickup': pickup,
        'pickupLat': pickupCoord.latitude,
        'pickupLng': pickupCoord.longitude,
        'destination': destination,
        'destinationLat': destinationCoord.latitude,
        'destinationLng': destinationCoord.longitude,
        'fare': fare,
        'distance': '$distanceKm km',
        'distanceMeters': resolvedMeters,
        'duration': '$durationMin menit',
        'etaMinutes': etaEstimate.minutes,
        'etaFormatted': etaEstimate.formattedText,
        'etaArrivalClock': etaEstimate.formattedClock,
        'paymentMethod': paymentMethod,
        'pickupNote': pickupNote,
        'status': 'menunggu',
        'cancellationReason': null,
        'ratingGiven': null,
        'review': null,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await docRef.set(orderData);
      debugPrint('DEBUG CREATE ORDER SUCCESS: $orderId');

      final newOrder = RideOrder(
        id: orderId,
        type: type,
        title: 'Perjalanan PoliRide',
        pickup: pickup,
        pickupCoord: pickupCoord,
        destination: destination,
        destinationCoord: destinationCoord,
        dateTime: 'Baru saja',
        fare: fare,
        status: RideStatus.menujuJemput,
        paymentMethod: paymentMethod,
        pickupNote: pickupNote,
        distance: '$distanceKm km',
        duration: '$durationMin menit',
      );

      _activeOrder = newOrder;
      notifyListeners();
      return newOrder;
    } catch (e, stack) {
      debugPrint('DEBUG CREATE ORDER ERROR: $e');
      debugPrint('$stack');
      rethrow;
    }
  }

  /// Update posisi driver di dokumen order Firestore & hitung ulang ETA
  Future<void> updateDriverPosition(
      String orderId,
      LatLng newPosition, {
        LatLng? targetCoord,
        bool isHeadingToPickup = true,
      }) async {
    await _ordersRef.doc(orderId).set({
      'driverCurrentLat': newPosition.latitude,
      'driverCurrentLng': newPosition.longitude,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (targetCoord != null) {
      await refreshEtaForOrder(
        orderId: orderId,
        currentCoord: newPosition,
        targetCoord: targetCoord,
        isHeadingToPickup: isHeadingToPickup,
      );
    }
  }

  /// Ubah status pesanan di Firestore
  Future<void> setOrderStatus(String orderId, String newStatus) async {
    await _ordersRef.doc(orderId).set({
      'status': newStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    notifyListeners();
  }

  /// Selesaikan Pesanan di Firestore
  Future<void> completeActiveOrder({
    required String orderId,
    double rating = 5.0,
    String? review,
  }) async {
    await _ordersRef.doc(orderId).set({
      'status': 'selesai',
      'ratingGiven': rating,
      'review': review ?? 'Sangat memuaskan, ramah dan cepat!',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (_activeOrder?.id == orderId) {
      _activeOrder = null;
      _currentEta = null;
    }
    notifyListeners();
  }

  /// Batalkan Pesanan di Firestore
  Future<void> cancelActiveOrder({
    required String orderId,
    required String reason,
  }) async {
    await _ordersRef.doc(orderId).set({
      'status': 'dibatalkan',
      'cancellationReason': reason,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (_activeOrder?.id == orderId) {
      _activeOrder = null;
      _currentEta = null;
    }
    notifyListeners();
  }

  /// Hitung jarak dalam km (Haversine)
  double _calculateDistanceKm(LatLng p1, LatLng p2) {
    const p = 0.017453292519943295;
    final a = 0.5 -
        cos((p2.latitude - p1.latitude) * p) / 2 +
        cos(p1.latitude * p) *
            cos(p2.latitude * p) *
            (1 - cos((p2.longitude - p1.longitude) * p)) /
            2;
    final d = 12742.0 * asin(min(1.0, sqrt(a)));
    return d;
  }
}