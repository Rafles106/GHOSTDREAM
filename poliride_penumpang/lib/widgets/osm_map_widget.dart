import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class OSMMapWidget extends StatefulWidget {
  final LatLng initialCenter;
  final double initialZoom;
  final LatLng? pickupLocation;
  final LatLng? destinationLocation;
  final LatLng? driverLocation;
  final List<LatLng>? routePoints;
  final List<Marker>? additionalMarkers;
  final void Function(LatLng)? onTap;
  final bool isInteractive;
  final bool showRecenterButton;
  final MapController? mapController;

  const OSMMapWidget({
    super.key,
    this.initialCenter = const LatLng(-5.3578, 105.2335),
    this.initialZoom = 16.5,
    this.pickupLocation,
    this.destinationLocation,
    this.driverLocation,
    this.routePoints,
    this.additionalMarkers,
    this.onTap,
    this.isInteractive = true,
    this.showRecenterButton = true,
    this.mapController,
  });

  @override
  State<OSMMapWidget> createState() => _OSMMapWidgetState();
}

class _OSMMapWidgetState extends State<OSMMapWidget> {
  late final MapController _controller;
  late final bool _ownsController;
  LatLng? _currentUserLocation;

  static final LatLngBounds _polinelaBounds = LatLngBounds(
    const LatLng(-5.3700, 105.2200),
    const LatLng(-5.3450, 105.2500),
  );

  LatLng _clampToBounds(LatLng point) {
    final lat = point.latitude.clamp(
      _polinelaBounds.south,
      _polinelaBounds.north,
    );
    final lng = point.longitude.clamp(
      _polinelaBounds.west,
      _polinelaBounds.east,
    );
    return LatLng(lat, lng);
  }

  @override
  void initState() {
    super.initState();
    _ownsController = widget.mapController == null;
    _controller = widget.mapController ?? MapController();

    if (widget.pickupLocation == null && widget.driverLocation == null) {
      _loadUserLocation();
    } else if (widget.pickupLocation != null &&
        widget.destinationLocation != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitPickupAndDestination();
      });
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadUserLocation() async {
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

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      if (!mounted) return;
      final gpsLatLng = LatLng(position.latitude, position.longitude);
      setState(() {
        _currentUserLocation = gpsLatLng;
      });

      if (_polinelaBounds.contains(gpsLatLng) && widget.pickupLocation == null) {
        _controller.move(gpsLatLng, widget.initialZoom);
      }
    } catch (_) {}
  }

  void _fitPickupAndDestination() {
    if (!mounted) return;
    final safePickup = _clampToBounds(widget.pickupLocation!);
    final safeDest = _clampToBounds(widget.destinationLocation!);

    if (safePickup == safeDest) {
      _controller.move(safePickup, 17.0);
      return;
    }

    final points = <LatLng>[
      safePickup,
      safeDest,
      if (widget.routePoints != null)
        ...widget.routePoints!.map(_clampToBounds),
    ];

    final bounds = LatLngBounds.fromPoints(points);
    final renderBox = context.findRenderObject() as RenderBox?;
    final height =
    (renderBox != null && renderBox.hasSize) ? renderBox.size.height : 300.0;

    final verticalPad = height < 280 ? 32.0 : 120.0;

    try {
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: EdgeInsets.fromLTRB(40, verticalPad, 40, verticalPad),
        ),
      );
    } catch (_) {
      final midLat = (safePickup.latitude + safeDest.latitude) / 2;
      final midLng = (safePickup.longitude + safeDest.longitude) / 2;
      _controller.move(LatLng(midLat, midLng), 16.0);
    }
  }

  @override
  void didUpdateWidget(covariant OSMMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.driverLocation != null &&
        widget.driverLocation != oldWidget.driverLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.move(
          _clampToBounds(widget.driverLocation!),
          _controller.camera.zoom,
        );
      });
      return;
    }

    final pickupChanged = widget.pickupLocation != null &&
        widget.pickupLocation != oldWidget.pickupLocation;
    final destChanged = widget.destinationLocation != null &&
        widget.destinationLocation != oldWidget.destinationLocation;
    final routeChanged = widget.routePoints != oldWidget.routePoints;

    if (pickupChanged || destChanged || routeChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.pickupLocation != null && widget.destinationLocation != null) {
          _fitPickupAndDestination();
        } else if (pickupChanged) {
          _controller.move(_clampToBounds(widget.pickupLocation!), 17.0);
        } else if (destChanged) {
          _controller.move(_clampToBounds(widget.destinationLocation!), 17.0);
        }
      });
    }
  }

  void _recenter() {
    if (widget.driverLocation != null) {
      _controller.move(_clampToBounds(widget.driverLocation!), 17.0);
    } else if (widget.pickupLocation != null &&
        widget.destinationLocation != null) {
      _fitPickupAndDestination();
    } else if (widget.pickupLocation != null) {
      _controller.move(_clampToBounds(widget.pickupLocation!), 17.0);
    } else if (_currentUserLocation != null &&
        _polinelaBounds.contains(_currentUserLocation!)) {
      _controller.move(_currentUserLocation!, widget.initialZoom);
    } else {
      _controller.move(_clampToBounds(widget.initialCenter), widget.initialZoom);
    }
  }

  bool _isSamePoint(LatLng a, LatLng b) {
    return (a.latitude - b.latitude).abs() < 1e-6 &&
        (a.longitude - b.longitude).abs() < 1e-6;
  }

  List<LatLng> _buildCleanRoutePoints() {
    final raw = widget.routePoints;
    if (raw == null || raw.isEmpty) {
      if (widget.pickupLocation != null && widget.destinationLocation != null) {
        return [widget.pickupLocation!, widget.destinationLocation!];
      }
      return const [];
    }

    final result = <LatLng>[];
    if (widget.pickupLocation != null &&
        !_isSamePoint(widget.pickupLocation!, raw.first)) {
      result.add(widget.pickupLocation!);
    }

    for (final pt in raw) {
      if (result.isEmpty || !_isSamePoint(result.last, pt)) {
        result.add(pt);
      }
    }

    if (widget.destinationLocation != null &&
        (result.isEmpty ||
            !_isSamePoint(result.last, widget.destinationLocation!))) {
      result.add(widget.destinationLocation!);
    }

    return result;
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[];

    if (widget.pickupLocation != null) {
      markers.add(
        Marker(
          point: widget.pickupLocation!,
          width: 38,
          height: 38,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF10B981),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Icon(
              Icons.person_pin_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      );
    }

    if (widget.destinationLocation != null) {
      markers.add(
        Marker(
          point: widget.destinationLocation!,
          width: 38,
          height: 38,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Icon(
              Icons.location_on_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      );
    }

    if (widget.driverLocation != null) {
      markers.add(
        Marker(
          point: widget.driverLocation!,
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Icon(
              Icons.two_wheeler_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      );
    }

    if (widget.additionalMarkers != null) {
      markers.addAll(widget.additionalMarkers!);
    }

    final cleanRoute = _buildCleanRoutePoints();
    final polylines = <Polyline>[
      if (cleanRoute.length >= 2)
        Polyline(
          points: cleanRoute,
          strokeWidth: 5.0,
          color: const Color(0xFF0284C7),
        ),
    ];

    final effectiveInitialCenter = _clampToBounds(
      widget.pickupLocation ??
          widget.driverLocation ??
          _currentUserLocation ??
          widget.initialCenter,
    );

    return ColoredBox(
      color: const Color(0xFFE2E8F0),
      child: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: effectiveInitialCenter,
              initialZoom: widget.initialZoom,
              minZoom: 14.0,
              maxZoom: 19.0,
              cameraConstraint: CameraConstraint.contain(
                bounds: _polinelaBounds,
              ),
              interactionOptions: InteractionOptions(
                flags: widget.isInteractive
                    ? InteractiveFlag.all
                    : InteractiveFlag.none,
              ),
              onTap: widget.onTap != null
                  ? (tapPosition, point) => widget.onTap!(point)
                  : null,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                fallbackUrl:
                'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.poliride.penumpang',
                maxZoom: 19,
                keepBuffer: 6,
                panBuffer: 1,
              ),
              if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
              MarkerLayer(markers: markers),
            ],
          ),
          Positioned(
            bottom: 6,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 9, color: Color(0xFF475569)),
              ),
            ),
          ),
          if (widget.showRecenterButton && widget.isInteractive)
            Positioned(
              bottom: 175,
              right: 16,
              child: Material(
                color: Colors.white,
                elevation: 4,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _recenter,
                  child: const Padding(
                    padding: EdgeInsets.all(11),
                    child: Icon(
                      Icons.my_location_rounded,
                      color: Color(0xFF0284C7),
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}