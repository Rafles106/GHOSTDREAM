import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/notification_service.dart';

/// Listener pesan masuk dari driver saat penumpang berada di layar detail/beranda
/// (di luar ChatScreen) agar memicu notifikasi & banner atas secara otomatis.
class PassengerChatWatcher {
  PassengerChatWatcher._();

  static StreamSubscription<QuerySnapshot>? _sub;
  static String? _watchingOrderId;
  static String _currentDriverName = 'Driver PoliRide';
  static final Set<String> _seenDocIds = <String>{};
  static bool _isInitialSnapshot = true;

  static void watchOrder({
    required String orderId,
    required String driverName,
  }) {
    final cleanId = orderId.trim();
    if (cleanId.isEmpty) return;

    if (driverName.trim().isNotEmpty) {
      _currentDriverName = driverName.trim();
    }

    if (_watchingOrderId == cleanId && _sub != null) {
      return;
    }

    _watchingOrderId = cleanId;
    _seenDocIds.clear();
    _isInitialSnapshot = true;
    _sub?.cancel();

    _sub = FirebaseFirestore.instance
        .collection('orders')
        .doc(cleanId)
        .collection('messages')
        .snapshots()
        .listen((snapshot) {
      if (_isInitialSnapshot) {
        for (final doc in snapshot.docs) {
          _seenDocIds.add(doc.id);
        }
        _isInitialSnapshot = false;
        return;
      }

      for (final doc in snapshot.docs) {
        if (_seenDocIds.contains(doc.id)) continue;
        _seenDocIds.add(doc.id);

        final raw = doc.data();
        if (raw is! Map<String, dynamic>) continue;

        final senderRole =
        (raw['senderRole'] ?? '').toString().trim().toLowerCase();
        final text = (raw['text'] ?? '').toString().trim();
        final senderName =
        (raw['senderName'] ?? _currentDriverName).toString().trim();

        final isChatCurrentlyOpen = ChatScreen.activeOrderId == cleanId;
        if (senderRole == 'driver' && text.isNotEmpty && !isChatCurrentlyOpen) {
          NotificationService().notifyDriverChatMessage(
            messageId: doc.id,
            driverName: senderName.isNotEmpty ? senderName : _currentDriverName,
            messageText: text,
            onOpenChat: () {
              final nav = NotificationService.navigatorKey.currentState;
              if (nav != null && ChatScreen.activeOrderId != cleanId) {
                nav.push(
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      orderId: cleanId,
                      peerName: senderName.isNotEmpty
                          ? senderName
                          : _currentDriverName,
                      currentRole: 'passenger',
                    ),
                  ),
                );
              }
            },
          );
        }
      }
    });
  }

  static void stop() {
    NotificationService().dismissTopBanner();
    _sub?.cancel();
    _sub = null;
    _watchingOrderId = null;
    _seenDocIds.clear();
    _isInitialSnapshot = true;
  }
}

/// Widget ikon chat dengan angka pesan belum dibaca (`Badge`)
/// untuk dipasang di layar pemanggil (`DetailAktivitasScreen`, `PesananScreen`, dll).
class ChatIconButton extends StatelessWidget {
  final String orderId;
  final String currentRole; // 'passenger' atau 'driver'
  final VoidCallback onPressed;
  final Color iconColor;

  const ChatIconButton({
    super.key,
    required this.orderId,
    required this.currentRole,
    required this.onPressed,
    this.iconColor = const Color(0xFF0284C7),
  });

  @override
  Widget build(BuildContext context) {
    if (orderId.trim().isEmpty) {
      return IconButton(
        onPressed: onPressed,
        icon: Icon(Icons.chat_bubble_outline_rounded, color: iconColor),
      );
    }

    final messagesRef = FirebaseFirestore.instance
        .collection('orders')
        .doc(orderId)
        .collection('messages');

    return StreamBuilder<QuerySnapshot>(
      stream: messagesRef.snapshots(),
      builder: (context, snapshot) {
        int unreadCount = 0;
        final docs = snapshot.data?.docs ?? const [];

        for (final doc in docs) {
          final raw = doc.data();
          if (raw is Map<String, dynamic>) {
            final senderRole = (raw['senderRole'] ?? '').toString();
            final isRead = raw['isRead'] == true;
            if (senderRole.isNotEmpty &&
                senderRole != currentRole &&
                !isRead) {
              unreadCount++;
            }
          }
        }

        return IconButton(
          onPressed: onPressed,
          icon: Badge(
            isLabelVisible: unreadCount > 0,
            label: Text('$unreadCount'),
            backgroundColor: const Color(0xFFEF4444),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              color: iconColor,
            ),
          ),
        );
      },
    );
  }
}

class ChatScreen extends StatefulWidget {
  /// Menandai orderId yang sedang dibuka di ChatScreen agar banner tidak menumpuk
  static String? activeOrderId;

  final String orderId;
  final String peerName;
  final String currentRole; // 'passenger' atau 'driver'
  final String? currentUserName;

  const ChatScreen({
    super.key,
    required this.orderId,
    required this.peerName,
    this.currentRole = 'passenger',
    this.currentUserName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final ValueNotifier<bool> _isSendingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _unreadNotifier = ValueNotifier<int>(0);

  StreamSubscription<QuerySnapshot>? _msgSub;
  int _lastDocCount = 0;
  bool _isInitialLoad = true;
  bool _isScreenVisible = true;
  bool _isMarkingRead = false;

  static const List<String> _quickReplies = [
    'Saya sudah di titik jemput ya.',
    'Oke, saya segera ke sana.',
    'Pakai helm warna apa?',
    'Posisi saya di depan gedung.',
  ];

  CollectionReference get _messagesRef => FirebaseFirestore.instance
      .collection('orders')
      .doc(widget.orderId)
      .collection('messages');

  @override
  void initState() {
    super.initState();
    ChatScreen.activeOrderId = widget.orderId;
    NotificationService().dismissTopBanner();
    WidgetsBinding.instance.addObserver(this);
    _markIncomingAsRead();
    _listenIncomingMessages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isScreenVisible = state == AppLifecycleState.resumed;
    if (_isScreenVisible) {
      ChatScreen.activeOrderId = widget.orderId;
      _markIncomingAsRead();
    } else if (ChatScreen.activeOrderId == widget.orderId) {
      ChatScreen.activeOrderId = null;
    }
  }

  Future<void> _markIncomingAsRead() async {
    if (_isMarkingRead || widget.orderId.trim().isEmpty) return;
    _isMarkingRead = true;

    try {
      final snap = await _messagesRef.get();
      final batch = FirebaseFirestore.instance.batch();
      bool hasUpdate = false;

      for (final doc in snap.docs) {
        final raw = doc.data();
        if (raw is Map<String, dynamic>) {
          final senderRole = (raw['senderRole'] ?? '').toString();
          final isRead = raw['isRead'] == true;
          if (senderRole.isNotEmpty &&
              senderRole != widget.currentRole &&
              !isRead) {
            batch.update(doc.reference, {'isRead': true});
            hasUpdate = true;
          }
        }
      }

      if (hasUpdate) {
        await batch.commit();
      }
      _unreadNotifier.value = 0;
    } catch (_) {
    } finally {
      _isMarkingRead = false;
    }
  }

  void _listenIncomingMessages() {
    _msgSub = _messagesRef
        .orderBy('createdAt', descending: false)
        .snapshots()
        .listen((snapshot) {
      final docs = snapshot.docs;

      int unreadFromPeer = 0;
      for (final doc in docs) {
        final raw = doc.data();
        if (raw is Map<String, dynamic>) {
          final senderRole = (raw['senderRole'] ?? '').toString();
          final isRead = raw['isRead'] == true;
          if (senderRole.isNotEmpty &&
              senderRole != widget.currentRole &&
              !isRead) {
            unreadFromPeer++;
          }
        }
      }

      if (_isScreenVisible && unreadFromPeer > 0) {
        _markIncomingAsRead();
      } else {
        _unreadNotifier.value = unreadFromPeer;
      }

      if (_isInitialLoad) {
        _lastDocCount = docs.length;
        _isInitialLoad = false;
        return;
      }

      if (docs.length > _lastDocCount) {
        final raw = docs.last.data();
        final data = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
        final senderRole = (data['senderRole'] ?? '').toString();
        final senderName = (data['senderName'] ?? widget.peerName).toString();
        final text = (data['text'] ?? '').toString().trim();

        if (senderRole.isNotEmpty &&
            senderRole != widget.currentRole &&
            text.isNotEmpty &&
            _isScreenVisible &&
            mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text('$senderName: $text'),
                duration: const Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
        }
      }

      _lastDocCount = docs.length;
    });
  }

  @override
  void dispose() {
    if (ChatScreen.activeOrderId == widget.orderId) {
      ChatScreen.activeOrderId = null;
    }
    _isScreenVisible = false;
    WidgetsBinding.instance.removeObserver(this);
    _msgSub?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _isSendingNotifier.dispose();
    _unreadNotifier.dispose();
    super.dispose();
  }

  void _scrollToBottomSmooth() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (target > 0) {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _isSendingNotifier.value) return;

    _isSendingNotifier.value = true;
    _unreadNotifier.value = 0;
    if (rawText == _msgCtrl.text) {
      _msgCtrl.clear();
    }

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final defaultSender =
    widget.currentRole == 'driver' ? 'Driver PoliRide' : 'Penumpang';
    final senderName = (widget.currentUserName ?? '').trim().isNotEmpty
        ? widget.currentUserName!.trim()
        : defaultSender;

    try {
      final docRef = await _messagesRef.add({
        'senderId': uid,
        'senderRole': widget.currentRole,
        'senderName': senderName,
        'text': text,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      PassengerChatWatcher._seenDocIds.add(docRef.id);

      final orderUpdateData = <String, dynamic>{
        'lastMessage': text,
        'lastMessageSender': widget.currentRole,
        'lastMessageAt': FieldValue.serverTimestamp(),
      };

      if (widget.currentRole == 'passenger') {
        orderUpdateData['unreadByDriver'] = FieldValue.increment(1);
      } else if (widget.currentRole == 'driver') {
        orderUpdateData['unreadByPassenger'] = FieldValue.increment(1);
      }

      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .set(orderUpdateData, SetOptions(merge: true));

      _scrollToBottomSmooth();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim pesan: $e'),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      _isSendingNotifier.value = false;
    }
  }

  String _formatTime(Timestamp? ts) {
    if (ts == null) return '';
    final dt = ts.toDate().toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.peerName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'Order #${widget.orderId}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: _unreadNotifier,
            builder: (context, unread, _) {
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: IconButton(
                  onPressed: () {
                    _markIncomingAsRead();
                    _scrollToBottomSmooth();
                  },
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text('$unread'),
                    backgroundColor: const Color(0xFFEF4444),
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _messagesRef
                  .orderBy('createdAt', descending: false)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Gagal memuat pesan: ${snapshot.error}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Belum ada pesan.\nMulai chat untuk koordinasi titik jemput.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final raw = doc.data();
                    final data = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final senderRole = (data['senderRole'] ?? '').toString();
                    final isMe = senderRole == widget.currentRole;
                    final text = (data['text'] ?? '').toString();
                    final timeStr = _formatTime(data['createdAt'] as Timestamp?);

                    return Align(
                      key: ValueKey(doc.id),
                      alignment:
                      isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.76,
                        ),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFF0284C7) : Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: Radius.circular(isMe ? 16 : 4),
                            bottomRight: Radius.circular(isMe ? 4 : 16),
                          ),
                          border: isMe
                              ? null
                              : Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Text(
                              text,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: isMe
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            if (timeStr.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                timeStr,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isMe
                                      ? Colors.white70
                                      : const Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: _quickReplies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final reply = _quickReplies[index];
                return ActionChip(
                  label: Text(
                    reply,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  onPressed: () => _sendMessage(reply),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _sendMessage,
                      decoration: InputDecoration(
                        hintText: 'Ketik pesan...',
                        hintStyle: const TextStyle(fontSize: 13),
                        filled: true,
                        fillColor: const Color(0xFFF1F5F9),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<bool>(
                    valueListenable: _isSendingNotifier,
                    builder: (context, isSending, _) {
                      return CircleAvatar(
                        radius: 22,
                        backgroundColor: const Color(0xFF0284C7),
                        child: IconButton(
                          onPressed: isSending
                              ? null
                              : () => _sendMessage(_msgCtrl.text),
                          icon: isSending
                              ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                              : const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}