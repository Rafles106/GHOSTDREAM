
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

class RoutingService {
  static const Distance _distanceCalc = Distance();

  // Area kampus Polinela
  static bool _isInsidePolinela(LatLng p) {
    return p.latitude >= -5.35910 &&
        p.latitude <= -5.35050 &&
        p.longitude >= 105.22680 &&
        p.longitude <= 105.23650;
  }

  // Kandidat layanan routing.
  // Layanan pertama dicoba terlebih dahulu.
  static const List<String> _routeServers = [
    'https://routing.openstreetmap.de/routed-car/route/v1/driving/',
    'https://routing.openstreetmap.de/routed-bike/route/v1/driving/',
    'https://routing.openstreetmap.de/routed-foot/route/v1/driving/',
  ];

  static Future<RoadRouteResult> getRoadRoute(
      LatLng start,
      LatLng end, {
        String profile = 'foot',
      }) async {
    final directMeters =
    _distanceCalc.as(LengthUnit.Meter, start, end);

    if (directMeters < 3) {
      return RoadRouteResult(
        points: [start, end],
        distanceMeters: directMeters,
        durationSeconds: 0,
        isRoadRoute: true,
      );
    }

    // Mengambil rute dari layanan routing.
    final route = await _getRouteFromServers(start, end);

    if (route != null) {
      return route;
    }

    // Jika server gagal, jangan berpura-pura bahwa garis
    // lurus merupakan rute jalan yang sebenarnya.
    return RoadRouteResult(
      points: [start, end],
      distanceMeters: directMeters,
      durationSeconds: directMeters / 4.0,
      isRoadRoute: false,
    );
  }

  static Future<RoadRouteResult?> _getRouteFromServers(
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
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final decoded =
      jsonDecode(response.body) as Map<String, dynamic>;

      if (decoded['code'] != 'Ok') {
        return null;
      }

      final routes = decoded['routes'] as List<dynamic>?;

      if (routes == null || routes.isEmpty) {
        return null;
      }

      final route = routes.first as Map<String, dynamic>;

      final distance =
          (route['distance'] as num?)?.toDouble() ?? 0;

      final duration =
          (route['duration'] as num?)?.toDouble() ?? 0;

      final geometry =
      route['geometry'] as Map<String, dynamic>?;

      final coords =
      geometry?['coordinates'] as List<dynamic>?;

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

  // Mengambil titik jalan terdekat dari titik yang dipilih.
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
            .timeout(const Duration(seconds: 5));

        if (response.statusCode != 200) {
          continue;
        }

        final decoded =
        jsonDecode(response.body) as Map<String, dynamic>;

        final waypoints =
        decoded['waypoints'] as List<dynamic>?;

        if (waypoints == null || waypoints.isEmpty) {
          continue;
        }

        final location =
        waypoints.first['location'] as List<dynamic>;

        final snapped = LatLng(
          (location[1] as num).toDouble(),
          (location[0] as num).toDouble(),
        );

        // Jangan menggeser titik dari dalam kampus
        // ke jalan di luar area kampus.
        if (_isInsidePolinela(rawPoint) &&
            !_isInsidePolinela(snapped)) {
          continue;
        }

        return snapped;
      } catch (_) {
        continue;
      }
    }

    // Jika snapping gagal, gunakan titik awal.
    return rawPoint;
  }

  // Routing melalui beberapa titik.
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
