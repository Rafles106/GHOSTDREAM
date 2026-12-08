import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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

  // Navigator key untuk navigasi global dari notifikasi
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  final List<NotificationItem> _items = [
    NotificationItem(
      id: 'notif-1',
      title: 'Selamat Datang di PoliRide!',
      body: 'Nikmati kemudahan mobilitas antar gedung di kampus Politeknik Negeri Lampung.',
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      isRead: false,
    ),
  ];

  List<NotificationItem> get items => _items;

  int get unreadCount => _items.where((item) => !item.isRead).length;

  // Method initialize yang dipanggil di main.dart
  Future<void> initialize() async {
    // Inisialisasi tambahan untuk Firebase Messaging atau local notifications jika ada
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