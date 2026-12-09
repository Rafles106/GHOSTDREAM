import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/campus_spot_model.dart';
import '../models/ride_model.dart';
import '../services/ride_service.dart';
import '../services/routing_service.dart';
import '../services/tarif_service.dart';
import '../widgets/driver_search_dialog.dart';
import '../widgets/osm_map_widget.dart';
import 'detail_aktivitas_screen.dart';

class KonfirmasiPesananScreen extends StatefulWidget {
  final CampusSpot pickupSpot;
  final CampusSpot destinationSpot;
  final double? distanceMeters;
  final int? estimatedFare;
  final List<LatLng>? routePoints;

  const KonfirmasiPesananScreen({
    super.key,
    required this.pickupSpot,
    required this.destinationSpot,
    this.distanceMeters,
    this.estimatedFare,
    this.routePoints,
  });

  @override
  State<KonfirmasiPesananScreen> createState() =>
      _KonfirmasiPesananScreenState();
}

class _KonfirmasiPesananScreenState extends State<KonfirmasiPesananScreen> {
  final RideService _rideService = RideService();
  final TextEditingController _noteController = TextEditingController();

  RideType _selectedVehicle = RideType.poliRide;
  String _selectedPayment = 'Tunai (Bayar ke Driver)';
  bool _isSubmitting = false;
  bool _hasNavigated = false;

  EtaEstimate? _etaEstimate;
  bool _isLoadingEta = true;

  @override
  void initState() {
    super.initState();
    _loadEta();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadEta() async {
    setState(() => _isLoadingEta = true);
    try {
      final estimate = await RoutingService.estimateArrival(
        start: widget.pickupSpot.coordinate,
        end: widget.destinationSpot.coordinate,
      );
      if (!mounted) return;
      setState(() {
        _etaEstimate = estimate;
        _isLoadingEta = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingEta = false;
      });
    }
  }

  double get _effectiveDistanceMeters {
    if (widget.distanceMeters != null && widget.distanceMeters! > 0) {
      return widget.distanceMeters!;
    }
    if (widget.routePoints != null && widget.routePoints!.length >= 2) {
      final routeMeters = RideService.calculateRouteMeters(widget.routePoints!);
      if (routeMeters > 0) return routeMeters;
    }
    if (_etaEstimate != null && _etaEstimate!.distanceMeters > 0) {
      return _etaEstimate!.distanceMeters;
    }
    return 0.0;
  }

  int get _effectiveFare {
    if (widget.estimatedFare != null && widget.estimatedFare! > 0) {
      return widget.estimatedFare!;
    }
    return TarifService.hitungEstimasiBiaya(_effectiveDistanceMeters);
  }

  bool _isOrderAccepted(Map<String, dynamic>? data) {
    if (data == null) return false;

    final status =
    (data['status'] ?? 'menunggu').toString().trim().toLowerCase();
    final driverId = (data['driverId'] ?? '').toString().trim();
    final hasDriver = driverId.isNotEmpty;

    const activeStatuses = {
      'diterima',
      'menuju_jemput',
      'dalam_perjalanan',
    };

    return status != 'menunggu' &&
        status != 'dibatalkan' &&
        status != 'selesai' &&
        (hasDriver || activeStatuses.contains(status));
  }

  void _openTrackingOnce(BuildContext dialogContext, RideOrder order) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    final navigator = Navigator.of(context);
    if (Navigator.of(dialogContext).canPop()) {
      Navigator.of(dialogContext).pop();
    }
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => DetailAktivitasScreen(order: order),
      ),
    );
  }

  Future<void> _handlePlaceOrder() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _hasNavigated = false;
    });

    final int fareToSend = _effectiveFare;
    final double distToSend = _effectiveDistanceMeters;
    final List<LatLng>? routeToSend =
    (widget.routePoints != null && widget.routePoints!.length >= 2)
        ? widget.routePoints
        : null;

    try {
      final newOrder = await _rideService.createOrder(
        pickup: widget.pickupSpot.name,
        pickupCoord: widget.pickupSpot.coordinate,
        destination: widget.destinationSpot.name,
        destinationCoord: widget.destinationSpot.coordinate,
        type: _selectedVehicle,
        paymentMethod: _selectedPayment,
        pickupNote: _noteController.text.trim().isNotEmpty
            ? _noteController.text.trim()
            : null,
        distanceMeters: distToSend > 0 ? distToSend : null,
        customFare: fareToSend.toDouble(),
        routePoints: routeToSend,
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StreamBuilder<DocumentSnapshot>(
          stream: _rideService.watchOrder(newOrder.id),
          builder: (context, snapshot) {
            final rawData = snapshot.data?.data();
            final data = rawData is Map<String, dynamic> ? rawData : null;

            if (_isOrderAccepted(data)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _openTrackingOnce(dialogContext, newOrder);
              });
            }

            return DriverSearchDialog(
              onDriverFound: () => _openTrackingOnce(dialogContext, newOrder),
              onCancel: () async {
                await _rideService.cancelActiveOrder(
                  orderId: newOrder.id,
                  reason: 'Dibatalkan penumpang saat mencari driver',
                );
                if (!mounted) return;
                if (Navigator.of(dialogContext).canPop()) {
                  Navigator.of(dialogContext).pop();
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Pencarian driver dibatalkan.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            );
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuat pesanan: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final String formattedFare = TarifService.formatRupiah(_effectiveFare);
    final List<LatLng> effectiveRoute =
    (widget.routePoints != null && widget.routePoints!.isNotEmpty)
        ? widget.routePoints!
        : [widget.pickupSpot.coordinate, widget.destinationSpot.coordinate];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Konfirmasi Pemesanan',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          SizedBox(
            height: 220,
            width: double.infinity,
            child: OSMMapWidget(
              key: ValueKey(
                '${widget.pickupSpot.coordinate.latitude}_${widget.pickupSpot.coordinate.longitude}_${widget.destinationSpot.coordinate.latitude}_${widget.destinationSpot.coordinate.longitude}_${effectiveRoute.length}',
              ),
              pickupLocation: widget.pickupSpot.coordinate,
              destinationLocation: widget.destinationSpot.coordinate,
              routePoints: effectiveRoute,
              isInteractive: true,
              showRecenterButton: false,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildRouteSummaryCard(),
                  const SizedBox(height: 16),
                  const Text(
                    'Layanan Kendaraan',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildVehicleCard(
                    type: RideType.poliRide,
                    name: 'PoliRide',
                    desc: 'Motor Cepat Kampus Polinela • Rp 250 / 100 m',
                    price: formattedFare,
                    icon: Icons.two_wheeler_rounded,
                    color: const Color(0xFF0284C7),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Metode Pembayaran',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildPaymentDropdown(),
                  const SizedBox(height: 16),
                  const Text(
                    'Catatan Penjemputan (Opsional)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _noteController,
                    decoration: InputDecoration(
                      hintText:
                      'Contoh: Tunggu di depan lobi pakai jaket hitam',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF94A3B8),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildBottomBar(formattedFare),
        ],
      ),
    );
  }

  Widget _buildRouteSummaryCard() {
    final double meters = _effectiveDistanceMeters;
    final String? distanceText = meters > 0
        ? (meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(2)} km'
        : '${meters.round()} m')
        : null;

    final String etaDisplayText = _isLoadingEta
        ? 'Menghitung...'
        : (_etaEstimate != null
        ? '${_etaEstimate!.formattedText} (pukul ${_etaEstimate!.formattedClock})'
        : '-');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.radio_button_checked_rounded,
                color: Color(0xFF10B981),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.pickupSpot.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Container(
              height: 16,
              width: 2,
              color: const Color(0xFFCBD5E1),
            ),
          ),
          Row(
            children: [
              const Icon(
                Icons.location_on_rounded,
                color: Color(0xFFEF4444),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.destinationSpot.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Estimasi Waktu Tiba',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              Text(
                etaDisplayText,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F766E),
                ),
              ),
            ],
          ),
          if (distanceText != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Jarak Tempuh',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                Text(
                  distanceText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedPayment,
          isExpanded: true,
          items: const [
            DropdownMenuItem(
              value: 'Tunai (Bayar ke Driver)',
              child: Row(
                children: [
                  Icon(
                    Icons.money_rounded,
                    color: Color(0xFF10B981),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Tunai (Bayar ke Driver)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'QRIS Polinela',
              child: Row(
                children: [
                  Icon(
                    Icons.qr_code_scanner_rounded,
                    color: Color(0xFFF59E0B),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'QRIS Polinela',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedPayment = val);
          },
        ),
      ),
    );
  }

  Widget _buildBottomBar(String formattedFare) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Total Tarif Kampus',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
                Text(
                  formattedFare,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 20),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _handlePlaceOrder,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Text(
                    'Pesan Sekarang',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleCard({
    required RideType type,
    required String name,
    required String desc,
    required String price,
    required IconData icon,
    required Color color,
  }) {
    final isSel = _selectedVehicle == type;
    return InkWell(
      onTap: () => setState(() => _selectedVehicle = type),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSel ? color.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSel ? color : const Color(0xFFE2E8F0),
            width: isSel ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: color, size: 26),
                if (isSel)
                  Icon(Icons.check_circle_rounded, color: color, size: 18),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            Text(
              desc,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 6),
            Text(
              price,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}