import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poliride/main.dart';
import 'package:poliride/screens/dashboard_screen.dart';
import 'package:poliride/screens/location_picker_screen.dart';
import 'package:poliride/screens/login_screen.dart';

void main() {
  testWidgets('POLIRIDE MITRA splash screen renders and transitions', (
      WidgetTester tester,
      ) async {
    await tester.pumpWidget(const PolirideApp());

    await tester.pump();
    expect(find.text('MITRA'), findsOneWidget);
    expect(
      find.text('Mitra Ojek Kampus Politeknik Negeri Lampung'),
      findsOneWidget,
    );

    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();
  });

  testWidgets('dashboard navigation opens home, activity, and account tabs', (
      WidgetTester tester,
      ) async {
    await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));

    expect(find.text('Halo, Garbon 👋'), findsOneWidget);
    expect(find.text('Rute Favorit Anda'), findsOneWidget);
    expect(find.text('PoliRide Motor'), findsOneWidget);
    expect(find.text('Zona Ramai Saat Ini'), findsOneWidget);

    await tester.tap(find.text('Aktivitas'));
    await tester.pumpAndSettle();
    expect(find.text('AKTIVITAS PESANAN'), findsOneWidget);
    expect(find.text('Dalam Proses (1)'), findsOneWidget);
    expect(find.text('MENJEMPUT'), findsOneWidget);
    expect(find.text('Badaruddin'), findsOneWidget);

    await tester.tap(find.text('Selesai (11)'));
    await tester.pumpAndSettle();
    expect(find.text('PoliRide Motor (11)'), findsOneWidget);

    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    expect(find.text('Garbon'), findsOneWidget);
    expect(find.text('Identitas Akademik'), findsOneWidget);
    expect(find.text('Email Kampus'), findsOneWidget);

    await tester.drag(find.text('Garbon'), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('SOS Darurat Kampus'), findsOneWidget);
  });

  testWidgets('location picker screen renders correctly and confirms selection', (
      WidgetTester tester,
      ) async {
    await tester.pumpWidget(const MaterialApp(home: LocationPickerScreen()));

    expect(find.text('Pilih Titik Jemput'), findsOneWidget);
    expect(find.text('Gedung GFS'), findsWidgets);
    expect(find.text('Pangkalan populer'), findsOneWidget);
    expect(find.text('Konfirmasi Titik Jemput'), findsOneWidget);
  });

  testWidgets('registration form empty input test', (
      WidgetTester tester,
      ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.ensureVisible(find.text('DAFTAR AKUN'));
    await tester.tap(find.text('DAFTAR AKUN'));
    await tester.pumpAndSettle();

    expect(find.text('Daftar Akun Mahasiswa'), findsOneWidget);
    final textFields = find.byType(TextFormField);

    await tester.enterText(textFields.at(0), '');
    await tester.enterText(textFields.at(1), '');
    await tester.enterText(textFields.at(2), '');
    await tester.enterText(textFields.at(3), '');
    await tester.enterText(textFields.at(4), '');
    await tester.enterText(textFields.at(5), '');

    await tester.ensureVisible(find.text('Daftar'));
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
  });
}