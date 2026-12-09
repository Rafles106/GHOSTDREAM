import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/driver_model.dart';
import '../services/notification_service.dart';
import 'map_screen.dart';

class BerandaScreen extends StatefulWidget {
  final DriverModel driver;
  final VoidCallback? onAcceptOrder;
  final ValueChanged<bool>? onToggleOnline;
  final VoidCallback? onOpenProfile;

  const BerandaScreen({
    super.key,
    required this.driver,
    this.onAcceptOrder,
    this.onToggleOnline,
    this.onOpenProfile,
  });

  @override
  State<BerandaScreen> createState() => _BerandaScreenState();
}

class _BerandaScreenState extends State<BerandaScreen> {
  late bool _isOnline;

  // Koordinat simulasi driver di area kampus Polinela
  static const LatLng _driverPos = LatLng(-5.3578, 105.2335);

  @override
  void initState() {
    super.initState();
    _isOnline = widget.driver.isOnline;
    NotificationService.instance.setDriverOnlineStatus(_isOnline);
  }

  @override
  void didUpdateWidget(BerandaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.driver.isOnline != oldWidget.driver.isOnline) {
      setState(() {
        _isOnline = widget.driver.isOnline;
      });
      NotificationService.instance.setDriverOnlineStatus(_isOnline);
    }
  }

  void _handleToggleOnline(bool value) {
    setState(() {
      _isOnline = value;
    });
    NotificationService.instance.setDriverOnlineStatus(value);
    if (widget.onToggleOnline != null) {
      widget.onToggleOnline!(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. STATUS DRIVER CARD (AKTIF / OFFLINE) - PALING ATAS
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isOnline
                    ? const Color(0xFFBBF7D0)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _isOnline
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFF1F5F9),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isOnline
                        ? Icons.two_wheeler_rounded
                        : Icons.pause_circle_outline_rounded,
                    color: _isOnline
                        ? const Color(0xFF15803D)
                        : const Color(0xFF64748B),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _isOnline ? 'Aktif' : 'Offline',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _isOnline
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isOnline ? '(Siap Terima Order)' : '(Istirahat)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Area Siaga: GKB, Rektorat, GSG Kampus',
                        style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isOnline,
                  activeTrackColor: const Color(0xFF86EFAC),
                  activeThumbColor: const Color(0xFF16A34A),
                  onChanged: _handleToggleOnline,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. PETA OPERASIONAL KAMPUS (OPENSTREETMAP) - DI TENGAH
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Peta Operasional Kampus',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const PolirideMapScreen(),
                    ),
                  );
                },
                child: const Text(
                  'Perbesar Peta →',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Container(
            height: 180,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  FlutterMap(
                    options: const MapOptions(
                      initialCenter: _driverPos,
                      initialZoom: 16.2,
                      minZoom: 14.0,
                      maxZoom: 18.0,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.poliride.driver',
                      ),
                      const MarkerLayer(
                        markers: [
                          Marker(
                            point: _driverPos,
                            width: 44,
                            height: 44,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xFF0284C7),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.two_wheeler,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.my_location,
                            size: 14,
                            color: Color(0xFF0284C7),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Lokasi Anda: Sekitar Gedung GKB',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 3. AREA SERING DIKUNJUNGI (DESAIN BARU YANG LEBIH MENARIK) - PALING BAWAH
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.trending_up_rounded,
                    color: Color(0xFF0284C7),
                    size: 20,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Area Sering Dikunjungi',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Live Kampus',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0369A1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Column(
            children: [
              _buildModernAreaCard(
                title: 'Area Gedung Kuliah Bersama (GKB)',
                desc: '15+ order/jam • Jam bubar kelas ramai',
                level: 'Sangat Padat',
                levelColor: const Color(0xFFDC2626),
                levelBg: const Color(0xFFFEE2E2),
                iconBg: const Color(0xFFFEE2E2),
                iconColor: const Color(0xFFDC2626),
                iconData: Icons.school_rounded,
              ),
              const SizedBox(height: 10),
              _buildModernAreaCard(
                title: 'Gedung GSG & Kantin Perikanan',
                desc: '8+ order/jam • Antrian istirahat makan siang',
                level: 'Ramai',
                levelColor: const Color(0xFFD97706),
                levelBg: const Color(0xFFFEF3C7),
                iconBg: const Color(0xFFFEF3C7),
                iconColor: const Color(0xFFD97706),
                iconData: Icons.restaurant_rounded,
              ),
              const SizedBox(height: 10),
              _buildModernAreaCard(
                title: 'Gerbang Depan & Rektorat',
                desc: '4+ order/jam • Akses keluar masuk utama',
                level: 'Normal',
                levelColor: const Color(0xFF16A34A),
                levelBg: const Color(0xFFDCFCE7),
                iconBg: const Color(0xFFDCFCE7),
                iconColor: const Color(0xFF16A34A),
                iconData: Icons.domain_rounded,
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // Desain Kartu Area Sering Dikunjungi yang Lebih Menarik
  Widget _buildModernAreaCard({
    required String title,
    required String desc,
    required String level,
    required Color levelColor,
    required Color levelBg,
    required Color iconBg,
    required Color iconColor,
    required IconData iconData,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(iconData, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: levelBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              level,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: levelColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}