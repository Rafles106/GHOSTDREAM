import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class DriverRoadRouteResult {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final bool isRoadRoute;

  const DriverRoadRouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isRoadRoute,
  });
}

class DriverRouteEta {
  final int minutes;
  final double distanceMeters;
  final DateTime estimatedArrival;
  final bool isFromRoadRoute;

  const DriverRouteEta({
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

class DriverRoutingService {
  static const Distance _distanceCalc = Distance();

  // Batas koordinat area kampus Polinela
  static bool isInsidePolinela(LatLng p) {
    return p.latitude >= -5.35910 &&
        p.latitude <= -5.35050 &&
        p.longitude >= 105.22680 &&
        p.longitude <= 105.23650;
  }

  // Daftar server routing OSRM (dicoba berurutan)
  static const List<String> _routeServers = [
    'https://routing.openstreetmap.de/routed-car/route/v1/driving/',
    'https://routing.openstreetmap.de/routed-bike/route/v1/driving/',
    'https://router.project-osrm.org/route/v1/driving/',
  ];

  /// Mengambil jalur jalan dari titik awal ke titik tujuan
  static Future<DriverRoadRouteResult> getRoadRoute(
      LatLng start,
      LatLng end, {
        String profile = 'driving',
      }) async {
    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);

    if (directMeters < 3) {
      return DriverRoadRouteResult(
        points: [start, end],
        distanceMeters: directMeters,
        durationSeconds: 0,
        isRoadRoute: true,
      );
    }

    final route = await _getRouteFromServers(start, end);
    if (route != null) {
      return route;
    }

    // Fallback garis lurus bila semua server routing tidak merespons
    final fallbackMeters = directMeters * 1.35;
    final fallbackSeconds = fallbackMeters / (20.0 * 1000.0 / 3600.0);
    return DriverRoadRouteResult(
      points: [start, end],
      distanceMeters: directMeters,
      durationSeconds: fallbackSeconds,
      isRoadRoute: false,
    );
  }

  /// Menghitung Estimasi Waktu Tiba (ETA) untuk driver
  static Future<DriverRouteEta> estimateArrival({
    required LatLng start,
    required LatLng end,
    double campusSpeedKmh = 20.0,
    int bufferMinutes = 1,
    DateTime? now,
  }) async {
    final baseTime = now ?? DateTime.now();
    final directMeters = _distanceCalc.as(LengthUnit.Meter, start, end);

    if (directMeters < 5) {
      return DriverRouteEta(
        minutes: 1,
        distanceMeters: directMeters,
        estimatedArrival: baseTime.add(const Duration(minutes: 1)),
        isFromRoadRoute: true,
      );
    }

    final route = await _getRouteFromServers(start, end);
    double effectiveMeters;
    double rawMinutes;
    bool fromRoad;

    if (route != null && route.distanceMeters > 0) {
      effectiveMeters = route.distanceMeters;
      fromRoad = true;

      if (isInsidePolinela(start) && isInsidePolinela(end)) {
        final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
        rawMinutes = effectiveMeters / metersPerMinute;
      } else if (route.durationSeconds > 0) {
        rawMinutes = route.durationSeconds / 60.0;
      } else {
        final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
        rawMinutes = effectiveMeters / metersPerMinute;
      }
    } else {
      effectiveMeters = directMeters * 1.35;
      fromRoad = false;
      final metersPerMinute = (campusSpeedKmh * 1000.0) / 60.0;
      rawMinutes = effectiveMeters / metersPerMinute;
    }

    final totalMinutes = (rawMinutes.round() + bufferMinutes).clamp(1, 180);

    return DriverRouteEta(
      minutes: totalMinutes,
      distanceMeters: effectiveMeters,
      estimatedArrival: baseTime.add(Duration(minutes: totalMinutes)),
      isFromRoadRoute: fromRoad,
    );
  }

  static Future<DriverRoadRouteResult?> _getRouteFromServers(
      LatLng start,
      LatLng end,
      ) async {
    for (final server in _routeServers) {
      final url = '$server'
          '${start.longitude},${start.latitude};'
          '${end.longitude},${end.latitude}'
          '?overview=full&geometries=geojson';

      final result = await _requestOsrmUrl(url);
      if (result != null && result.points.length >= 2) {
        return result;
      }
    }
    return null;
  }

  static Future<DriverRoadRouteResult?> _requestOsrmUrl(String url) async {
    try {
      final response = await http
          .get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'PoliRideDriver/1.0',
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

      return DriverRoadRouteResult(
        points: points,
        distanceMeters: distance,
        durationSeconds: duration,
        isRoadRoute: true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Menggeser koordinat mentah ke titik jalan terdekat
  static Future<LatLng> snapToNearestRoad(LatLng rawPoint) async {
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
            'User-Agent': 'PoliRideDriver/1.0',
          },
        )
            .timeout(const Duration(seconds: 5));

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

        if (isInsidePolinela(rawPoint) && !isInsidePolinela(snapped)) {
          continue;
        }

        return snapped;
      } catch (_) {
        continue;
      }
    }

    return rawPoint;
  }

  /// Mengambil rute melewati beberapa titik sekaligus
  static Future<DriverRoadRouteResult> getRouteThroughWaypoints(
      List<LatLng> waypoints, {
        String profile = 'driving',
      }) async {
    if (waypoints.length < 2) {
      return const DriverRoadRouteResult(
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

    return DriverRoadRouteResult(
      points: allPoints,
      distanceMeters: totalMeters,
      durationSeconds: totalSeconds,
      isRoadRoute: isRoad,
    );
  }
}