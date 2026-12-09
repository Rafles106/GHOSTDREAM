import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/campus_spot_model.dart';
import '../models/pickup_point.dart';
import '../services/routing_service.dart';
import '../services/tarif_service.dart';
import '../widgets/osm_map_widget.dart';
import 'konfirmasi_pesanan_screen.dart';

class TitikJemputScreen extends StatefulWidget {
  final CampusSpot? preselectedDestination;

  const TitikJemputScreen({super.key, this.preselectedDestination});

  @override
  State<TitikJemputScreen> createState() => _TitikJemputScreenState();
}

class _TitikJemputScreenState extends State<TitikJemputScreen> {
  static const LatLng _defaultPolinelaCoord = LatLng(-5.3578, 105.2335);

  late final List<CampusSpot> _campusSpots;
  late CampusSpot _pickupSpot;
  late CampusSpot _destinationSpot;
  bool _isSelectingPickup = false;

  List<LatLng> _routePoints = [];
  double? _distanceMeters;
  double? _durationSeconds;
  String? _etaText;
  String? _etaClock;
  bool _isLoadingRoute = false;

  @override
  void initState() {
    super.initState();

    _campusSpots = List<CampusSpot>.generate(kPolinelaLocations.length, (index) {
      final CampusLocation loc = kPolinelaLocations[index];
      final numLabel = (index + 1).toString().padLeft(2, '0');
      return CampusSpot(
        id: 'POL-$numLabel',
        name: loc.name,
        category: 'Titik Jemput Polinela',
        description: 'Koordinat: ${loc.coordinatesLabel}',
        coordinate: LatLng(loc.lat, loc.lng),
      );
    });

    if (_campusSpots.isEmpty) {
      const fallback = CampusSpot(
        id: 'POL-00',
        name: 'Kampus Polinela',
        category: 'Titik Jemput Polinela',
        description: 'Koordinat: -5.357800, 105.233500',
        coordinate: _defaultPolinelaCoord,
      );
      _pickupSpot = fallback;
      _destinationSpot = widget.preselectedDestination ?? fallback;
      return;
    }

    _pickupSpot = _campusSpots.firstWhere(
          (s) => s.name.toLowerCase().contains('perpustakaan'),
      orElse: () => _campusSpots.first,
    );

    _destinationSpot = widget.preselectedDestination ??
        _campusSpots.firstWhere(
              (s) => s.name.toLowerCase().contains('gkb'),
          orElse: () =>
          _campusSpots.length > 1 ? _campusSpots[1] : _campusSpots.first,
        );

    _loadRoadRoute();
  }

  bool get _isSameLocation {
    return _pickupSpot.id == _destinationSpot.id ||
        (_pickupSpot.coordinate.latitude == _destinationSpot.coordinate.latitude &&
            _pickupSpot.coordinate.longitude ==
                _destinationSpot.coordinate.longitude);
  }

  Future<void> _loadRoadRoute() async {
    if (_isSameLocation) {
      if (!mounted) return;
      setState(() {
        _routePoints = [];
        _distanceMeters = null;
        _durationSeconds = null;
        _etaText = null;
        _etaClock = null;
        _isLoadingRoute = false;
      });
      return;
    }

    setState(() => _isLoadingRoute = true);

    final result = await RoutingService.getRoadRoute(
      _pickupSpot.coordinate,
      _destinationSpot.coordinate,
    );

    String? computedEtaText;
    String? computedEtaClock;
    try {
      final eta = await RoutingService.estimateArrival(
        start: _pickupSpot.coordinate,
        end: _destinationSpot.coordinate,
      );
      computedEtaText = eta.formattedText;
      computedEtaClock = eta.formattedClock;
    } catch (_) {
      if (result.durationSeconds > 0) {
        final mins = (result.durationSeconds / 60).ceil().clamp(1, 180);
        final arrival = DateTime.now().add(Duration(minutes: mins));
        computedEtaText = mins <= 1 ? 'Kurang dari 1 menit' : '~$mins menit';
        computedEtaClock =
        '${arrival.hour.toString().padLeft(2, '0')}.${arrival.minute.toString().padLeft(2, '0')}';
      }
    }

    if (!mounted) return;

    setState(() {
      _routePoints = result.points;
      _distanceMeters = result.distanceMeters;
      _durationSeconds = result.durationSeconds;
      _etaText = computedEtaText;
      _etaClock = computedEtaClock;
      _isLoadingRoute = false;
    });
  }

  void _swapLocations() {
    setState(() {
      final temp = _pickupSpot;
      _pickupSpot = _destinationSpot;
      _destinationSpot = temp;
    });
    _loadRoadRoute();
  }

  Future<void> _onMapTap(LatLng rawPoint) async {
    setState(() => _isLoadingRoute = true);
    final point = await RoutingService.snapToNearestRoad(rawPoint);
    if (!mounted) return;

    setState(() {
      if (_isSelectingPickup) {
        _pickupSpot = CampusSpot(
          id: 'CUSTOM-PICKUP',
          name: 'Titik Jemput di Peta',
          category: 'Kustom',
          description:
          'Koordinat terpilih (${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)})',
          coordinate: point,
        );
      } else {
        _destinationSpot = CampusSpot(
          id: 'CUSTOM-DEST',
          name: 'Titik Tujuan di Peta',
          category: 'Kustom',
          description:
          'Koordinat terpilih (${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)})',
          coordinate: point,
        );
      }
    });
    _loadRoadRoute();
  }

  void _selectSpotFromSheet(bool isPickup) {
    String query = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredSpots = query.trim().isEmpty
                ? _campusSpots
                : _campusSpots
                .where(
                  (s) => s.name
                  .toLowerCase()
                  .contains(query.trim().toLowerCase()),
            )
                .toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.65,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isPickup
                          ? 'Pilih Titik Penjemputan (${filteredSpots.length} titik)'
                          : 'Pilih Titik Tujuan (${filteredSpots.length} titik)',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (value) => setModalState(() => query = value),
                      decoration: InputDecoration(
                        hintText:
                        'Cari titik di Polinela (misal: GKB, Akademik, Kantin QB)...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        itemCount: filteredSpots.length,
                        separatorBuilder: (context, index) =>
                        const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final spot = filteredSpots[index];
                          final isSel = isPickup
                              ? spot.id == _pickupSpot.id
                              : spot.id == _destinationSpot.id;

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isPickup
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFEE2E2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isPickup
                                    ? Icons.person_pin_circle_rounded
                                    : Icons.location_on_rounded,
                                color: isPickup
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444),
                                size: 20,
                              ),
                            ),
                            title: Text(
                              spot.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight:
                                isSel ? FontWeight.bold : FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            subtitle: Text(
                              spot.description,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            trailing: isSel
                                ? const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF0284C7),
                            )
                                : null,
                            onTap: () {
                              setState(() {
                                if (isPickup) {
                                  _pickupSpot = spot;
                                } else {
                                  _destinationSpot = spot;
                                }
                              });
                              Navigator.pop(context);
                              _loadRoadRoute();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _proceedToOrder() {
    if (_isSameLocation) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Titik jemput dan tujuan tidak boleh sama!'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final int computedFare = TarifService.hitungEstimasiBiaya(_distanceMeters);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => KonfirmasiPesananScreen(
          pickupSpot: _pickupSpot,
          destinationSpot: _destinationSpot,
          distanceMeters: _distanceMeters,
          estimatedFare: computedFare,
          routePoints: _routePoints,
        ),
      ),
    );
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  String _formatDuration(double seconds) {
    if (seconds <= 0) return '-';
    final minutes = (seconds / 60).ceil();
    return '$minutes mnt';
  }

  String _buildEtaLabel() {
    if (_etaText != null && _etaText!.isNotEmpty) {
      return (_etaClock != null && _etaClock!.isNotEmpty)
          ? '$_etaText (pukul $_etaClock)'
          : _etaText!;
    }
    return _formatDuration(_durationSeconds ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final int estimatedFare = TarifService.hitungEstimasiBiaya(_distanceMeters);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'Pilih Titik Jemput & Tujuan',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: OSMMapWidget(
              key: ValueKey(
                '${_pickupSpot.coordinate.latitude}_${_pickupSpot.coordinate.longitude}_${_destinationSpot.coordinate.latitude}_${_destinationSpot.coordinate.longitude}_${_routePoints.length}',
              ),
              pickupLocation: _pickupSpot.coordinate,
              destinationLocation: _destinationSpot.coordinate,
              routePoints: _routePoints,
              onTap: _onMapTap,
            ),
          ),
          Positioned(
            top: 12,
            left: 14,
            right: 14,
            child: Card(
              elevation: 4,
              shadowColor: Colors.black.withValues(alpha: 0.15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    InkWell(
                      onTap: () {
                        setState(() => _isSelectingPickup = true);
                        _selectSpotFromSheet(true);
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Titik Penjemputan',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  _pickupSpot.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Color(0xFF64748B),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() => _isSelectingPickup = false);
                        _selectSpotFromSheet(false);
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Titik Tujuan',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  _destinationSpot.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.swap_vert_rounded,
                              color: Color(0xFF0284C7),
                            ),
                            onPressed: _swapLocations,
                            tooltip: 'Tukar Lokasi',
                          ),
                        ],
                      ),
                    ),
                    if (_isLoadingRoute) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ] else if (_distanceMeters != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Jarak jalan: ${_formatDistance(_distanceMeters!)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                          Text(
                            'Estimasi tiba: ${_buildEtaLabel()}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0F766E),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Estimasi Biaya (Rp 250 / 100 m)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                          Text(
                            TarifService.formatRupiah(estimatedFare),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 20,
            left: 16,
            right: 16,
            child: Card(
              elevation: 6,
              shadowColor: Colors.black.withValues(alpha: 0.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _campusSpots.map((spot) {
                          final isDest = spot.id == _destinationSpot.id;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(spot.name),
                              selected: isDest,
                              selectedColor: const Color(0xFFE0F2FE),
                              onSelected: (val) {
                                if (val) {
                                  setState(() => _destinationSpot = spot);
                                  _loadRoadRoute();
                                }
                              },
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                isDest ? FontWeight.bold : FontWeight.normal,
                                color: isDest
                                    ? const Color(0xFF0284C7)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _proceedToOrder,
                        icon: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'Lanjut Konfirmasi Pesanan',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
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