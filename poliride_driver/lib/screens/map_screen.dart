import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class PolirideMapScreen extends StatefulWidget {
  const PolirideMapScreen({Key? key}) : super(key: key);

  @override
  State<PolirideMapScreen> createState() => _PolirideMapScreenState();
}

class _PolirideMapScreenState extends State<PolirideMapScreen> {
  final MapController _mapController = MapController();

  // Titik tengah kawasan Polinela, Bandar Lampung (sebagai fallback awal)
  static const LatLng _polinelaCenter = LatLng(-5.3578, 105.2335);

  // Batas kotak area operasional (Polinela & sekitar Rajabasa)
  static final LatLngBounds _polinelaBounds = LatLngBounds(
    const LatLng(-5.3660, 105.2250), // Sudut Barat Daya (Kiri Bawah)
    const LatLng(-5.3490, 105.2420), // Sudut Timur Laut (Kanan Atas)
  );

  LatLng _currentLocation = _polinelaCenter;
  bool _isLoadingLocation = true;
  String _locationStatus = 'Mengambil lokasi GPS...';

  @override
  void initState() {
    super.initState();
    _loadCurrentLocation();
  }

  Future<void> _loadCurrentLocation() async {
    if (!mounted) return;
    setState(() {
      _isLoadingLocation = true;
      _locationStatus = 'Mengambil lokasi GPS...';
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _isLoadingLocation = false;
          _locationStatus = 'GPS mati — memakai titik default Polinela';
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _isLoadingLocation = false;
          _locationStatus = 'Izin lokasi belum diberikan — memakai titik default';
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (!mounted) return;
      final gpsLatLng = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentLocation = gpsLatLng;
        _isLoadingLocation = false;
        _locationStatus = 'Lokasi GPS aktif';
      });

      _mapController.move(gpsLatLng, 16.5);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingLocation = false;
        _locationStatus = 'Gagal membaca GPS — memakai titik default Polinela';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Peta Poliride',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.blue[900],
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            onPressed: _loadCurrentLocation,
            tooltip: 'Perbarui Lokasi GPS',
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. Komponen Utama OpenStreetMap
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentLocation,
              initialZoom: 16.5,
              minZoom: 15.0,
              maxZoom: 19.0,
              // Mengunci area peta agar tetap di sekitar kampus
              cameraConstraint: CameraConstraint.contain(
                bounds: _polinelaBounds,
              ),
            ),
            children: [
              // Lapisan visual gambar peta dari OpenStreetMap
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.poliride.app',
              ),
              // Marker posisi saat ini (GPS asli atau fallback Polinela)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _currentLocation,
                    width: 80,
                    height: 80,
                    child: const Icon(
                      Icons.location_pin,
                      size: 45,
                      color: Colors.red,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 2. Panel Informasi Area & Status GPS di Atas Peta
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    _isLoadingLocation
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.info_outline, color: Colors.blue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Area Aktif: Kampus Polinela & Sekitar Rajabasa',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _locationStatus,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}