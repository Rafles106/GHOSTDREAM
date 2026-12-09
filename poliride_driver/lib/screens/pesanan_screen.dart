import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/driver_model.dart';
import '../services/ride_service.dart';
import '../services/routing_service.dart';
import '../services/tarif_service.dart';
import 'chat_screen.dart';

class PesananScreen extends StatefulWidget {
  final DriverModel driver;
  final VoidCallback? onTripCompleted;
  final VoidCallback? onBackToHome;

  const PesananScreen({
    super.key,
    required this.driver,
    this.onTripCompleted,
    this.onBackToHome,
  });

  @override
  State<PesananScreen> createState() => _PesananScreenState();
}

class _PesananScreenState extends State<PesananScreen> {
  final Set<String> _dismissedOrderIds = {};
  final ValueNotifier<LatLng> _driverMarkerPos =
  ValueNotifier<LatLng>(const LatLng(-5.3585, 105.2342));

  late final Stream<QuerySnapshot> _ordersStream;
  StreamSubscription<Position>? _positionSub;
  String? _trackedOrderId;
  LatLng? _trackedTargetCoord;
  DateTime _lastFirestorePush = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isUpdating = false;
  bool _isSendingSos = false;
  bool _locationPermissionGranted = false;

  List<LatLng> _primaryRoutePoints = [];
  List<LatLng> _secondaryRoutePoints = [];
  String? _lastPrimaryRouteKey;
  String? _lastSecondaryRouteKey;

  static const LatLng _defaultDriverPos = LatLng(-5.3585, 105.2342);
  static const LatLng _defaultPickupPos = LatLng(-5.3578, 105.2335);
  static const LatLng _defaultDestPos = LatLng(-5.3594, 105.2353);
  static const String _fallbackDriverSosPhone = '081541127114';

  String get _currentUid {
    final authUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (authUid.isNotEmpty) return authUid;
    return widget.driver.id;
  }

  @override
  void initState() {
    super.initState();
    _ordersStream =
        FirebaseFirestore.instance.collection('orders').snapshots();
    _initRealtimeLocation();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _driverMarkerPos.dispose();
    super.dispose();
  }

  Future<void> _syncRoutes(
      String orderId, {
        required LatLng pickupPos,
        required LatLng destPos,
        required LatLng driverPos,
        required bool isInTrip,
      }) async {
    final tripKey =
        '${pickupPos.latitude.toStringAsFixed(5)},${pickupPos.longitude.toStringAsFixed(5)}->'
        '${destPos.latitude.toStringAsFixed(5)},${destPos.longitude.toStringAsFixed(5)}';

    if (_lastPrimaryRouteKey != tripKey || _primaryRoutePoints.isEmpty) {
      _lastPrimaryRouteKey = tripKey;
      try {
        final routeResult =
        await DriverRoutingService.getRoadRoute(pickupPos, destPos);
        if (mounted) {
          setState(() => _primaryRoutePoints = routeResult.points);
          FirebaseFirestore.instance.collection('orders').doc(orderId).set({
            'routePoints': routeResult.points
                .map((p) => {'lat': p.latitude, 'lng': p.longitude})
                .toList(),
          }, SetOptions(merge: true));
        }
      } catch (_) {}
    }

    if (!isInTrip) {
      final approachKey =
          '${driverPos.latitude.toStringAsFixed(4)},${driverPos.longitude.toStringAsFixed(4)}->'
          '${pickupPos.latitude.toStringAsFixed(5)},${pickupPos.longitude.toStringAsFixed(5)}';
      if (_lastSecondaryRouteKey != approachKey ||
          _secondaryRoutePoints.isEmpty) {
        _lastSecondaryRouteKey = approachKey;
        try {
          final approachResult =
          await DriverRoutingService.getRoadRoute(driverPos, pickupPos);
          if (mounted) {
            setState(() => _secondaryRoutePoints = approachResult.points);
          }
        } catch (_) {}
      }
    } else if (_secondaryRoutePoints.isNotEmpty) {
      setState(() {
        _secondaryRoutePoints = [];
        _lastSecondaryRouteKey = null;
      });
    }
  }

  Future<void> _initRealtimeLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      _locationPermissionGranted = true;

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted) {
        _driverMarkerPos.value = LatLng(current.latitude, current.longitude);
      }

      _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      ).listen((Position pos) {
        if (!mounted) return;
        final nextPos = LatLng(pos.latitude, pos.longitude);
        _driverMarkerPos.value = nextPos;

        final activeId = _trackedOrderId;
        final targetCoord = _trackedTargetCoord;
        final now = DateTime.now();
        if (activeId != null &&
            activeId.isNotEmpty &&
            now.difference(_lastFirestorePush).inSeconds >= 2) {
          _lastFirestorePush = now;

          final payload = <String, dynamic>{
            'driverLat': pos.latitude,
            'driverLng': pos.longitude,
            'driverCurrentLat': pos.latitude,
            'driverCurrentLng': pos.longitude,
            'driverUpdatedAt': FieldValue.serverTimestamp(),
          };

          if (targetCoord != null) {
            final eta = RideService.calculateEta(
              currentCoord: nextPos,
              targetCoord: targetCoord,
            );
            payload['etaMinutes'] = eta.minutes;
            payload['etaFormatted'] = eta.formattedText;
            payload['etaArrivalClock'] = eta.arrivalClock;
            payload['duration'] = eta.formattedText.replaceAll('~', '');
          }

          FirebaseFirestore.instance
              .collection('orders')
              .doc(activeId)
              .set(payload, SetOptions(merge: true));
        }
      });
    } catch (_) {}
  }

  int _parseFareInt(dynamic rawFare, {Map<String, dynamic>? orderData}) {
    int parsed = 0;
    if (rawFare is num) {
      parsed = rawFare.round();
    } else {
      final digits =
      (rawFare ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
      parsed = int.tryParse(digits) ?? 0;
    }

    final distMeters = _toDouble(orderData?['distanceMeters']);
    if (distMeters != null && distMeters > 100 && parsed <= 250) {
      return TarifService.hitungEstimasiBiaya(distMeters);
    }

    if (parsed > 0) return parsed;
    if (distMeters != null && distMeters > 0) {
      return TarifService.hitungEstimasiBiaya(distMeters);
    }
    return 250;
  }

  String _formatFare(dynamic rawFare, {Map<String, dynamic>? orderData}) {
    final intVal = _parseFareInt(rawFare, orderData: orderData);
    final str = intVal.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
    );
    return 'Rp $str';
  }

  double? _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  LatLng? _parseGeoValue(dynamic val) {
    if (val is GeoPoint) {
      if (val.latitude != 0 && val.longitude != 0) {
        return LatLng(val.latitude, val.longitude);
      }
    } else if (val is Map) {
      final lat = _toDouble(val['lat'] ?? val['latitude']);
      final lng = _toDouble(val['lng'] ?? val['lon'] ?? val['longitude']);
      if (lat != null && lng != null && lat != 0 && lng != 0) {
        return LatLng(lat, lng);
      }
    }
    return null;
  }

  LatLng _extractLatLng(
      Map<String, dynamic> data, {
        required List<String> latKeys,
        required List<String> lngKeys,
        required List<String> objectKeys,
        required LatLng fallback,
      }) {
    for (final objKey in objectKeys) {
      final parsed = _parseGeoValue(data[objKey]);
      if (parsed != null) return parsed;
    }

    double? lat;
    double? lng;

    for (final k in latKeys) {
      lat = _toDouble(data[k]);
      if (lat != null) break;
    }

    for (final k in lngKeys) {
      lng = _toDouble(data[k]);
      if (lng != null) break;
    }

    if (lat != null && lng != null && lat != 0 && lng != 0) {
      return LatLng(lat, lng);
    }
    return fallback;
  }

  String _statusBadgeLabel(String rawStatus) {
    final s = rawStatus.toLowerCase();
    if (s == 'diterima' || s == 'menuju_jemput') {
      return 'Menuju Titik Jemput';
    }
    if (s == 'dalam_perjalanan') {
      return 'Dalam Perjalanan';
    }
    if (s == 'selesai') {
      return 'Selesai';
    }
    if (s == 'dibatalkan') {
      return 'Dibatalkan';
    }
    return 'Menuju Titik Jemput';
  }

  String _initialLetter(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'P';
    return trimmed[0].toUpperCase();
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

  Future<String> _resolveDriverSosWaNumber() async {
    final uid = _currentUid;
    if (uid.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('drivers')
            .doc(uid)
            .get();
        final data = doc.data();
        if (data != null) {
          for (final key in const [
            'sosPhone',
            'emergencyPhone',
            'emergencyContactPhone',
            'kontakDaruratPhone',
          ]) {
            final normalized = _normalizeWaDigits(data[key]?.toString());
            if (normalized != null && normalized.isNotEmpty) {
              return normalized;
            }
          }
        }
      } catch (_) {}
    }

    return _normalizeWaDigits(_fallbackDriverSosPhone) ?? '6281541127114';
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
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
            ),
          ).timeout(const Duration(seconds: 4));
          final live = LatLng(pos.latitude, pos.longitude);
          _driverMarkerPos.value = live;
          return live;
        }
      }
    } catch (_) {}

    return _driverMarkerPos.value;
  }

  Future<void> _sendDriverSosWhatsApp({
    required String orderId,
    required String passengerName,
    required String passengerPhone,
    required String pickup,
    required String destination,
  }) async {
    if (_isSendingSos) return;
    setState(() => _isSendingSos = true);

    try {
      final waPhone = await _resolveDriverSosWaNumber();
      final sosCoord = await _resolveCurrentSosLocation();
      final latStr = sosCoord.latitude.toStringAsFixed(6);
      final lngStr = sosCoord.longitude.toStringAsFixed(6);
      final mapsUrl = 'https://www.google.com/maps?q=$latStr,$lngStr';

      final driverName = widget.driver.name.trim().isNotEmpty
          ? widget.driver.name.trim()
          : 'Mitra Driver PoliRide';
      final mitraId =
      widget.driver.mitraId.trim().isNotEmpty ? widget.driver.mitraId : '-';
      final plate = widget.driver.vehiclePlate.trim().isNotEmpty
          ? widget.driver.vehiclePlate.trim()
          : '-';

      final message = [
        '🚨 *SOS DARURAT MITRA POLIRIDE* 🚨',
        'ID Pesanan: $orderId',
        '',
        '📍 *Lokasi Terkini Driver:*',
        '$latStr, $lngStr',
        mapsUrl,
        'Jemput: $pickup',
        'Tujuan: $destination',
        '',
        '🛵 *Data Mitra Driver:*',
        'Nama: $driverName (ID: $mitraId)',
        'Plat Kendaraan: $plate',
        '',
        '👤 *Data Penumpang:*',
        'Nama: $passengerName',
        'No. HP: $passengerPhone',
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

  Future<void> _acceptOrder(String orderId, Map<String, dynamic> data) async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);

    final driverName = widget.driver.name.trim().isNotEmpty
        ? widget.driver.name.trim()
        : 'Driver PoliRide';
    final driverRatingVal =
    widget.driver.rating > 0 ? widget.driver.rating : 5.0;
    final driverTripsVal = (data['driverTrips'] as num?)?.toInt() ?? 0;

    try {
      final firestore = FirebaseFirestore.instance;
      final currentPos = _driverMarkerPos.value;
      final pickupPos = _extractLatLng(
        data,
        latKeys: ['pickupLat', 'originLat', 'latJemput'],
        lngKeys: ['pickupLng', 'originLng', 'lngJemput'],
        objectKeys: ['pickupLocation', 'originLocation', 'pickupCoord'],
        fallback: _defaultPickupPos,
      );
      final routeEta = await DriverRoutingService.estimateArrival(
        start: currentPos,
        end: pickupPos,
      );

      double resolvedRating = driverRatingVal;
      int resolvedTrips = driverTripsVal;
      if (_currentUid.isNotEmpty) {
        try {
          final driverDoc =
          await firestore.collection('drivers').doc(_currentUid).get();
          final d = driverDoc.data();
          if (d != null) {
            final r = (d['rating'] ?? d['driverRating']) as num?;
            final t = (d['completedOrdersCount'] ??
                d['totalTrips'] ??
                d['driverTrips'])
            as num?;
            if (r != null && r > 0) resolvedRating = r.toDouble();
            if (t != null && t >= 0) resolvedTrips = t.toInt();
          }
        } catch (_) {}
      }

      await firestore.collection('orders').doc(orderId).set({
        'status': 'diterima',
        'driverId': _currentUid,
        'driverUid': _currentUid,
        'driverName': driverName,
        'driverPhone': widget.driver.phone,
        'vehicleInfo': widget.driver.vehicleModel,
        'plateNumber': widget.driver.vehiclePlate,
        'driverRating': resolvedRating,
        'driverTrips': resolvedTrips,
        'driverLat': currentPos.latitude,
        'driverLng': currentPos.longitude,
        'driverCurrentLat': currentPos.latitude,
        'driverCurrentLng': currentPos.longitude,
        'etaMinutes': routeEta.minutes,
        'etaFormatted': routeEta.formattedText,
        'etaArrivalClock': routeEta.formattedClock,
        'duration': routeEta.formattedText.replaceAll('~', ''),
        'acceptedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_currentUid.isNotEmpty) {
        await firestore.collection('drivers').doc(_currentUid).set({
          'acceptedOrdersCount': FieldValue.increment(1),
          'isOnTrip': true,
          'activeOrderId': orderId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _updateOrderStatus(
      String orderId,
      String newStatus, {
        Map<String, dynamic>? orderData,
      }) async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);

    try {
      final fareAmount = _parseFareInt(
        orderData?['fare'] ??
            orderData?['fareAmount'] ??
            orderData?['summaryFare'] ??
            orderData?['price'] ??
            orderData?['tariff'],
        orderData: orderData,
      );
      final effectiveDriverId =
      _currentUid.isNotEmpty ? _currentUid : widget.driver.id;
      final currentPos = _driverMarkerPos.value;

      final payload = <String, dynamic>{
        'status': newStatus,
        'driverLat': currentPos.latitude,
        'driverLng': currentPos.longitude,
        'driverCurrentLat': currentPos.latitude,
        'driverCurrentLng': currentPos.longitude,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (newStatus == 'dalam_perjalanan') {
        payload['startedAt'] = FieldValue.serverTimestamp();
        if (orderData != null) {
          final destPos = _extractLatLng(
            orderData,
            latKeys: ['destinationLat', 'destLat', 'latTujuan'],
            lngKeys: ['destinationLng', 'destLng', 'lngTujuan'],
            objectKeys: [
              'destinationLocation',
              'destLocation',
              'destinationCoord',
            ],
            fallback: _defaultDestPos,
          );
          final tripEta = await DriverRoutingService.estimateArrival(
            start: currentPos,
            end: destPos,
          );
          payload['etaMinutes'] = tripEta.minutes;
          payload['etaFormatted'] = tripEta.formattedText;
          payload['etaArrivalClock'] = tripEta.formattedClock;
          payload['duration'] = tripEta.formattedText.replaceAll('~', '');
        }
      } else if (newStatus == 'selesai') {
        payload['completedAt'] = FieldValue.serverTimestamp();
        payload['fare'] = fareAmount;
        payload['fareAmount'] = fareAmount;
        if (effectiveDriverId.isNotEmpty) {
          payload['driverId'] = effectiveDriverId;
          payload['driverUid'] = effectiveDriverId;
        }
      } else if (newStatus == 'dibatalkan') {
        payload['cancelledAt'] = FieldValue.serverTimestamp();
        payload['cancelledBy'] = 'driver';
      }

      final firestore = FirebaseFirestore.instance;
      await firestore
          .collection('orders')
          .doc(orderId)
          .set(payload, SetOptions(merge: true));

      if (newStatus == 'selesai' && effectiveDriverId.isNotEmpty) {
        final pickupText = (orderData?['pickupName'] ??
            orderData?['pickupAddress'] ??
            orderData?['pickup'] ??
            'Titik Jemput')
            .toString();
        final destinationText = (orderData?['destinationName'] ??
            orderData?['destinationAddress'] ??
            orderData?['destination'] ??
            'Tujuan')
            .toString();
        final passengerText =
        (orderData?['passengerName'] ?? 'Penumpang PoliRide').toString();
        final serviceText = (orderData?['serviceType'] ??
            orderData?['vehicleType'] ??
            'PoliRide Motor')
            .toString();

        await firestore.collection('ride_summaries').doc(orderId).set({
          'orderId': orderId,
          'driverId': effectiveDriverId,
          'driverUid': effectiveDriverId,
          'driverName': widget.driver.name,
          'title': '$serviceText • $passengerText',
          'passengerName': passengerText,
          'pickup': pickupText,
          'destination': destinationText,
          'fare': fareAmount,
          'status': 'selesai',
          'completedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await firestore.collection('drivers').doc(effectiveDriverId).set({
          'earnings': FieldValue.increment(fareAmount),
          'totalEarnings': FieldValue.increment(fareAmount),
          'completedOrdersCount': FieldValue.increment(1),
          'totalTrips': FieldValue.increment(1),
          'isOnTrip': false,
          'activeOrderId': null,
          'rating': widget.driver.rating > 0 ? widget.driver.rating : 5.0,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else if (newStatus == 'dibatalkan' && effectiveDriverId.isNotEmpty) {
        await firestore.collection('drivers').doc(effectiveDriverId).set({
          'isOnTrip': false,
          'activeOrderId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (!mounted) return;

      if (newStatus == 'selesai') {
        _trackedOrderId = null;
        _trackedTargetCoord = null;
        _primaryRoutePoints = [];
        _secondaryRoutePoints = [];
        _lastPrimaryRouteKey = null;
        _lastSecondaryRouteKey = null;
        if (widget.onTripCompleted != null) {
          widget.onTripCompleted!();
        }
      } else if (newStatus == 'dibatalkan') {
        _trackedOrderId = null;
        _trackedTargetCoord = null;
        _primaryRoutePoints = [];
        _secondaryRoutePoints = [];
        _lastPrimaryRouteKey = null;
        _lastSecondaryRouteKey = null;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Widget _buildMapPin({
    required Color color,
    required IconData icon,
    required String label,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [
              BoxShadow(color: Color(0x26000000), blurRadius: 4),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 6),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 16),
        ),
      ],
    );
  }

  Widget _buildActiveTripMapView(String orderId, Map<String, dynamic> data) {
    _trackedOrderId = orderId;
    final status = (data['status'] ?? 'diterima').toString().toLowerCase();
    final isInTrip = status == 'dalam_perjalanan';
    final canCancelOrder = !isInTrip && status != 'selesai';

    final passengerName =
    (data['passengerName'] ?? 'Penumpang PoliRide').toString();
    final passengerPhone =
    (data['passengerPhone'] ?? data['phone'] ?? data['noHp'] ?? '-')
        .toString();
    final paymentMethod = (data['paymentMethod'] ??
        data['paymentType'] ??
        'Tunai (Bayar ke Driver)')
        .toString();
    final pickup = (data['pickupName'] ??
        data['pickupAddress'] ??
        data['pickup'] ??
        'Titik Jemput')
        .toString();
    final destination = (data['destinationName'] ??
        data['destinationAddress'] ??
        data['destination'] ??
        'Tujuan')
        .toString();
    final fareText = _formatFare(
      data['fare'] ??
          data['fareAmount'] ??
          data['summaryFare'] ??
          data['price'] ??
          data['tariff'],
      orderData: data,
    );
    final int unreadChatCount = (data['unreadByDriver'] as num?)?.toInt() ?? 0;

    final pickupPos = _extractLatLng(
      data,
      latKeys: ['pickupLat', 'originLat', 'latJemput'],
      lngKeys: ['pickupLng', 'originLng', 'lngJemput'],
      objectKeys: ['pickupLocation', 'originLocation', 'pickupCoord'],
      fallback: _defaultPickupPos,
    );
    final destPos = _extractLatLng(
      data,
      latKeys: ['destinationLat', 'destLat', 'latTujuan'],
      lngKeys: ['destinationLng', 'destLng', 'lngTujuan'],
      objectKeys: ['destinationLocation', 'destLocation', 'destinationCoord'],
      fallback: _defaultDestPos,
    );
    final firestoreDriverPos = _extractLatLng(
      data,
      latKeys: ['driverCurrentLat', 'driverLat', 'latDriver'],
      lngKeys: ['driverCurrentLng', 'driverLng', 'lngDriver'],
      objectKeys: ['driverLocation', 'driverCoord'],
      fallback: _defaultDriverPos,
    );

    if (!_locationPermissionGranted) {
      _driverMarkerPos.value = firestoreDriverPos;
    }

    _trackedTargetCoord = isInTrip ? destPos : pickupPos;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncRoutes(
          orderId,
          pickupPos: pickupPos,
          destPos: destPos,
          driverPos: _driverMarkerPos.value,
          isInTrip: isInTrip,
        );
      }
    });

    final centerPos = LatLng(
      (pickupPos.latitude + destPos.latitude) / 2,
      (pickupPos.longitude + destPos.longitude) / 2,
    );

    final polylines = <Polyline>[
      Polyline(
        points: _primaryRoutePoints.isNotEmpty
            ? _primaryRoutePoints
            : [pickupPos, destPos],
        color: const Color(0xFF0284C7),
        strokeWidth: 4.5,
      ),
      if (!isInTrip)
        Polyline(
          points: _secondaryRoutePoints.isNotEmpty
              ? _secondaryRoutePoints
              : [_driverMarkerPos.value, pickupPos],
          color: const Color(0xFF0284C7).withValues(alpha: 0.55),
          strokeWidth: 3.5,
          isDotted: true,
        ),
    ];

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                key: ValueKey('map_$orderId'),
                options: MapOptions(
                  initialCenter: centerPos,
                  initialZoom: 15.6,
                  minZoom: 13.5,
                  maxZoom: 18.5,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.poliride_driver',
                    keepBuffer: 4,
                    evictErrorTileStrategy: EvictErrorTileStrategy.none,
                  ),
                  PolylineLayer(polylines: polylines),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: pickupPos,
                        width: 72,
                        height: 54,
                        child: _buildMapPin(
                          color: const Color(0xFF16A34A),
                          icon: Icons.person_pin_circle_rounded,
                          label: 'Jemput',
                        ),
                      ),
                      Marker(
                        point: destPos,
                        width: 72,
                        height: 54,
                        child: _buildMapPin(
                          color: const Color(0xFFEF4444),
                          icon: Icons.location_on_rounded,
                          label: 'Tujuan',
                        ),
                      ),
                    ],
                  ),
                  ValueListenableBuilder<LatLng>(
                    valueListenable: _driverMarkerPos,
                    builder: (context, activeDriverPos, _) {
                      return MarkerLayer(
                        markers: [
                          Marker(
                            point: activeDriverPos,
                            width: 48,
                            height: 48,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.two_wheeler_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              Positioned(
                top: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF0284C7),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _statusBadgeLabel(status),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFFE0F2FE),
                    child: Text(
                      _initialLetter(passengerName),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          passengerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          passengerPhone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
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
                      Text(
                        paymentMethod,
                        style: const TextStyle(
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
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          InkWell(
                            onTap: () {
                              FirebaseFirestore.instance
                                  .collection('orders')
                                  .doc(orderId)
                                  .update({'unreadByDriver': 0});

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    orderId: orderId,
                                    peerName: passengerName,
                                    currentRole: 'driver',
                                    currentUserName: widget.driver.name,
                                  ),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(21),
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE0F2FE),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: Color(0xFF0284C7),
                                size: 20,
                              ),
                            ),
                          ),
                          if (unreadChatCount > 0)
                            Positioned(
                              top: -4,
                              right: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 18,
                                  minHeight: 18,
                                ),
                                child: Text(
                                  unreadChatCount > 99
                                      ? '99+'
                                      : '$unreadChatCount',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: _isSendingSos
                            ? null
                            : () => _sendDriverSosWhatsApp(
                          orderId: orderId,
                          passengerName: passengerName,
                          passengerPhone: passengerPhone,
                          pickup: pickup,
                          destination: destination,
                        ),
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
              ValueListenableBuilder<LatLng>(
                valueListenable: _driverMarkerPos,
                builder: (context, activeDriverPos, _) {
                  final target = isInTrip ? destPos : pickupPos;
                  final eta = RideService.calculateEta(
                    currentCoord: activeDriverPos,
                    targetCoord: target,
                  );
                  final etaLabel = isInTrip
                      ? 'Estimasi Tiba di Tujuan'
                      : 'Estimasi Tiba di Titik Jemput';
                  final distanceLabel = eta.distanceMeters >= 1000
                      ? '${(eta.distanceMeters / 1000).toStringAsFixed(2)} km'
                      : '${eta.distanceMeters.round()} m';

                  return Container(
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
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              size: 16,
                              color: Color(0xFF0F766E),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              etaLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${eta.formattedText} (${eta.arrivalClock}) • $distanceLabel',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(height: 20),
              Row(
                children: [
                  const Icon(
                    Icons.radio_button_checked,
                    size: 16,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Jemput: $pickup',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.location_on,
                    size: 16,
                    color: Color(0xFFEF4444),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tujuan: $destination',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (!isInTrip)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isUpdating
                        ? null
                        : () => _updateOrderStatus(
                      orderId,
                      'dalam_perjalanan',
                      orderData: data,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Mulai Perjalanan',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              if (isInTrip)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isUpdating
                        ? null
                        : () => _updateOrderStatus(
                      orderId,
                      'selesai',
                      orderData: data,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Selesaikan Antaran',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              if (canCancelOrder) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: _isUpdating
                        ? null
                        : () => _updateOrderStatus(
                      orderId,
                      'dibatalkan',
                      orderData: data,
                    ),
                    child: const Text(
                      'Batalkan Antaran',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIncomingOrderCard(String orderId, Map<String, dynamic> data) {
    final pickup = (data['pickupName'] ??
        data['pickupAddress'] ??
        data['pickup'] ??
        'Titik Jemput')
        .toString();
    final destination = (data['destinationName'] ??
        data['destinationAddress'] ??
        data['destination'] ??
        'Tujuan')
        .toString();
    final serviceName =
    (data['serviceType'] ?? data['vehicleType'] ?? 'PoliRide Motor')
        .toString();
    final passengerName =
    (data['passengerName'] ?? 'Mahasiswa Polinela').toString();
    final fareText = _formatFare(
      data['fare'] ??
          data['fareAmount'] ??
          data['summaryFare'] ??
          data['price'] ??
          data['tariff'],
      orderData: data,
    );

    final pickupPos = _extractLatLng(
      data,
      latKeys: ['pickupLat', 'originLat', 'latJemput'],
      lngKeys: ['pickupLng', 'originLng', 'lngJemput'],
      objectKeys: ['pickupLocation', 'originLocation', 'pickupCoord'],
      fallback: _defaultPickupPos,
    );
    final destPos = _extractLatLng(
      data,
      latKeys: ['destinationLat', 'destLat', 'latTujuan'],
      lngKeys: ['destinationLng', 'destLng', 'lngTujuan'],
      objectKeys: ['destinationLocation', 'destLocation', 'destinationCoord'],
      fallback: _defaultDestPos,
    );
    final pickupEta = RideService.calculateEta(
      currentCoord: _driverMarkerPos.value,
      targetCoord: pickupPos,
    );
    final tripEta = RideService.calculateEta(
      currentCoord: pickupPos,
      targetCoord: destPos,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBAE6FD), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE0F2FE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: Color(0xFF0284C7),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Pesanan Baru Masuk!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Text(
                  'Menunggu',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serviceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Penumpang: $passengerName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  fareText,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF15803D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Column(
                children: [
                  const Icon(
                    Icons.radio_button_checked,
                    size: 14,
                    color: Color(0xFF16A34A),
                  ),
                  Container(
                    width: 2,
                    height: 24,
                    color: const Color(0xFFCBD5E1),
                  ),
                  const Icon(
                    Icons.location_on,
                    size: 14,
                    color: Color(0xFFEF4444),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Jemput: $pickup',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Antar: $destination',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF99F6E4)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Jemput: ${pickupEta.formattedText}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Antar: ${tripEta.formattedText} (${tripEta.arrivalClock})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _isUpdating
                      ? null
                      : () async {
                    setState(() => _dismissedOrderIds.add(orderId));
                    if (_currentUid.isNotEmpty) {
                      await FirebaseFirestore.instance
                          .collection('drivers')
                          .doc(_currentUid)
                          .set({
                        'rejectedOrdersCount': FieldValue.increment(1),
                        'updatedAt': FieldValue.serverTimestamp(),
                      }, SetOptions(merge: true));
                    }
                  },
                  child: const Text(
                    'Tolak',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: const Text(
                    'Terima Orderan',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed:
                  _isUpdating ? null : () => _acceptOrder(orderId, data),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _currentUid.isNotEmpty
          ? FirebaseFirestore.instance
          .collection('drivers')
          .doc(_currentUid)
          .snapshots()
          : null,
      builder: (context, driverSnap) {
        bool isDriverOnline = widget.driver.isOnline;
        if (driverSnap.hasData && driverSnap.data!.exists) {
          final driverData =
              driverSnap.data!.data() as Map<String, dynamic>? ?? {};
          if (driverData.containsKey('isOnline')) {
            isDriverOnline = driverData['isOnline'] == true;
          }
        }

        return StreamBuilder<QuerySnapshot>(
          stream: _ordersStream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data?.docs ?? [];

            QueryDocumentSnapshot? activeDoc;
            for (final doc in docs) {
              final data = doc.data() as Map<String, dynamic>? ?? {};
              final status = (data['status'] ?? '').toString().toLowerCase();
              final driverId =
              (data['driverId'] ?? data['driverUid'] ?? '').toString();
              if (_currentUid.isNotEmpty &&
                  driverId == _currentUid &&
                  (status == 'diterima' ||
                      status == 'menuju_jemput' ||
                      status == 'dalam_perjalanan')) {
                activeDoc = doc;
                break;
              }
            }

            if (activeDoc != null) {
              final data = activeDoc.data() as Map<String, dynamic>? ?? {};
              return _buildActiveTripMapView(activeDoc.id, data);
            }

            _trackedOrderId = null;
            _trackedTargetCoord = null;

            if (!isDriverOnline) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.pause_circle_outline_rounded,
                          size: 40,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Anda Sedang Offline',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Aktifkan status Online di halaman Beranda untuk mulai menerima pesanan masuk.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (widget.onBackToHome != null) ...[
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: widget.onBackToHome,
                          icon: const Icon(Icons.home_rounded, size: 18),
                          label: const Text('Ke Beranda & Aktifkan'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            final waitingDocs = docs.where((doc) {
              if (_dismissedOrderIds.contains(doc.id)) return false;
              final data = doc.data() as Map<String, dynamic>? ?? {};
              final status = (data['status'] ?? '').toString().toLowerCase();
              return status == 'menunggu' || status == 'pending';
            }).toList();

            if (waitingDocs.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE2E8F0),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.two_wheeler_rounded,
                          size: 36,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Belum Ada Pesanan Masuk',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Menunggu pesanan baru dari penumpang di area kampus.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (widget.onBackToHome != null) ...[
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: widget.onBackToHome,
                          icon: const Icon(Icons.home_rounded, size: 18),
                          label: const Text('Kembali ke Beranda'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: waitingDocs.length,
              itemBuilder: (context, index) {
                final doc = waitingDocs[index];
                final data = doc.data() as Map<String, dynamic>? ?? {};
                return _buildIncomingOrderCard(doc.id, data);
              },
            );
          },
        );
      },
    );
  }
}