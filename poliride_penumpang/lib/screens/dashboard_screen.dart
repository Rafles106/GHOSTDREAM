import 'package:flutter/material.dart';
import '../services/ride_service.dart';
import 'akun_screen.dart';
import 'aktivitas_screen.dart';
import 'beranda_screen.dart';

class DashboardScreen extends StatefulWidget {
  final int initialTab;

  const DashboardScreen({super.key, this.initialTab = 0});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late int _currentIndex;
  final RideService _rideService = RideService();
  bool _hasViewedAktivitas = false;
  Object? _lastActiveOrderRef;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab.clamp(0, 2);
    _lastActiveOrderRef = _rideService.activeOrder;
    if (_currentIndex == 1) {
      _hasViewedAktivitas = true;
    }
    _rideService.addListener(_onRideChanged);
  }

  @override
  void dispose() {
    _rideService.removeListener(_onRideChanged);
    super.dispose();
  }

  void _onRideChanged() {
    if (!mounted) return;
    final currentOrder = _rideService.activeOrder;
    setState(() {
      if (currentOrder == null) {
        _lastActiveOrderRef = null;
        _hasViewedAktivitas = false;
      } else if (!identical(currentOrder, _lastActiveOrderRef)) {
        _lastActiveOrderRef = currentOrder;
        _hasViewedAktivitas = _currentIndex == 1;
      }
    });
  }

  void _onSelectTab(int idx) {
    final targetIndex = idx.clamp(0, 2);
    setState(() {
      _currentIndex = targetIndex;
      if (targetIndex == 1) {
        _hasViewedAktivitas = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final showAktivitasBadge =
        _rideService.activeOrder != null && !_hasViewedAktivitas;

    final pages = [
      BerandaScreen(
        onSelectTab: _onSelectTab,
      ),
      const AktivitasScreen(),
      AkunScreen(
        onSelectTab: _onSelectTab,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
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
        child: NavigationBar(
          selectedIndex: _currentIndex,
          backgroundColor: Colors.white,
          elevation: 0,
          indicatorColor: const Color(0xFFE0F2FE),
          onDestinationSelected: _onSelectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: Color(0xFF0284C7)),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: showAktivitasBadge,
                label: const Text('1'),
                backgroundColor: const Color(0xFF10B981),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: showAktivitasBadge,
                label: const Text('1'),
                backgroundColor: const Color(0xFF10B981),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: Color(0xFF0284C7),
                ),
              ),
              label: 'Aktivitas',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: Color(0xFF0284C7)),
              label: 'Akun',
            ),
          ],
        ),
      ),
    );
  }
}