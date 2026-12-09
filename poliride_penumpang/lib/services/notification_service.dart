import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationItem {
  final String id;
  final String title;
  final String body;
  final DateTime timestamp;
  bool isRead;

  NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.timestamp,
    this.isRead = false,
  });
}

class NotificationService extends ChangeNotifier {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  // Navigator key untuk navigasi global & banner notifikasi dari atas
  static final GlobalKey<NavigatorState> navigatorKey =
  GlobalKey<NavigatorState>();

  static const String _chatChannelId = 'poliride_chat_tin_tin_poli_v4';
  static const String _chatChannelName = 'Pesan Chat PoliRide';
  static const String _chatChannelDesc =
      'Notifikasi pesan chat dari driver atau penumpang';
  static const String _customSoundName = 'tin_tin_poli';

  final FlutterLocalNotificationsPlugin _localNotifs =
  FlutterLocalNotificationsPlugin();

  final List<NotificationItem> _items = [
    NotificationItem(
      id: 'notif-1',
      title: 'Selamat Datang di PoliRide!',
      body:
      'Nikmati kemudahan mobilitas antar gedung di kampus Politeknik Negeri Lampung.',
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      isRead: false,
    ),
  ];

  final Set<String> _notifiedMessageIds = <String>{};
  final Set<String> _notifiedAcceptedOrderIds = <String>{};
  final Map<int, VoidCallback> _pendingChatCallbacks = <int, VoidCallback>{};
  int _nextNotifId = 100;
  bool _initialized = false;

  List<NotificationItem> get items => _items;

  int get unreadCount => _items.where((item) => !item.isRead).length;

  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings =
    AndroidInitializationSettings('@drawable/notif_icon');

    const initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _localNotifs.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final id = response.id;
        if (id != null) {
          final cb = _pendingChatCallbacks.remove(id);
          cb?.call();
        }
      },
    );

    final androidPlugin = _localNotifs.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();

    const channel = AndroidNotificationChannel(
      _chatChannelId,
      _chatChannelName,
      description: _chatChannelDesc,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(_customSoundName),
      enableVibration: true,
      showBadge: true,
    );

    await androidPlugin?.createNotificationChannel(channel);
    _initialized = true;
  }

  void addNotification({required String title, required String body}) {
    final newItem = NotificationItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      body: body,
      timestamp: DateTime.now(),
      isRead: false,
    );
    _items.insert(0, newItem);
    notifyListeners();
  }

  void dismissTopBanner() {}

  Future<void> _showSystemNotification({
    required String title,
    required String body,
    VoidCallback? onTap,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    final notifId = _nextNotifId++;
    if (onTap != null) {
      _pendingChatCallbacks[notifId] = onTap;
    }

    const androidDetails = AndroidNotificationDetails(
      _chatChannelId,
      _chatChannelName,
      channelDescription: _chatChannelDesc,
      icon: 'notif_icon',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(_customSoundName),
      enableVibration: true,
      category: AndroidNotificationCategory.message,
      styleInformation: BigTextStyleInformation(''),
    );

    const details = NotificationDetails(android: androidDetails);

    try {
      await _localNotifs.show(
        notifId,
        title,
        body,
        details,
      );
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi sistem: $e');
    }
  }

  /// Menampilkan notifikasi sistem + suara kustom untuk alert/FCM foreground
  void showSystemAlert({
    required String title,
    required String body,
    VoidCallback? onTap,
  }) {
    final cleanTitle = title.trim().isNotEmpty ? title.trim() : 'PoliRide';
    final cleanBody = body.trim();
    if (cleanBody.isEmpty) return;

    unawaited(
      _showSystemNotification(
        title: cleanTitle,
        body: cleanBody,
        onTap: onTap,
      ),
    );
  }

  /// Notifikasi saat pesanan penumpang diterima oleh driver
  void notifyOrderAcceptedByDriver({
    required String orderId,
    required String driverName,
    VoidCallback? onOpenOrder,
  }) {
    if (orderId.isNotEmpty && _notifiedAcceptedOrderIds.contains(orderId)) {
      return;
    }
    if (orderId.isNotEmpty) {
      _notifiedAcceptedOrderIds.add(orderId);
    }

    final cleanDriver =
    driverName.trim().isNotEmpty ? driverName.trim() : 'Driver PoliRide';
    const title = 'PoliRide • Pesanan Diterima!';
    final body = 'Pesananmu diambil oleh $cleanDriver.';

    addNotification(
      title: title,
      body: body,
    );

    unawaited(
      _showSystemNotification(
        title: title,
        body: body,
        onTap: onOpenOrder,
      ),
    );
  }

  /// Notifikasi saat estimasi waktu tiba driver sudah mendekat
  void notifyDriverAlmostArrived({required int etaMinutes}) {
    final label = etaMinutes <= 1 ? 'kurang dari 1 menit' : '$etaMinutes menit';
    const title = 'PoliRide • Driver Hampir Tiba!';
    final body = 'Estimasi driver tiba di titik jemput tinggal $label. Yuk bersiap!';

    addNotification(title: title, body: body);
    unawaited(_showSystemNotification(title: title, body: body));
  }

  /// Notifikasi sistem + suara kustom saat driver mengirim pesan chat ke penumpang
  void notifyDriverChatMessage({
    required String messageId,
    required String driverName,
    required String messageText,
    VoidCallback? onOpenChat,
  }) {
    if (messageId.isNotEmpty && _notifiedMessageIds.contains(messageId)) {
      return;
    }
    if (messageId.isNotEmpty) {
      _notifiedMessageIds.add(messageId);
    }

    final cleanSender =
    driverName.trim().isNotEmpty ? driverName.trim() : 'Driver PoliRide';
    final cleanText = messageText.trim();
    if (cleanText.isEmpty) return;

    final title = 'Pesan dari $cleanSender';

    addNotification(
      title: title,
      body: cleanText,
    );

    unawaited(
      _showSystemNotification(
        title: title,
        body: cleanText,
        onTap: onOpenChat,
      ),
    );
  }

  void markAsRead(String id) {
    final index = _items.indexWhere((item) => item.id == id);
    if (index != -1 && !_items[index].isRead) {
      _items[index].isRead = true;
      notifyListeners();
    }
  }

  void markAllAsRead() {
    for (var item in _items) {
      item.isRead = true;
    }
    notifyListeners();
  }
}