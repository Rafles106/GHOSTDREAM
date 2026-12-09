import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/driver_model.dart';
import '../services/notification_service.dart';
import '../widgets/poliride_brand.dart';
import 'akun_screen.dart';
import 'beranda_screen.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'notifikasi_screen.dart';
import 'penghasilan_screen.dart';
import 'pesanan_screen.dart';

class DashboardScreen extends StatefulWidget {
  final DriverModel? driver;

  const DashboardScreen({super.key, this.driver});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late DriverModel currentDriver;
  late final Stream<QuerySnapshot> _pendingOrdersStream;
  int _currentNavIndex = 0;
  String _profileBase64 = '';
  bool _isLoggingOut = false;

  int _bellBadgeCount = 0;
  int _orderTabBadgeCount = 0;

  StreamSubscription<QuerySnapshot>? _ordersSub;
  StreamSubscription<DocumentSnapshot>? _driverDocSub;
  StreamSubscription<QuerySnapshot>? _driverStatsOrdersSub;

  OverlayEntry? _topBannerEntry;
  Timer? _bannerAutoDismissTimer;
  bool _isInitialSnapshot = true;
  final Set<String> _shownOrderKeys = {};
  final Set<String> _seenChatKeys = {};

  @override
  void initState() {
    super.initState();
    currentDriver = widget.driver ?? const DriverModel();
    NotificationService.instance.setDriverOnlineStatus(currentDriver.isOnline);
    _pendingOrdersStream = FirebaseFirestore.instance
        .collection('orders')
        .where('status', isEqualTo: 'menunggu')
        .snapshots();
    _startInAppTopAlertListener();
    _startDriverMetricsSync();
  }

  @override
  void dispose() {
    _ordersSub?.cancel();
    _driverDocSub?.cancel();
    _driverStatsOrdersSub?.cancel();
    _removeTopBanner();
    super.dispose();
  }

  void _onSelectTab(int index) {
    setState(() {
      _currentNavIndex = index;
      if (index == 1) {
        _orderTabBadgeCount = 0;
      }
    });
  }

  void _startDriverMetricsSync() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? currentDriver.id;
    if (uid.isEmpty) return;

    int acceptedFromDoc = 0;
    int rejectedFromDoc = 0;
    int completedFromDoc = currentDriver.totalTrips;
    double ratingFromDoc = currentDriver.rating;

    int completedFromOrders = 0;
    int activeOrAcceptedFromOrders = 0;
    double ratedSum = 0.0;
    int ratedCount = 0;

    void recomputeDriverMetrics() {
      if (!mounted || _isLoggingOut) return;
      final totalTrips = completedFromDoc > completedFromOrders
          ? completedFromDoc
          : completedFromOrders;

      final acceptedTotal = acceptedFromDoc > activeOrAcceptedFromOrders
          ? acceptedFromDoc
          : activeOrAcceptedFromOrders;
      final cleanRejected = rejectedFromDoc < 0 ? 0 : rejectedFromDoc;
      final offeredTotal = acceptedTotal + cleanRejected;

      final double acceptanceRate = offeredTotal > 0
          ? double.parse(
        ((acceptedTotal / offeredTotal) * 100)
            .clamp(0, 100)
            .toStringAsFixed(1),
      )
          : 100.0;

      final double effectiveRating = ratedCount > 0
          ? double.parse((ratedSum / ratedCount).toStringAsFixed(1))
          : (ratingFromDoc > 0 ? ratingFromDoc : 5.0);

      setState(() {
        currentDriver = currentDriver.copyWith(
          id: uid,
          totalTrips: totalTrips,
          acceptanceRate: acceptanceRate,
          rating: effectiveRating,
        );
      });
    }

    _driverDocSub = FirebaseFirestore.instance
        .collection('drivers')
        .doc(uid)
        .snapshots()
        .listen((doc) {
      if (_isLoggingOut) return;
      final data = doc.data();
      if (!doc.exists || data == null) {
        _performLogout();
        return;
      }

      final statusFromDb =
      (data['status'] ?? 'Pending').toString().trim().toLowerCase();
      if (statusFromDb != 'aktif') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Akun Anda dinonaktifkan atau belum terverifikasi oleh Admin.',
              ),
              backgroundColor: Color(0xFFDC2626),
            ),
          );
        }
        _performLogout();
        return;
      }

      acceptedFromDoc = (data['acceptedOrdersCount'] as num?)?.toInt() ?? 0;
      rejectedFromDoc = (data['rejectedOrdersCount'] as num?)?.toInt() ?? 0;
      completedFromDoc = (data['totalTrips'] as num?)?.toInt() ??
          (data['completedOrdersCount'] as num?)?.toInt() ??
          completedFromDoc;
      ratingFromDoc = (data['rating'] as num?)?.toDouble() ?? ratingFromDoc;

      final nameFromDb = (data['name'] ?? '').toString().trim();
      final mitraIdFromDb = (data['mitraId'] ?? '').toString().trim();
      final phoneFromDb = (data['phone'] ?? '').toString().trim();
      final vehicleModelFromDb = (data['vehicleModel'] ?? '').toString().trim();
      final vehiclePlateFromDb =
      (data['plateNumber'] ?? data['vehiclePlate'] ?? '').toString().trim();
      final vehicleTaxFromDb = (data['vehicleTaxDate'] ?? '').toString().trim();
      final isOnlineFromDb = data['isOnline'] == true;
      final photoFromDb = (data['profilePicture'] ??
          data['photoBase64'] ??
          data['avatarBase64'] ??
          '')
          .toString();

      NotificationService.instance.setDriverOnlineStatus(isOnlineFromDb);

      setState(() {
        _profileBase64 = photoFromDb;
        currentDriver = currentDriver.copyWith(
          id: uid,
          name: nameFromDb.isNotEmpty ? nameFromDb : currentDriver.name,
          mitraId:
          mitraIdFromDb.isNotEmpty ? mitraIdFromDb : currentDriver.mitraId,
          phone: phoneFromDb.isNotEmpty ? phoneFromDb : currentDriver.phone,
          vehicleModel: vehicleModelFromDb.isNotEmpty
              ? vehicleModelFromDb
              : currentDriver.vehicleModel,
          vehiclePlate: vehiclePlateFromDb.isNotEmpty
              ? vehiclePlateFromDb
              : currentDriver.vehiclePlate,
          vehicleTaxDate: vehicleTaxFromDb.isNotEmpty
              ? vehicleTaxFromDb
              : currentDriver.vehicleTaxDate,
          isOnline: isOnlineFromDb,
        );
      });

      recomputeDriverMetrics();
    });

    _driverStatsOrdersSub = FirebaseFirestore.instance
        .collection('orders')
        .where('driverId', isEqualTo: uid)
        .snapshots()
        .listen((snap) {
      if (_isLoggingOut) return;
      int completed = 0;
      int acceptedOrActive = 0;
      double sumRating = 0.0;
      int countRating = 0;

      for (final d in snap.docs) {
        final data = d.data();
        final status = (data['status'] ?? '').toString().toLowerCase();
        if (status == 'diterima' ||
            status == 'menuju_jemput' ||
            status == 'dalam_perjalanan' ||
            status == 'selesai') {
          acceptedOrActive++;
        }
        if (status == 'selesai') {
          completed++;
        }
        final r = (data['rating'] ?? data['driverRating']);
        if (r is num && r > 0) {
          sumRating += r.toDouble();
          countRating++;
        }
      }

      completedFromOrders = completed;
      activeOrAcceptedFromOrders = acceptedOrActive;
      ratedSum = sumRating;
      ratedCount = countRating;

      recomputeDriverMetrics();
    });
  }

  void _removeTopBanner() {
    _bannerAutoDismissTimer?.cancel();
    _bannerAutoDismissTimer = null;
    _topBannerEntry?.remove();
    _topBannerEntry = null;
  }

  void _triggerAlertFeedback() {
    try {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 140), () {
        HapticFeedback.vibrate();
      });
    } catch (_) {}
  }

  void _startInAppTopAlertListener() {
    _ordersSub = FirebaseFirestore.instance
        .collection('orders')
        .snapshots()
        .listen((snapshot) {
      if (!mounted || _isLoggingOut) return;

      final uid = FirebaseAuth.instance.currentUser?.uid ?? currentDriver.id;

      if (_isInitialSnapshot) {
        _isInitialSnapshot = false;
        int initialPending = 0;
        for (final doc in snapshot.docs) {
          final data = doc.data();
          final status = (data['status'] ?? '').toString().toLowerCase();
          if (status == 'menunggu' || status == 'pending') {
            _shownOrderKeys.add('${doc.id}_$status');
            initialPending++;
          }
          final lastMsg = (data['lastMessage'] ?? '').toString();
          if (lastMsg.isNotEmpty) {
            _seenChatKeys.add('${doc.id}_$lastMsg');
          }
        }
        if (mounted && initialPending > 0 && _currentNavIndex != 1) {
          setState(() {
            _orderTabBadgeCount = initialPending;
          });
        }
        return;
      }

      for (final change in snapshot.docChanges) {
        if (change.type != DocumentChangeType.added &&
            change.type != DocumentChangeType.modified) {
          continue;
        }

        final doc = change.doc;
        final data = doc.data() as Map<String, dynamic>? ?? {};
        final status = (data['status'] ?? '').toString().toLowerCase();
        final assignedDriverId = (data['driverId'] ?? '').toString();
        final passengerName =
        (data['passengerName'] ?? 'Penumpang PoliRide').toString();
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

        final orderKey = '${doc.id}_$status';
        if ((status == 'menunggu' || status == 'pending') &&
            !_shownOrderKeys.contains(orderKey)) {
          _shownOrderKeys.add(orderKey);

          if (!currentDriver.isOnline) {
            continue;
          }

          setState(() {
            _bellBadgeCount++;
            if (_currentNavIndex != 1) {
              _orderTabBadgeCount++;
            }
          });

          NotificationService.instance.showOrderNotification(
            id: doc.id.hashCode & 0x7fffffff,
            title: 'Pesanan Baru Masuk!',
            body: '$passengerName • $pickup → $destination',
            forceShow: false,
          );
          _showTopNotificationBanner(
            title: 'Pesanan Baru Masuk!',
            subtitle: '$passengerName • $pickup → $destination',
            actionLabel: 'Lihat',
            onAction: () {
              _onSelectTab(1);
            },
          );
          break;
        }

        final lastMsg = (data['lastMessage'] ?? '').toString();
        final lastSender = (data['lastMessageSender'] ?? '').toString();
        final chatKey = '${doc.id}_$lastMsg';
        if (lastMsg.isNotEmpty &&
            lastSender == 'passenger' &&
            (uid.isEmpty ||
                assignedDriverId.isEmpty ||
                assignedDriverId == uid) &&
            !_seenChatKeys.contains(chatKey)) {
          _seenChatKeys.add(chatKey);

          setState(() {
            _bellBadgeCount++;
            if (_currentNavIndex != 1) {
              _orderTabBadgeCount++;
            }
          });

          NotificationService.instance.showOrderNotification(
            id: ('chat_$chatKey').hashCode & 0x7fffffff,
            title: 'Pesan dari $passengerName',
            body: '"$lastMsg"',
            forceShow: true,
          );
          _showTopNotificationBanner(
            title: 'Pesan dari $passengerName',
            subtitle: '"$lastMsg"',
            actionLabel: 'Balas',
            onAction: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatScreen(
                    orderId: doc.id,
                    peerName: passengerName,
                    currentRole: 'driver',
                    currentUserName: currentDriver.name,
                  ),
                ),
              );
            },
          );
          break;
        }
      }
    });
  }

  void _showTopNotificationBanner({
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    if (!mounted) return;
    final overlay = Overlay.of(context, rootOverlay: true);

    _removeTopBanner();
    _triggerAlertFeedback();

    final entry = OverlayEntry(
      builder: (ctx) {
        final topPadding = MediaQuery.of(ctx).padding.top;
        return Positioned(
          top: topPadding + 10,
          left: 12,
          right: 12,
          child: Material(
            elevation: 10,
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                _removeTopBanner();
                onAction();
              },
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.6),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFF0284C7),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        _removeTopBanner();
                        onAction();
                      },
                      child: Text(
                        actionLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: _removeTopBanner,
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          color: Color(0xFF94A3B8),
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    _topBannerEntry = entry;
    overlay.insert(entry);

    _bannerAutoDismissTimer = Timer(const Duration(seconds: 6), () {
      _removeTopBanner();
    });
  }

  Future<void> _performLogout() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;

    NotificationService.instance.setDriverOnlineStatus(false);
    _removeTopBanner();
    await _ordersSub?.cancel();
    await _driverDocSub?.cancel();
    await _driverStatsOrdersSub?.cancel();

    final uid = FirebaseAuth.instance.currentUser?.uid ?? currentDriver.id;
    if (uid.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('drivers').doc(uid).set({
          'isOnline': false,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }

    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
    );
  }

  void _handleLogout() {
    if (_isLoggingOut) return;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Konfirmasi Keluar Akun'),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun driver mitra POLIRIDE?',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'Batal',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _performLogout();
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  // FUNGSI TOGGLE ONLINE YANG DIPERBAIKI (MENGUPDATE FIRESTORE & NOTIF SERVICE)
  void _toggleOnline() {
    final nextOnline = !currentDriver.isOnline;
    NotificationService.instance.setDriverOnlineStatus(nextOnline);
    setState(() {
      currentDriver = currentDriver.copyWith(isOnline: nextOnline);
    });

    final uid = FirebaseAuth.instance.currentUser?.uid ?? currentDriver.id;
    if (uid.isNotEmpty) {
      FirebaseFirestore.instance.collection('drivers').doc(uid).update({
        'isOnline': nextOnline,
        'updatedAt': FieldValue.serverTimestamp(),
      }).catchError((error) {
        debugPrint('Gagal mengubah status online ke database: $error');
      });
    }
  }

  String _getInitials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'D';
    final parts = clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  Widget _initialNameAvatar() {
    return Center(
      child: Text(
        _getInitials(currentDriver.name),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildAvatarChild() {
    if (!kIsWeb &&
        currentDriver.profileImagePath != null &&
        currentDriver.profileImagePath!.isNotEmpty) {
      return Image.file(
        File(currentDriver.profileImagePath!),
        width: 32,
        height: 32,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _initialNameAvatar(),
      );
    }

    if (_profileBase64.trim().isNotEmpty) {
      try {
        return Image.memory(
          base64Decode(_profileBase64),
          width: 32,
          height: 32,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) => _initialNameAvatar(),
        );
      } catch (_) {}
    }

    return _initialNameAvatar();
  }

  Widget _buildBadgeBubble(int count) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: const BoxDecoration(
        color: Color(0xFFEF4444),
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0.5,
        backgroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: const PolirideBrand(fontSize: 19, badgeText: 'MITRA'),
        actions: [
          InkWell(
            onTap: _toggleOnline,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: currentDriver.isOnline
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: currentDriver.isOnline
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFCBD5E1),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: currentDriver.isOnline
                          ? const Color(0xFF16A34A)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    currentDriver.isOnline ? 'ONLINE' : 'OFFLINE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: currentDriver.isOnline
                          ? const Color(0xFF15803D)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          StreamBuilder<QuerySnapshot>(
            stream: _pendingOrdersStream,
            builder: (context, snapshot) {
              final pendingCount = snapshot.data?.docs.length ?? 0;
              final totalBellCount =
              _bellBadgeCount > 0 ? _bellBadgeCount : pendingCount;

              return IconButton(
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: Color(0xFF0F172A),
                      size: 22,
                    ),
                    if (totalBellCount > 0)
                      Positioned(
                        top: -5,
                        right: -6,
                        child: _buildBadgeBubble(totalBellCount),
                      ),
                  ],
                ),
                onPressed: () {
                  setState(() => _bellBadgeCount = 0);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotifikasiScreen()),
                  );
                },
              );
            },
          ),
          InkWell(
            onTap: () {
              _onSelectTab(3);
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              margin: const EdgeInsets.only(right: 14, left: 2),
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0284C7),
                border: Border.all(color: const Color(0xFFBAE6FD), width: 1.5),
              ),
              child: ClipOval(child: _buildAvatarChild()),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentNavIndex,
        children: [
          BerandaScreen(
            driver: currentDriver,
            onAcceptOrder: () => _onSelectTab(1),
            onToggleOnline: (v) {
              if (currentDriver.isOnline != v) {
                _toggleOnline();
              }
            },
          ),
          PesananScreen(
            driver: currentDriver,
            onTripCompleted: () => _onSelectTab(2),
            onBackToHome: () => _onSelectTab(0),
          ),
          PenghasilanScreen(
            driver: currentDriver,
          ),
          AkunScreen(
            driver: currentDriver,
            onDriverUpdated: (updated) =>
                setState(() => currentDriver = updated),
            onLogout: _handleLogout,
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentNavIndex,
        onTap: _onSelectTab,
        selectedItemColor: const Color(0xFF0284C7),
        unselectedItemColor: const Color(0xFF94A3B8),
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        elevation: 8,
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 11,
        ),
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.receipt_long_rounded),
                if (_orderTabBadgeCount > 0)
                  Positioned(
                    top: -5,
                    right: -8,
                    child: _buildBadgeBubble(_orderTabBadgeCount),
                  ),
              ],
            ),
            label: 'Pesanan',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Penghasilan',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: 'Akun',
          ),
        ],
      ),
    );
  }
}