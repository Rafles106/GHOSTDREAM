import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RoadRouteResult {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final bool isRoadRoute;

  const RoadRouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isRoadRoute,
  });
}

class EtaEstimate {
  final int minutes;
  final double distanceMeters;
  final DateTime estimatedArrival;
  final bool isFromRoadRoute;

  const EtaEstimate({
    required this.minutes,
    required this.distanceMeters,
    required this.estimatedArrival,
    required this.isFromRoadRoute,
  });

  String get formattedText =>
      minutes <= 1 ? 'Kurang dari 1 menit' : '~$minutes menit';

  String get formattedClock {
    final hh = estimatedArrival.hour.toString().padLeft(2, '0');
    final mm = estimatedArrival.minute.toString().padLeft(2, '0');
    return '$hh.$mm';
  }
}

class RoutingService {
  static const Distance _distanceCalc = Distance();

  // Batas area kampus Polinela
  static const double _minLat = -5.36120;
  static const double _maxLat = -5.34950;
  static const double _minLng = 105.22580;
  static const double _maxLng = 105.23780;

  // Batas luar toleransi (mencegah rute lari jauh ke jalan bypass / luar kampus)
  static const double _outerMinLat = -5.36450;
  static const double _outerMaxLat = -5.34700;
  static const double _outerMinLng = 105.22350;
  static const double _outerMaxLng = 105.24050;

  // Simpul jalan internal di dalam area kampus Polinela
  static const List<LatLng> _campusHubs = [
    LatLng(-5.357870, 105.233557), // Masjid Al-Banna
    LatLng(-5.356945, 105.232515), // Gedung GSG
    LatLng(-5.355062, 105.229239), // Gedung GKB
  ];

  static bool _isInsidePolinela(LatLng p) {
    return p.latitude >= _minLat &&
        p.latitude <= _maxLat &&
        p.longitude >= _minLng &&
        p.longitude <= _maxLng;
  }

  static bool _isWithinOuterArea(LatLng p) {
    return p.latitude >= _outerMinLat &&
        p.latitude <= _outerMaxLat &&
        p.longitude >= _outerMinLng &&
        p.longitude <= _outerMaxLng;
  }

  // Prioritaskan routed-foot & routed-bike agar lebih mengikuti jalan/akses kampus
  static const List<String> _routeServers = [
    'https://routing.openstreetmap.de/routed-foot/route/v1/driving/',
    'https://routing.openstreetmap.de/routed-bike/route/v1/driving/',
    'https://routing.openstreetmap.de/routed-car/route/v1/driving/',
  ];

  static bool _isCleanCampusRoute({
    required LatLng start,
    required LatLng end,
    required RoadRouteResult route,
    required double directMeters,
  }) {
    if (route.points.length < 2) return false;

    final bool endpointsInCampus =
        _isInsidePolinela(start) && _isInsidePolinela(end);

    if (endpointsInCampus) {
      // Tolak rute yang keluar jauh ke luar area kampus (misal jalur bypass)
      final bool escapesOuterArea =
      route.points.any((p) => !_isWithinOuterArea(p));
      if (escapesOuterArea) {
        return false;
      }

      // Hitung persentase titik yang berada di area kampus Polinela
      final insideCount =
          route.points.where((p) => _isInsidePolinela(p)).length;
      final insideRatio = insideCount / route.points.length;
      if (insideRatio < 0.75) {
        return false;
      }

      // Cegah rute memutar terlalu jauh
      final double maxAllowedMeters =
      directMeters < 250 ? directMeters * 4.0 + 180 : directMeters * 3.0;
      if (route.distanceMeters > maxAllowedMeters) {
        return false;
      }
    }

    return true;
  }

  static Future<RoadRouteResult?> _getSegmentRoute(
      LatLng start,
      LatLng end, {
        required bool strictCampusFilter,
      }) async {
    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);
    if (directMeters < 3) {
      return RoadRouteResult(
        points: [start, end],
        distanceMeters: directMeters,
        durationSeconds: 0,
        isRoadRoute: true,
      );
    }

    RoadRouteResult? bestRoadFallback;

    for (final server in _routeServers) {
      final url = '$server'
          '${start.longitude},${start.latitude};'
          '${end.longitude},${end.latitude}'
          '?overview=full&geometries=geojson';

      final result = await _requestOsrmUrl(url);
      if (result == null) continue;

      bestRoadFallback ??= result;

      if (!strictCampusFilter ||
          _isCleanCampusRoute(
            start: start,
            end: end,
            route: result,
            directMeters: directMeters,
          )) {
        return result;
      }
    }

    // Jika rute ketat ditolak tapi ada rute jalan yang tidak keluar jauh ke luar area
    if (bestRoadFallback != null &&
        bestRoadFallback.points.every(_isWithinOuterArea)) {
      return bestRoadFallback;
    }

    return null;
  }

  static List<LatLng> _orderedCampusWaypoints(LatLng start, LatLng end) {
    if (!_isInsidePolinela(start) || !_isInsidePolinela(end)) {
      return const [];
    }

    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);
    if (directMeters < 150) {
      return const [];
    }

    final midPoint = LatLng(
      (start.latitude + end.latitude) / 2,
      (start.longitude + end.longitude) / 2,
    );

    final candidates = List<LatLng>.from(_campusHubs)
      ..sort((a, b) => _distanceCalc
          .as(LengthUnit.Meter, a, midPoint)
          .compareTo(_distanceCalc.as(LengthUnit.Meter, b, midPoint)));

    return candidates.take(2).toList();
  }

  static Future<RoadRouteResult> getRoadRoute(
      LatLng start,
      LatLng end, {
        String profile = 'foot',
      }) async {
    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);

    if (directMeters < 3) {
      return RoadRouteResult(
        points: [start, end],
        distanceMeters: directMeters,
        durationSeconds: 0,
        isRoadRoute: true,
      );
    }

    // 1. Coba rute langsung yang bersih di area kampus
    final directRoute = await _getSegmentRoute(
      start,
      end,
      strictCampusFilter: true,
    );
    if (directRoute != null) {
      return directRoute;
    }

    // 2. Coba sambungkan lewat titik simpul internal kampus
    final hubs = _orderedCampusWaypoints(start, end);
    if (hubs.isNotEmpty) {
      final chain = <LatLng>[start, ...hubs, end];
      final combinedPoints = <LatLng>[];
      double totalMeters = 0;
      double totalSeconds = 0;
      bool allValid = true;

      for (int i = 0; i < chain.length - 1; i++) {
        final seg = await _getSegmentRoute(
          chain[i],
          chain[i + 1],
          strictCampusFilter: false,
        );
        if (seg == null) {
          allValid = false;
          break;
        }
        totalMeters += seg.distanceMeters;
        totalSeconds += seg.durationSeconds;
        if (combinedPoints.isEmpty) {
          combinedPoints.addAll(seg.points);
        } else {
          combinedPoints.addAll(seg.points.skip(1));
        }
      }

      if (allValid && combinedPoints.length >= 2) {
        return RoadRouteResult(
          points: combinedPoints,
          distanceMeters: totalMeters,
          durationSeconds: totalSeconds,
          isRoadRoute: true,
        );
      }
    }

    // 3. Fallback terakhir jika semua server gagal merespons
    final fallbackMeters = directMeters * 1.25;
    return RoadRouteResult(
      points: [start, end],
      distanceMeters: fallbackMeters,
      durationSeconds: fallbackMeters / 5.5,
      isRoadRoute: false,
    );
  }

  static Future<EtaEstimate> estimateArrival({
    required LatLng start,
    required LatLng end,
    double campusSpeedKmh = 20.0,
    int bufferMinutes = 1,
    DateTime? now,
  }) async {
    final baseTime = now ?? DateTime.now();
    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);

    if (directMeters < 5) {
      return EtaEstimate(
        minutes: 1,
        distanceMeters: directMeters,
        estimatedArrival: baseTime.add(const Duration(minutes: 1)),
        isFromRoadRoute: true,
      );
    }

    final route = await getRoadRoute(start, end);

    double effectiveMeters;
    double rawMinutes;
    bool fromRoad;

    if (route.distanceMeters > 0) {
      effectiveMeters = route.distanceMeters;
      fromRoad = route.isRoadRoute;

      if (_isInsidePolinela(start) && _isInsidePolinela(end)) {
        final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
        rawMinutes = effectiveMeters / metersPerMinute;
      } else if (route.durationSeconds > 0) {
        rawMinutes = route.durationSeconds / 60.0;
      } else {
        final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
        rawMinutes = effectiveMeters / metersPerMinute;
      }
    } else {
      effectiveMeters = directMeters * 1.25;
      fromRoad = false;
      final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
      rawMinutes = effectiveMeters / metersPerMinute;
    }

    final totalMinutes = (rawMinutes.round() + bufferMinutes).clamp(1, 180);

    return EtaEstimate(
      minutes: totalMinutes,
      distanceMeters: effectiveMeters,
      estimatedArrival: baseTime.add(Duration(minutes: totalMinutes)),
      isFromRoadRoute: fromRoad,
    );
  }

  static Future<RoadRouteResult?> _requestOsrmUrl(
      String url,
      ) async {
    try {
      final response = await http
          .get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'PoliRidePenumpang/1.0',
        },
      )
          .timeout(const Duration(seconds: 7));

      if (response.statusCode != 200) {
        return null;
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (decoded['code'] != 'Ok') {
        return null;
      }

      final routes = decoded['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) {
        return null;
      }

      final route = routes.first as Map<String, dynamic>;
      final distance = (route['distance'] as num?)?.toDouble() ?? 0;
      final duration = (route['duration'] as num?)?.toDouble() ?? 0;
      final geometry = route['geometry'] as Map<String, dynamic>?;
      final coords = geometry?['coordinates'] as List<dynamic>?;

      if (coords == null || coords.isEmpty) {
        return null;
      }

      final points = coords
          .whereType<List>()
          .where((c) => c.length >= 2)
          .map(
            (c) => LatLng(
          (c[1] as num).toDouble(),
          (c[0] as num).toDouble(),
        ),
      )
          .toList();

      if (points.length < 2) {
        return null;
      }

      return RoadRouteResult(
        points: points,
        distanceMeters: distance,
        durationSeconds: duration,
        isRoadRoute: true,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<LatLng> snapToNearestRoad(
      LatLng rawPoint,
      ) async {
    for (final server in _routeServers) {
      final nearestUrl =
      server.replaceFirst('route/v1/driving/', 'nearest/v1/driving/');

      final url = '$nearestUrl'
          '${rawPoint.longitude},${rawPoint.latitude}?number=1';

      try {
        final response = await http
            .get(
          Uri.parse(url),
          headers: {
            'User-Agent': 'PoliRidePenumpang/1.0',
          },
        )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode != 200) {
          continue;
        }

        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final waypoints = decoded['waypoints'] as List<dynamic>?;

        if (waypoints == null || waypoints.isEmpty) {
          continue;
        }

        final location = waypoints.first['location'] as List<dynamic>;
        final snapped = LatLng(
          (location[1] as num).toDouble(),
          (location[0] as num).toDouble(),
        );

        if (_isInsidePolinela(rawPoint) && !_isInsidePolinela(snapped)) {
          continue;
        }

        return snapped;
      } catch (_) {
        continue;
      }
    }

    return rawPoint;
  }

  static Future<RoadRouteResult> getRouteThroughWaypoints(
      List<LatLng> waypoints, {
        String profile = 'foot',
      }) async {
    if (waypoints.length < 2) {
      return const RoadRouteResult(
        points: [],
        distanceMeters: 0,
        durationSeconds: 0,
        isRoadRoute: false,
      );
    }

    final allPoints = <LatLng>[];
    double totalMeters = 0;
    double totalSeconds = 0;
    bool isRoad = true;

    for (var i = 0; i < waypoints.length - 1; i++) {
      final segment = await getRoadRoute(
        waypoints[i],
        waypoints[i + 1],
        profile: profile,
      );

      totalMeters += segment.distanceMeters;
      totalSeconds += segment.durationSeconds;

      if (!segment.isRoadRoute) {
        isRoad = false;
      }

      if (allPoints.isEmpty) {
        allPoints.addAll(segment.points);
      } else {
        allPoints.addAll(segment.points.skip(1));
      }
    }

    return RoadRouteResult(
      points: allPoints,
      distanceMeters: totalMeters,
      durationSeconds: totalSeconds,
      isRoadRoute: isRoad,
    );
  }
}