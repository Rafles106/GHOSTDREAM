import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/driver_model.dart';
import 'chat_screen.dart';
import 'pesanan_screen.dart';

class NotifikasiScreen extends StatefulWidget {
  const NotifikasiScreen({super.key});

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  final Set<String> _readNotificationKeys = {};

  String _formatTime(Timestamp? ts) {
    if (ts == null) return 'Baru saja';
    final dt = ts.toDate().toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month}/${dt.year} • $hh:$mm';
  }

  String _buildNotificationKey(String orderId, Map<String, dynamic> data) {
    final status = (data['status'] ?? 'menunggu').toString().toLowerCase();
    final lastMsg = (data['lastMessage'] ?? '').toString();
    final lastSender = (data['lastMessageSender'] ?? '').toString();
    if (lastMsg.isNotEmpty && lastSender == 'passenger') {
      return '${orderId}_chat_$lastMsg';
    }
    return '${orderId}_$status';
  }

  void _markAllAsRead(List<String> keys) {
    if (keys.isEmpty) return;
    setState(() {
      _readNotificationKeys.addAll(keys);
    });
  }

  void _markSingleAsRead(String key) {
    if (_readNotificationKeys.contains(key)) return;
    setState(() {
      _readNotificationKeys.add(key);
    });
  }

  @override
  Widget build(BuildContext context) {
    final driverUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .orderBy('createdAt', descending: true)
            .limit(30)
            .snapshots(),
        builder: (context, snapshot) {
          final allDocs = snapshot.data?.docs ?? [];
          final filteredDocs = allDocs.where((doc) {
            final data = doc.data() as Map<String, dynamic>? ?? {};
            final status = (data['status'] ?? '').toString().toLowerCase();
            final assignedDriverId = (data['driverId'] ?? '').toString();

            if (status == 'menunggu' || status == 'pending') return true;
            if (assignedDriverId == driverUid && driverUid.isNotEmpty) {
              return true;
            }
            return false;
          }).toList();

          final visibleKeys = filteredDocs
              .map((doc) => _buildNotificationKey(
            doc.id,
            doc.data() as Map<String, dynamic>? ?? {},
          ))
              .toList();

          final hasUnread =
          visibleKeys.any((key) => !_readNotificationKeys.contains(key));

          return Scaffold(
            backgroundColor: const Color(0xFFF8FAFC),
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              title: const Text(
                'Notifikasi Driver',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              iconTheme: const IconThemeData(color: Color(0xFF0F172A)),
              actions: [
                if (filteredDocs.isNotEmpty)
                  TextButton.icon(
                    onPressed:
                    hasUnread ? () => _markAllAsRead(visibleKeys) : null,
                    icon: Icon(
                      Icons.done_all_rounded,
                      size: 18,
                      color: hasUnread
                          ? const Color(0xFF0284C7)
                          : const Color(0xFF94A3B8),
                    ),
                    label: Text(
                      'Baca Semua',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: hasUnread
                            ? const Color(0xFF0284C7)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
              ],
            ),
            body: snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData
                ? const Center(child: CircularProgressIndicator())
                : snapshot.hasError
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Gagal memuat notifikasi: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFEF4444)),
                ),
              ),
            )
                : filteredDocs.isEmpty
                ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 56,
                      color: Color(0xFF94A3B8),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Belum ada notifikasi baru',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF334155),
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Pesanan baru dan pesan dari penumpang akan muncul di sini secara otomatis.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            )
                : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: filteredDocs.length,
              separatorBuilder: (context, index) =>
              const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final doc = filteredDocs[index];
                final data =
                    doc.data() as Map<String, dynamic>? ?? {};
                final orderId = doc.id;
                final notifKey =
                _buildNotificationKey(orderId, data);
                final isRead =
                _readNotificationKeys.contains(notifKey);

                final status =
                (data['status'] ?? 'menunggu').toString();
                final passengerName =
                (data['passengerName'] ?? 'Penumpang PoliRide')
                    .toString();
                final pickup = (data['pickupName'] ??
                    data['pickupAddress'] ??
                    'Titik Jemput')
                    .toString();
                final destination = (data['destinationName'] ??
                    data['destinationAddress'] ??
                    'Tujuan')
                    .toString();
                final lastMsg =
                (data['lastMessage'] ?? '').toString();
                final lastSender =
                (data['lastMessageSender'] ?? '').toString();
                final isNewOrder =
                    status.toLowerCase() == 'menunggu' ||
                        status == 'pending';
                final hasPassengerChat =
                    lastMsg.isNotEmpty &&
                        lastSender == 'passenger';
                final highlightUnread =
                    !isRead && (isNewOrder || hasPassengerChat);

                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    _markSingleAsRead(notifKey);
                    if (hasPassengerChat) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            orderId: orderId,
                            peerName: passengerName,
                            currentRole: 'driver',
                          ),
                        ),
                      );
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PesananScreen(
                            driver: DriverModel(),
                          ),
                        ),
                      );
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: highlightUnread
                          ? const Color(0xFFF0F9FF)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: highlightUnread
                            ? const Color(0xFF0284C7)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: highlightUnread
                              ? const Color(0xFF0284C7)
                              : const Color(0xFFE0F2FE),
                          child: Icon(
                            hasPassengerChat
                                ? Icons.chat_bubble_rounded
                                : Icons.two_wheeler_rounded,
                            color: highlightUnread
                                ? Colors.white
                                : const Color(0xFF0284C7),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      hasPassengerChat
                                          ? 'Pesan dari $passengerName'
                                          : isNewOrder
                                          ? 'Pesanan Baru Masuk!'
                                          : 'Order #$orderId ($status)',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight:
                                        FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                  if (highlightUnread)
                                    Container(
                                      padding: const EdgeInsets
                                          .symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                            0xFF0284C7),
                                        borderRadius:
                                        BorderRadius.circular(
                                            20),
                                      ),
                                      child: const Text(
                                        'BARU',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight:
                                          FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                hasPassengerChat
                                    ? '"$lastMsg"'
                                    : '$passengerName • $pickup → $destination',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _formatTime(data['createdAt']
                                as Timestamp?),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}