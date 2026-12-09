import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/ride_model.dart';
import '../services/ride_service.dart';
import '../services/routing_service.dart';
import '../widgets/osm_map_widget.dart';
import '../widgets/rating_dialog.dart';
import 'chat_screen.dart';

class DetailAktivitasScreen extends StatefulWidget {
  final RideOrder order;

  const DetailAktivitasScreen({super.key, required this.order});

  @override
  State<DetailAktivitasScreen> createState() => _DetailAktivitasScreenState();
}

class _DetailAktivitasScreenState extends State<DetailAktivitasScreen> {
  final RideService _rideService = RideService();
  late RideOrder _currentOrder;
  String _firestoreStatus = 'menunggu';
  bool _hasDriverIdFromDoc = false;
  bool _hasShownCompletedRating = false;
  bool _hasShownDriverCancelledDialog = false;
  bool _isSendingSos = false;

  String? _firestoreEtaFormatted;
  String? _firestoreEtaClock;
  double? _firestoreDistanceMeters;

  List<LatLng> _roadRoutePoints = [];
  String? _lastRouteKey;

  String? _listeningDriverId;
  double? _liveDriverRating;
  int? _liveDriverTrips;
  StreamSubscription<DocumentSnapshot>? _driverSub;

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
    _firestoreStatus = widget.order.status.name;

    PassengerChatWatcher.watchOrder(
      orderId: widget.order.id,
      driverName: widget.order.driverName.trim().isNotEmpty
          ? widget.order.driverName.trim()
          : 'Driver PoliRide',
    );
  }

  @override
  void dispose() {
    PassengerChatWatcher.stop();
    _driverSub?.cancel();
    super.dispose();
  }

  void _listenToDriverStats(String driverId) {
    if (driverId.isEmpty || driverId == _listeningDriverId) return;
    _listeningDriverId = driverId;
    _driverSub?.cancel();

    _driverSub = FirebaseFirestore.instance
        .collection('drivers')
        .doc(driverId)
        .snapshots()
        .listen((driverSnap) {
      if (!mounted || !driverSnap.exists) return;
      final raw = driverSnap.data();
      if (raw is! Map<String, dynamic>) return;

      final ratingNum = (raw['rating'] ?? raw['driverRating']) as num?;
      final tripsNum = (raw['completedOrdersCount'] ??
          raw['totalTrips'] ??
          raw['driverTrips']) as num?;

      setState(() {
        if (ratingNum != null) _liveDriverRating = ratingNum.toDouble();
        if (tripsNum != null) _liveDriverTrips = tripsNum.toInt();
      });
    });
  }

  RideStatus _parseStatus(String rawStatus) {
    switch (rawStatus.toLowerCase()) {
      case 'dalam_perjalanan':
      case 'dalamperjalanan':
      case 'berlangsung':
      case 'sedang_jalan':
        return RideStatus.dalamPerjalanan;
      case 'selesai':
        return RideStatus.selesai;
      case 'dibatalkan':
        return RideStatus.dibatalkan;
      case 'menuju_jemput':
      case 'menujujemput':
      case 'diterima':
      case 'di_lokasi':
      case 'tiba':
      case 'mencaridriver':
      case 'menunggu':
      default:
        return RideStatus.menujuJemput;
    }
  }

  List<LatLng> _parseRoutePointsFromDoc(Map<String, dynamic>? data) {
    final rawRoute = data?['routePoints'];
    if (rawRoute is! List) return const [];
    final points = <LatLng>[];
    for (final item in rawRoute) {
      if (item is Map) {
        final lat = (item['lat'] as num?)?.toDouble();
        final lng = (item['lng'] as num?)?.toDouble();
        if (lat != null && lng != null && lat != 0 && lng != 0) {
          points.add(LatLng(lat, lng));
        }
      }
    }
    return points;
  }

  Future<void> _fetchRouteViaService(LatLng start, LatLng end) async {
    final key =
        '${start.latitude.toStringAsFixed(5)},${start.longitude.toStringAsFixed(5)}->'
        '${end.latitude.toStringAsFixed(5)},${end.longitude.toStringAsFixed(5)}';
    if (_lastRouteKey == key && _roadRoutePoints.isNotEmpty) return;
    _lastRouteKey = key;

    final result = await RoutingService.getRoadRoute(start, end);
    if (mounted && result.points.length >= 2) {
      setState(() => _roadRoutePoints = result.points);
    }
  }

  String _formatMeters(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  void _syncOrderFromDoc(Map<String, dynamic>? data) {
    if (data == null) return;

    final statusStr = (data['status'] ?? 'menunggu').toString().trim();
    _firestoreStatus = statusStr.isNotEmpty ? statusStr : 'menunggu';

    final rawEtaFormatted = (data['etaFormatted'] ?? '').toString().trim();
    final rawEtaClock = (data['etaArrivalClock'] ?? '').toString().trim();
    final rawDist = (data['distanceMeters'] ?? data['distance_meters']) as num?;
    _firestoreEtaFormatted = rawEtaFormatted.isNotEmpty ? rawEtaFormatted : null;
    _firestoreEtaClock = rawEtaClock.isNotEmpty ? rawEtaClock : null;
    _firestoreDistanceMeters =
    (rawDist != null && rawDist > 0) ? rawDist.toDouble() : null;

    final cancelledBy =
    (data['cancelledBy'] ?? '').toString().trim().toLowerCase();

    if (statusStr.toLowerCase() == 'dibatalkan' &&
        cancelledBy == 'driver' &&
        !_hasShownDriverCancelledDialog) {
      _hasShownDriverCancelledDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showDriverCancelledDialog();
        }
      });
    }

    final docDriverId = (data['driverId'] ??
        data['driver_id'] ??
        data['mitraId'] ??
        data['mitra_id'] ??
        '')
        .toString()
        .trim();
    _hasDriverIdFromDoc = docDriverId.isNotEmpty;

    if (docDriverId.isNotEmpty) {
      _listenToDriverStats(docDriverId);
    }

    final driverLat =
    (data['driverCurrentLat'] ?? data['driverLat'] ?? data['driver_lat'])
    as num?;
    final driverLng =
    (data['driverCurrentLng'] ?? data['driverLng'] ?? data['driver_lng'])
    as num?;
    final driverCoord = (driverLat != null && driverLng != null)
        ? LatLng(driverLat.toDouble(), driverLng.toDouble())
        : _currentOrder.driverCurrentCoord;

    final remoteDriverName = (data['driverName'] ??
        data['driver_name'] ??
        data['namaDriver'] ??
        data['nama_driver'] ??
        _currentOrder.driverName)
        .toString();

    final remoteVehicleInfo = (data['vehicleInfo'] ??
        data['vehicle_info'] ??
        data['kendaraan'] ??
        _currentOrder.vehicleInfo)
        .toString();

    final remotePlateNumber = (data['plateNumber'] ??
        data['plate_number'] ??
        data['platNomor'] ??
        data['plat_nomor'] ??
        _currentOrder.plateNumber)
        .toString();

    final remoteRating =
    (data['driverRating'] ?? data['driver_rating']) as num?;
    final remoteTrips = (data['driverTrips'] ?? data['driver_trips']) as num?;

    _currentOrder = _currentOrder.copyWith(
      driverName: remoteDriverName,
      driverPhone: (data['driverPhone'] ??
          data['driver_phone'] ??
          data['noHpDriver'] ??
          _currentOrder.driverPhone)
          ?.toString(),
      vehicleInfo: remoteVehicleInfo,
      plateNumber: remotePlateNumber,
      driverRating: _liveDriverRating ??
          remoteRating?.toDouble() ??
          _currentOrder.driverRating,
      driverTrips:
      _liveDriverTrips ?? remoteTrips?.toInt() ?? _currentOrder.driverTrips,
      driverCurrentCoord: driverCoord,
      status: _parseStatus(_firestoreStatus),
    );

    if (remoteDriverName.trim().isNotEmpty) {
      PassengerChatWatcher.watchOrder(
        orderId: _currentOrder.id,
        driverName: remoteDriverName.trim(),
      );
    }

    final fromFirestoreRoute = _parseRoutePointsFromDoc(data);
    if (fromFirestoreRoute.length >= 2) {
      _roadRoutePoints = fromFirestoreRoute;
    } else {
      final start = _currentOrder.pickupCoord;
      final end = _currentOrder.destinationCoord;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _fetchRouteViaService(start, end);
        }
      });
    }

    if (_currentOrder.status == RideStatus.selesai &&
        !_hasShownCompletedRating) {
      _hasShownCompletedRating = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showCompletedRatingDialog();
        }
      });
    }
  }

  String _resolveEtaDisplay({required bool isWaitingDriver}) {
    if (_currentOrder.status == RideStatus.selesai) {
      return 'Sudah tiba di tujuan';
    }
    if (_currentOrder.status == RideStatus.dibatalkan) {
      return '-';
    }

    if (!isWaitingDriver) {
      final isHeadingToPickup = _currentOrder.status == RideStatus.menujuJemput;
      final startCoord =
          _currentOrder.driverCurrentCoord ?? _currentOrder.pickupCoord;
      final targetCoord = isHeadingToPickup
          ? _currentOrder.pickupCoord
          : _currentOrder.destinationCoord;

      final eta = RideService.calculateEta(
        currentCoord: startCoord,
        targetCoord: targetCoord,
      );
      final distText = _formatMeters(eta.distanceMeters);
      return '${eta.formattedText} (${eta.arrivalClock}) • $distText';
    }

    if (_firestoreEtaFormatted != null && _firestoreEtaFormatted!.isNotEmpty) {
      final clockPart =
      (_firestoreEtaClock != null && _firestoreEtaClock!.isNotEmpty)
          ? ' ($_firestoreEtaClock)'
          : '';
      final distPart =
      (_firestoreDistanceMeters != null && _firestoreDistanceMeters! > 0)
          ? ' • ${_formatMeters(_firestoreDistanceMeters!)}'
          : '';
      return '$_firestoreEtaFormatted$clockPart$distPart';
    }

    if (_currentOrder.duration.trim().isNotEmpty) {
      return '~${_currentOrder.duration.trim()}';
    }
    return 'Menghitung...';
  }

  void _showDriverCancelledDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: const [
            Icon(Icons.cancel_rounded, color: Color(0xFFEF4444), size: 28),
            SizedBox(width: 10),
            Text(
              'Pesanan Dibatalkan',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'Mohon maaf, mitra driver telah membatalkan pesanan Anda.',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text(
              'Kembali ke Beranda',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  String? _normalizeWaDigits(String? rawPhone) {
    final digits = (rawPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (digits.startsWith('0')) {
      return '62${digits.substring(1)}';
    }
    if (digits.startsWith('8')) {
      return '62$digits';
    }
    return digits;
  }

  Future<String?> _resolveEmergencyWaNumber() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('passengers')
            .doc(uid)
            .get();
        final raw = doc.data();
        if (raw != null) {
          for (final key in const [
            'emergencyContactPhone',
            'emergencyPhone',
            'sosPhone',
            'kontakDaruratPhone',
            'kontakDaruratNoHp',
          ]) {
            final normalized = _normalizeWaDigits(raw[key]?.toString());
            if (normalized != null) return normalized;
          }
          final nested = raw['emergencyContact'] ?? raw['kontakDarurat'];
          if (nested is Map) {
            final normalized = _normalizeWaDigits(
              (nested['phone'] ?? nested['noHp'] ?? nested['number'])
                  ?.toString(),
            );
            if (normalized != null) return normalized;
          }
        }
      } catch (_) {}
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        'emergency_contact_phone',
        'emergencyPhone',
        'sos_phone',
        'kontak_darurat_phone',
      ]) {
        final normalized = _normalizeWaDigits(prefs.getString(key));
        if (normalized != null) return normalized;
      }
    } catch (_) {}

    return _normalizeWaDigits(_currentOrder.driverPhone);
  }

  Future<LatLng> _resolveCurrentSosLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (enabled) {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.whileInUse ||
            perm == LocationPermission.always) {
          final pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(const Duration(seconds: 4));
          return LatLng(pos.latitude, pos.longitude);
        }
      }
    } catch (_) {}

    return _currentOrder.driverCurrentCoord ?? _currentOrder.pickupCoord;
  }

  Future<void> _sendSosWhatsApp() async {
    if (_isSendingSos) return;
    setState(() => _isSendingSos = true);

    try {
      final waPhone = await _resolveEmergencyWaNumber();
      if (waPhone == null || waPhone.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Nomor Kontak Darurat SOS belum diatur di menu Akun.',
            ),
            backgroundColor: Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final sosCoord = await _resolveCurrentSosLocation();
      final latStr = sosCoord.latitude.toStringAsFixed(6);
      final lngStr = sosCoord.longitude.toStringAsFixed(6);
      final mapsUrl = 'https://www.google.com/maps?q=$latStr,$lngStr';

      final driverName = _currentOrder.driverName.trim().isNotEmpty
          ? _currentOrder.driverName.trim()
          : 'Belum ditetapkan';
      final driverPhone = (_currentOrder.driverPhone ?? '').trim().isNotEmpty
          ? _currentOrder.driverPhone!.trim()
          : '-';
      final vehicle = _currentOrder.vehicleInfo.trim().isNotEmpty
          ? _currentOrder.vehicleInfo.trim()
          : 'PoliRide';
      final plate = _currentOrder.plateNumber.trim().isNotEmpty
          ? _currentOrder.plateNumber.trim()
          : '-';

      final message = [
        '🚨 *SOS DARURAT POLIRIDE* 🚨',
        'ID Pesanan: ${_currentOrder.id}',
        '',
        '📍 *Lokasi Terkini:*',
        '$latStr, $lngStr',
        mapsUrl,
        'Jemput: ${_currentOrder.pickup}',
        'Tujuan: ${_currentOrder.destination}',
        '',
        '🛵 *Data Driver:*',
        'Nama: $driverName',
        'No. HP: $driverPhone',
        'Kendaraan: $vehicle',
        'Plat Nomor: $plate',
      ].join('\n');

      final waUri = Uri.parse(
        'https://wa.me/$waPhone?text=${Uri.encodeComponent(message)}',
      );

      final launched = await launchUrl(
        waUri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat membuka WhatsApp.'),
            backgroundColor: Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyiapkan SOS WhatsApp: $e'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSendingSos = false);
      }
    }
  }

  void _showCompletedRatingDialog() {
    final driverDisplay = _currentOrder.driverName.trim().isNotEmpty
        ? _currentOrder.driverName.trim()
        : 'Driver';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => RatingDialog(
        driverName: driverDisplay,
        onSubmit: (rating, review) async {
          await _rideService.completeActiveOrder(
            orderId: _currentOrder.id,
            rating: rating,
            review: review,
          );
          if (!mounted) return;
          if (Navigator.of(dialogContext).canPop()) {
            Navigator.of(dialogContext).pop();
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Terima kasih telah memberikan ulasan! Perjalanan selesai.',
              ),
              backgroundColor: Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.of(context).pop();
        },
      ),
    );
  }

  void _cancelRide() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Batalkan Pesanan?'),
        content: const Text(
          'Apakah Anda yakin ingin membatalkan perjalanan ini?',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tidak, Lanjutkan'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await _rideService.cancelActiveOrder(
                orderId: _currentOrder.id,
                reason: 'Dibatalkan oleh penumpang',
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Pesanan berhasil dibatalkan.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
              Navigator.of(context).pop();
            },
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _rideService.watchOrder(_currentOrder.id),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Perjalanan')),
            body: Center(
              child: Text(
                'Gagal memuat data pesanan: ${snapshot.error}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ),
          );
        }

        final Object? rawDoc = snapshot.data;
        Map<String, dynamic>? docData;
        if (rawDoc is DocumentSnapshot) {
          final Object? rawMap = rawDoc.data();
          if (rawMap is Map<String, dynamic>) {
            docData = rawMap;
          }
        }

        _syncOrderFromDoc(docData);

        final normalizedStatus = _firestoreStatus.toLowerCase();
        final hasDriverAssigned = _hasDriverIdFromDoc ||
            _currentOrder.driverName.trim().isNotEmpty ||
            normalizedStatus == 'diterima' ||
            normalizedStatus == 'menuju_jemput' ||
            normalizedStatus == 'menujujemput' ||
            normalizedStatus == 'di_lokasi' ||
            normalizedStatus == 'tiba' ||
            normalizedStatus == 'dalam_perjalanan' ||
            normalizedStatus == 'dalamperjalanan' ||
            normalizedStatus == 'berlangsung' ||
            normalizedStatus == 'sedang_jalan' ||
            normalizedStatus == 'selesai';

        final isWaitingDriver = !hasDriverAssigned &&
            (normalizedStatus == 'menunggu' ||
                normalizedStatus == 'mencaridriver');

        final statusText = isWaitingDriver
            ? 'Menunggu Konfirmasi Driver'
            : _currentOrder.status == RideStatus.menujuJemput
            ? 'Driver Menuju Titik Jemput'
            : _currentOrder.status == RideStatus.dalamPerjalanan
            ? 'Sedang Menuju Lokasi Tujuan'
            : _currentOrder.status == RideStatus.selesai
            ? 'Perjalanan Selesai'
            : 'Pesanan Dibatalkan';

        final statusColor = isWaitingDriver
            ? const Color(0xFFF59E0B)
            : _currentOrder.status == RideStatus.menujuJemput
            ? const Color(0xFF0284C7)
            : _currentOrder.status == RideStatus.dalamPerjalanan
            ? const Color(0xFF10B981)
            : _currentOrder.status == RideStatus.selesai
            ? const Color(0xFF059669)
            : const Color(0xFFEF4444);

        final driverName = _currentOrder.driverName.trim().isNotEmpty
            ? _currentOrder.driverName.trim()
            : (hasDriverAssigned ? 'Driver PoliRide' : 'Menunggu Konfirmasi');

        final vehicleSummary = [
          if (_currentOrder.vehicleInfo.trim().isNotEmpty)
            _currentOrder.vehicleInfo.trim(),
          if (_currentOrder.plateNumber.trim().isNotEmpty)
            _currentOrder.plateNumber.trim(),
        ].join(' • ');

        final activeDriverCoord =
            _currentOrder.driverCurrentCoord ?? _currentOrder.pickupCoord;

        final effectiveRoutePoints = _roadRoutePoints.length >= 2
            ? _roadRoutePoints
            : [
          _currentOrder.pickupCoord,
          if (!isWaitingDriver) activeDriverCoord,
          _currentOrder.destinationCoord,
        ];

        final canCancelOrder = _currentOrder.status == RideStatus.menujuJemput;

        final fareAmount = _currentOrder.fare.round();
        final fareText = 'Rp ${fareAmount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
              (m) => '${m[1]}.',
        )}';

        final etaDisplay = _resolveEtaDisplay(isWaitingDriver: isWaitingDriver);

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            title: const Text(
              'Detail Perjalanan',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            centerTitle: true,
          ),
          body: Stack(
            children: [
              Positioned.fill(
                child: OSMMapWidget(
                  key: ValueKey(_currentOrder.id),
                  initialCenter: activeDriverCoord,
                  pickupLocation: _currentOrder.pickupCoord,
                  destinationLocation: _currentOrder.destinationCoord,
                  driverLocation: isWaitingDriver ? null : activeDriverCoord,
                  routePoints: effectiveRoutePoints,
                ),
              ),
              Positioned(
                top: 14,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const CircleAvatar(
                            radius: 26,
                            backgroundColor: Color(0xFFE0F2FE),
                            child: Icon(
                              Icons.two_wheeler_rounded,
                              color: Color(0xFF0284C7),
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  driverName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 16,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${_currentOrder.driverRating} (${_currentOrder.driverTrips} trip)',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                                if (vehicleSummary.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    vehicleSummary,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0284C7),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                fareText,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF16A34A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Tunai (Bayar ke Driver)',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                decoration: const BoxDecoration(
                                  color: Color(0xFFE0F2FE),
                                  shape: BoxShape.circle,
                                ),
                                child: ChatIconButton(
                                  orderId: _currentOrder.id,
                                  currentRole: 'passenger',
                                  iconColor: const Color(0xFF0284C7),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ChatScreen(
                                          orderId: _currentOrder.id,
                                          peerName: driverName,
                                          currentRole: 'passenger',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: _isSendingSos ? null : _sendSosWhatsApp,
                                borderRadius: BorderRadius.circular(21),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFDC2626),
                                    shape: BoxShape.circle,
                                  ),
                                  child: _isSendingSos
                                      ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                      : const Text(
                                    'SOS',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDFA),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF99F6E4)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 16,
                                  color: Color(0xFF0F766E),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Estimasi Waktu Tiba',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F766E),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              etaDisplay,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Jemput:',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                Text(
                                  _currentOrder.pickup,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'Tujuan:',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                Text(
                                  _currentOrder.destination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (canCancelOrder) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _cancelRide,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFEF4444),
                              side: const BorderSide(
                                color: Color(0xFFFCA5A5),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Batalkan'),
                          ),
                        ),
                      ] else if (_currentOrder.status == RideStatus.selesai ||
                          _currentOrder.status == RideStatus.dibatalkan) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Kembali ke Beranda'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}