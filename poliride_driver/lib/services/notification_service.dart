import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  static const String _channelId = 'poliride_order_tin_tin_poli_v4';
  static const String _channelName = 'Notifikasi Order PoliRIDE';
  static const String _channelDesc =
      'Suara notifikasi untuk order dan info driver';
  static const String _customSoundName = 'tin_tin_poli';

  bool _initialized = false;

  bool _isDriverOnline = false;
  bool get isDriverOnline => _isDriverOnline;

  void setDriverOnlineStatus(bool isOnline) {
    _isDriverOnline = isOnline;
  }

  Future<void> init() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@drawable/notif_icon');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(initSettings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(_customSoundName),
      enableVibration: true,
    );

    await androidPlugin?.createNotificationChannel(channel);
    _initialized = true;
  }

  Future<void> showOrderNotification({
    int id = 101,
    required String title,
    required String body,
    bool forceShow = false,
  }) async {
    if (!_isDriverOnline && !forceShow) {
      return;
    }

    if (!_initialized) {
      await init();
    }

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      icon: 'notif_icon',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(_customSoundName),
      enableVibration: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'tin_tin_poli.mp3',
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _plugin.show(id, title, body, details);
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi order: $e');
    }
  }
}