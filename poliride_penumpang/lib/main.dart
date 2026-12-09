import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/titik_jemput_screen.dart';
import 'services/notification_service.dart';

// Deklarasikan fungsi background handler di luar main (harus global)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  debugPrint('Pesan background diterima: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  await NotificationService().initialize();
  await initializeDateFormatting('id', null);

  try {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Tangkap notifikasi FCM saat aplikasi sedang terbuka (foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final title = message.notification?.title ??
          (message.data['title']?.toString() ?? '');
      final body = message.notification?.body ??
          (message.data['body']?.toString() ?? '');
      if (title.isNotEmpty || body.isNotEmpty) {
        final cleanTitle = title.isNotEmpty ? title : 'PoliRide';
        NotificationService().addNotification(
          title: cleanTitle,
          body: body,
        );
        NotificationService().showSystemAlert(
          title: cleanTitle,
          body: body,
        );
      }
    });
  } catch (e) {
    debugPrint('Gagal mengatur Firebase Messaging: $e');
  }

  runApp(const PoliridePenumpangApp());
}

class PoliridePenumpangApp extends StatelessWidget {
  const PoliridePenumpangApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NotificationService.navigatorKey,
      title: 'PoliRide Penumpang - Ojek Kampus Polinela',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF0284C7),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0284C7),
          primary: const Color(0xFF0284C7),
          secondary: const Color(0xFF10B981),
          surface: const Color(0xFFF8FAFC),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: IconThemeData(color: Color(0xFF0F172A)),
          titleTextStyle: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        fontFamily: 'Roboto',
      ),
      home: const SplashScreen(),
      routes: {
        '/splash': (context) => const SplashScreen(),
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/dashboard': (context) => const DashboardScreen(),
        '/titik-jemput': (context) => const TitikJemputScreen(),
      },
    );
  }
}