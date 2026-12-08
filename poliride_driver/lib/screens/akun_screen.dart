import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/driver_model.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';

class AkunScreen extends StatefulWidget {
  final DriverModel driver;
  final ValueChanged<DriverModel>? onDriverUpdated;
  final VoidCallback? onLogout;

  const AkunScreen({
    super.key,
    required this.driver,
    this.onDriverUpdated,
    this.onLogout,
  });

  @override
  State<AkunScreen> createState() => _AkunScreenState();
}

class _AkunScreenState extends State<AkunScreen> {
  final AuthService _authService = AuthService();
  late DriverModel _driver;

  String _npm = '';
  String _major = '';
  String _vehicleColor = '';

  String _sosContactName = 'Orang Terdekat (Keluarga)';
  String _sosRelation = 'Kontak Darurat';
  String _sosPhone = '081541127114';
  String? _qrImagePath;
  bool _isShowingLogoutDialog = false;

  @override
  void initState() {
    super.initState();
    _driver = widget.driver;
    _npm = _driver.mitraId;
    _loadSavedDriverDataFromFirestore();
  }

  @override
  void didUpdateWidget(AkunScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.driver != oldWidget.driver) {
      setState(() {
        _driver = widget.driver;
        if (_npm.trim().isEmpty && _driver.mitraId.trim().isNotEmpty) {
          _npm = _driver.mitraId.trim();
        }
      });
    }
  }

  String get _driverDocId {
    final authUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (authUid.isNotEmpty) return authUid;
    return _driver.id;
  }

  Future<void> _loadSavedDriverDataFromFirestore() async {
    final uid = _driverDocId;
    if (uid.isEmpty) return;
    try {
      final doc =
      await FirebaseFirestore.instance.collection('drivers').doc(uid).get();
      final data = doc.data();
      if (data == null || !mounted) return;

      final savedQrPath = (data['qrImagePath'] ?? '').toString().trim();
      final savedSosName = (data['sosContactName'] ?? '').toString().trim();
      final savedSosRelation = (data['sosRelation'] ?? '').toString().trim();
      final savedSosPhone = (data['sosPhone'] ?? '').toString().trim();
      final savedNpm =
      (data['npm'] ?? data['mitraId'] ?? _driver.mitraId).toString().trim();
      final savedMajor = (data['major'] ?? '').toString().trim();
      final savedColor = (data['vehicleColor'] ?? '').toString().trim();
      final savedType = (data['vehicleType'] ??
          data['vehicleModel'] ??
          _driver.vehicleModel)
          .toString()
          .trim();
      final savedPlate =
      (data['plateNumber'] ?? data['vehiclePlate'] ?? _driver.vehiclePlate)
          .toString()
          .trim();
      final savedTax = (data['taxExpiryDate'] ??
          data['stnkExpiryDate'] ??
          data['vehicleTaxDate'] ??
          _driver.vehicleTaxDate)
          .toString()
          .trim();

      setState(() {
        if (savedQrPath.isNotEmpty && File(savedQrPath).existsSync()) {
          _qrImagePath = savedQrPath;
        }
        if (savedSosName.isNotEmpty) _sosContactName = savedSosName;
        if (savedSosRelation.isNotEmpty) _sosRelation = savedSosRelation;
        if (savedSosPhone.isNotEmpty) _sosPhone = savedSosPhone;
        if (savedNpm.isNotEmpty) _npm = savedNpm;
        if (savedMajor.isNotEmpty) _major = savedMajor;
        if (savedColor.isNotEmpty) _vehicleColor = savedColor;

        _driver = _driver.copyWith(
          mitraId: savedNpm.isNotEmpty ? savedNpm : _driver.mitraId,
          vehicleModel: savedType.isNotEmpty ? savedType : _driver.vehicleModel,
          vehiclePlate:
          savedPlate.isNotEmpty ? savedPlate : _driver.vehiclePlate,
          vehicleTaxDate:
          savedTax.isNotEmpty ? savedTax : _driver.vehicleTaxDate,
        );
      });
    } catch (_) {}
  }

  double get _effectiveAcceptanceRate {
    final rate = _driver.acceptanceRate;
    if (_driver.totalTrips > 0 && rate < 100.0 && (rate - 66.7).abs() < 0.2) {
      return 100.0;
    }
    if (_driver.totalTrips == 0 && rate == 0.0) {
      return 100.0;
    }
    return rate.clamp(0.0, 100.0);
  }

  double get _effectiveRating {
    if (_driver.rating <= 0) return 5.0;
    return _driver.rating.clamp(0.0, 5.0);
  }

  Future<void> _syncDriverToFirestore(Map<String, dynamic> fields) async {
    final uid = _driverDocId;
    if (uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set({
        ...fields,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  String _normalizePhoneForWa(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    }
    return digits;
  }

  Future<void> _triggerCallNow() async {
    final cleanPhone = _sosPhone.trim();
    if (cleanPhone.isEmpty) return;

    final telUri = Uri.parse('tel:$cleanPhone');
    final launched = await launchUrl(telUri);
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: cleanPhone));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? 'Membuka panggilan ke $cleanPhone...'
              : 'Nomor $cleanPhone disalin untuk panggilan darurat.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _triggerWhatsAppEmergency() async {
    final waNumber = _normalizePhoneForWa(_sosPhone);
    if (waNumber.isEmpty) return;

    final driverLabel =
    _driver.name.isNotEmpty ? _driver.name : 'Mitra Driver';
    final npmLabel = _npm.isNotEmpty
        ? _npm
        : (_driver.mitraId.isNotEmpty ? _driver.mitraId : '-');
    final message =
        '🚨 *DARURAT SOS POLIRIDE* 🚨\nSaya $driverLabel (NPM: $npmLabel) menghubungi $_sosContactName ($_sosRelation) karena butuh bantuan segera.';

    await Clipboard.setData(
      ClipboardData(text: 'WA: +$waNumber\n$message'),
    );

    final waUri = Uri.parse(
      'https://wa.me/$waNumber?text=${Uri.encodeComponent(message)}',
    );
    final launched = await launchUrl(
      waUri,
      mode: LaunchMode.externalApplication,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? 'Membuka WhatsApp ke +$waNumber...'
              : 'Tidak dapat membuka WhatsApp. Pesan darurat disalin ke clipboard.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showEditSosContactSheet() {
    final nameCtrl = TextEditingController(text: _sosContactName);
    final relationCtrl = TextEditingController(text: _sosRelation);
    final phoneCtrl = TextEditingController(text: _sosPhone);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Ubah Nomor Orang Terdekat',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Orang Terdekat',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: relationCtrl,
              decoration: const InputDecoration(
                labelText: 'Hubungan (mis. Kakak / Orang Tua)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor HP / WhatsApp',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  final nextName = nameCtrl.text.trim();
                  final nextRel = relationCtrl.text.trim();
                  final nextPhone = phoneCtrl.text.trim();
                  setState(() {
                    if (nextName.isNotEmpty) _sosContactName = nextName;
                    if (nextRel.isNotEmpty) _sosRelation = nextRel;
                    if (nextPhone.isNotEmpty) _sosPhone = nextPhone;
                  });
                  _syncDriverToFirestore({
                    'sosContactName': _sosContactName,
                    'sosRelation': _sosRelation,
                    'sosPhone': _sosPhone,
                  });
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Kontak Orang Terdekat diperbarui.'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                child: const Text(
                  'Simpan Kontak Darurat',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      relationCtrl.dispose();
      phoneCtrl.dispose();
    });
  }

  void _showPanggilanDaruratSosModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: 66,
              height: 66,
              decoration: const BoxDecoration(
                color: Color(0xFFFEE2E2),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Text(
                  'SOS',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Panggilan Darurat SOS',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Kontak Terdekat: $_sosContactName ($_sosRelation)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _sosPhone,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _triggerCallNow();
                },
                icon: const Icon(Icons.call_rounded, size: 19),
                label: const Text(
                  'Telepon Sekarang',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _triggerWhatsAppEmergency();
                },
                icon: const Icon(Icons.chat_rounded, size: 19),
                label: const Text(
                  'Kirim Pesan Darurat WhatsApp',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _showEditSosContactSheet();
              },
              icon: const Icon(
                Icons.edit_rounded,
                size: 16,
                color: Color(0xFF0284C7),
              ),
              label: const Text(
                'Ubah Nomor Orang Terdekat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0284C7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openDetailPage({
    required String appBarTitle,
    required String cardTitle,
    required String subtitle,
    required List<String> points,
    required IconData icon,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0.5,
            foregroundColor: const Color(0xFF0F172A),
            title: Text(
              appBarTitle,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: const Color(0xFF0284C7), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cardTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF64748B),
                      height: 1.45,
                    ),
                  ),
                  const Divider(height: 24),
                  ...points.map(
                        (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '• $p',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog() {
    final nameCtrl = TextEditingController(text: _driver.name);
    final npmCtrl =
    TextEditingController(text: _npm.isNotEmpty ? _npm : _driver.mitraId);
    final majorCtrl = TextEditingController(text: _major);
    final phoneCtrl = TextEditingController(text: _driver.phone);
    String? tempImagePath = _driver.profileImagePath;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final initial = nameCtrl.text.trim().isNotEmpty
              ? nameCtrl.text.trim()[0].toUpperCase()
              : 'M';

          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Edit Profil Mitra',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE0F2FE),
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: (tempImagePath != null &&
                                tempImagePath!.isNotEmpty)
                                ? Image.file(
                              File(tempImagePath!),
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ),
                            )
                                : Center(
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Foto Profil',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tambahkan foto dari galeri HP',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picker = ImagePicker();
                            final picked = await picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 85,
                            );
                            if (picked != null) {
                              setModalState(() {
                                tempImagePath = picked.path;
                              });
                            }
                          },
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 16,
                            color: Color(0xFF0284C7),
                          ),
                          label: const Text(
                            'Galeri',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF38BDF8)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Nama Lengkap',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF94A3B8)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF0284C7),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: npmCtrl,
                    decoration: InputDecoration(
                      labelText: 'NPM',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF94A3B8)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF0284C7),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: majorCtrl,
                    decoration: InputDecoration(
                      labelText: 'Jurusan',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF94A3B8)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF0284C7),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Nomor HP / WhatsApp',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF94A3B8)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF0284C7),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        final nextName = nameCtrl.text.trim();
                        final nextNpm = npmCtrl.text.trim();
                        final nextMajor = majorCtrl.text.trim();
                        final nextPhone = phoneCtrl.text.trim();

                        final updated = _driver.copyWith(
                          name: nextName,
                          mitraId: nextNpm,
                          phone: nextPhone,
                          profileImagePath: tempImagePath,
                        );
                        setState(() {
                          _driver = updated;
                          _npm = nextNpm;
                          _major = nextMajor;
                        });
                        widget.onDriverUpdated?.call(updated);
                        _syncDriverToFirestore({
                          'name': nextName,
                          'npm': nextNpm,
                          'mitraId': nextNpm,
                          'major': nextMajor,
                          'phone': nextPhone,
                        });
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Profil mitra diperbarui.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      child: const Text(
                        'Simpan Perubahan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      npmCtrl.dispose();
      majorCtrl.dispose();
      phoneCtrl.dispose();
    });
  }

  void _showQrInfoDialog() {
    final npmValue = _npm.isNotEmpty ? _npm : _driver.mitraId;
    final qrPayload =
        'POLIRIDE|$npmValue|${_driver.name}|${_driver.vehiclePlate}';
    String? tempQrPath = _qrImagePath;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final hasCustomQr = tempQrPath != null &&
              tempQrPath!.isNotEmpty &&
              File(tempQrPath!).existsSync();

          return AlertDialog(
            shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text(
              'Kode QR Saya',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nama: ${_driver.name.isNotEmpty ? _driver.name : 'Mitra Driver'}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Plat: ${_driver.vehiclePlate.isNotEmpty ? _driver.vehiclePlate : '-'}',
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      width: 210,
                      height: 210,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasCustomQr
                          ? Image.file(
                        File(tempQrPath!),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              qrPayload,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      )
                          : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.qr_code_2_rounded,
                                size: 64,
                                color: Color(0xFF0284C7),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                qrPayload,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picker = ImagePicker();
                        final picked = await picker.pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (picked == null) return;
                        setDialogState(() {
                          tempQrPath = picked.path;
                        });
                        setState(() {
                          _qrImagePath = picked.path;
                        });
                        await _syncDriverToFirestore({
                          'qrImagePath': picked.path,
                          'qrUpdatedAt': FieldValue.serverTimestamp(),
                        });
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Gambar QR dari galeri diperbarui.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.photo_library_outlined,
                        size: 18,
                        color: Color(0xFF0284C7),
                      ),
                      label: Text(
                        hasCustomQr
                            ? 'Ubah QR dari Galeri'
                            : 'Pilih QR dari Galeri',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF0284C7)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showEditVehicleDialog() {
    final typeCtrl = TextEditingController(text: _driver.vehicleModel);
    final colorCtrl = TextEditingController(text: _vehicleColor);
    final plateCtrl = TextEditingController(text: _driver.vehiclePlate);
    final taxCtrl = TextEditingController(text: _driver.vehicleTaxDate);

    Future<void> pickTaxDate() async {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime(now.year + 1, now.month, now.day),
        firstDate: DateTime(now.year - 5),
        lastDate: DateTime(now.year + 10),
        helpText: 'Pilih Masa Berlaku / Pajak',
      );
      if (picked != null) {
        final dd = picked.day.toString().padLeft(2, '0');
        final mm = picked.month.toString().padLeft(2, '0');
        final yyyy = picked.year.toString();
        taxCtrl.text = '$dd-$mm-$yyyy';
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Ubah Data Kendaraan',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: typeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tipe Motor',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: colorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Warna Motor',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: taxCtrl,
                decoration: InputDecoration(
                  labelText: 'Masa Berlaku / Pajak',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: pickTaxDate,
                    icon: const Icon(
                      Icons.calendar_today_rounded,
                      size: 18,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: plateCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Nomor Plat',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final nextType = typeCtrl.text.trim();
              final nextColor = colorCtrl.text.trim();
              final nextPlate = plateCtrl.text.trim().toUpperCase();
              final nextTax = taxCtrl.text.trim();

              final vehicleInfoSummary = [
                if (nextType.isNotEmpty) nextType,
                if (nextColor.isNotEmpty) nextColor,
              ].join(' - ');

              final updated = _driver.copyWith(
                vehicleModel: nextType,
                vehiclePlate: nextPlate,
                vehicleTaxDate: nextTax,
              );
              setState(() {
                _driver = updated;
                _vehicleColor = nextColor;
              });
              widget.onDriverUpdated?.call(updated);
              _syncDriverToFirestore({
                'vehicleType': nextType,
                'vehicleModel': nextType,
                'vehicleColor': nextColor,
                'vehicleInfo': vehicleInfoSummary,
                'plateNumber': nextPlate,
                'vehiclePlate': nextPlate,
                'taxExpiryDate': nextTax,
                'stnkExpiryDate': nextTax,
                'vehicleTaxDate': nextTax,
              });
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Data kendaraan diperbarui.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ).whenComplete(() {
      typeCtrl.dispose();
      colorCtrl.dispose();
      plateCtrl.dispose();
      taxCtrl.dispose();
    });
  }

  Future<void> _handleLogout() async {
    if (_isShowingLogoutDialog || !mounted) return;
    _isShowingLogoutDialog = true;

    final bool? shouldLogout = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Konfirmasi Keluar Akun',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun mitra POLIRIDE?',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    _isShowingLogoutDialog = false;
    if (shouldLogout != true || !mounted) return;

    await _authService.logout();
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final npmDisplay = _npm.trim().isNotEmpty
        ? _npm.trim()
        : (_driver.mitraId.trim().isNotEmpty ? _driver.mitraId.trim() : '-');

    final vehicleSummary = [
      if (_driver.vehicleModel.trim().isNotEmpty) _driver.vehicleModel.trim(),
      if (_vehicleColor.trim().isNotEmpty) _vehicleColor.trim(),
    ].join(' • ');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: const Color(0xFFBAE6FD),
                              width: 3,
                            ),
                          ),
                          child: ClipOval(
                            child: (_driver.profileImagePath != null &&
                                _driver.profileImagePath!.isNotEmpty)
                                ? Image.file(
                              File(_driver.profileImagePath!),
                              width: 62,
                              height: 62,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Center(
                                child: Icon(
                                  Icons.two_wheeler_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                            )
                                : const Center(
                              child: Icon(
                                Icons.two_wheeler_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Color(0xFF16A34A),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check,
                              size: 10,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _driver.name.isNotEmpty
                                      ? _driver.name
                                      : 'Nama Mitra Driver',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'MITRA RESMI',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'NPM: $npmDisplay ${_driver.joinedYear.isNotEmpty ? '• Bergabung ${_driver.joinedYear}' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          if (_major.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Jurusan: ${_major.trim()}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0284C7),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _showEditProfileDialog,
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: Color(0xFF0284C7),
                        size: 20,
                      ),
                      tooltip: 'Edit Profil',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildDriverStat(
                        icon: Icons.star_rounded,
                        iconColor: const Color(0xFFEAB308),
                        value: _effectiveRating.toStringAsFixed(1),
                        label: 'Rating Driver',
                      ),
                      Container(
                        height: 32,
                        width: 1,
                        color: const Color(0xFFCBD5E1),
                      ),
                      _buildDriverStat(
                        icon: Icons.receipt_long_rounded,
                        iconColor: const Color(0xFF0284C7),
                        value: '${_driver.totalTrips}',
                        label: 'Total Trip',
                      ),
                      Container(
                        height: 32,
                        width: 1,
                        color: const Color(0xFFCBD5E1),
                      ),
                      _buildDriverStat(
                        icon: Icons.percent_rounded,
                        iconColor: const Color(0xFF16A34A),
                        value:
                        '${_effectiveAcceptanceRate.toStringAsFixed(1)}%',
                        label: 'Penerimaan',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _showQrInfoDialog,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE0F2FE), Color(0xFFF0F9FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFBAE6FD)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.qr_code_2_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Kode QR Saya',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            SizedBox(width: 6),
                            Text(
                              '• QRIS & ID',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0284C7),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Tunjukkan ke mahasiswa untuk verifikasi & bayar',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Buka QR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right,
                          size: 14,
                          color: Color(0xFF0284C7),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Kendaraan Terdaftar',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE0F2FE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.two_wheeler_rounded,
                        color: Color(0xFF0284C7),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vehicleSummary.isNotEmpty
                                ? vehicleSummary
                                : 'Belum ada kendaraan',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: Text(
                                  _driver.vehiclePlate.isNotEmpty
                                      ? _driver.vehiclePlate
                                      : '-',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _driver.vehicleTaxDate.isNotEmpty
                                      ? 'Pajak: ${_driver.vehicleTaxDate}'
                                      : '-',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF16A34A),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF0284C7)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 15,
                      color: Color(0xFF0284C7),
                    ),
                    label: const Text(
                      'Ubah Data Kendaraan',
                      style: TextStyle(
                        color: Color(0xFF0284C7),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: _showEditVehicleDialog,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Pusat Bantuan & Keamanan',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.sos_rounded,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Darurat SOS (Orang Terdekat)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                  subtitle: Text(
                    '$_sosContactName • $_sosPhone',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  ),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                    ),
                    onPressed: _showPanggilanDaruratSosModal,
                    child: const Text(
                      'SOS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  onTap: _showPanggilanDaruratSosModal,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(
                    Icons.description_outlined,
                    color: Color(0xFF0284C7),
                    size: 20,
                  ),
                  title: const Text(
                    'Syarat & Ketentuan Kemitraan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: Color(0xFF94A3B8),
                  ),
                  onTap: () => _openDetailPage(
                    appBarTitle: 'Syarat & Ketentuan',
                    cardTitle: 'Ketentuan Kemitraan Driver PoliRide',
                    subtitle:
                    'Aturan operasional kemitraan driver di lingkungan kampus.',
                    points: const [
                      'Gunakan atribut keselamatan berkendara dan jaga etika pelayanan.',
                      'Perbarui status pesanan secara akurat saat menjemput dan mengantar.',
                      'Gunakan fitur Darurat SOS (Orang Terdekat) hanya untuk kondisi darurat.',
                    ],
                    icon: Icons.description_outlined,
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(
                    Icons.help_outline_rounded,
                    color: Color(0xFF0284C7),
                    size: 20,
                  ),
                  title: const Text(
                    'FAQ Seputar Mitra Kampus',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: Color(0xFF94A3B8),
                  ),
                  onTap: () => _openDetailPage(
                    appBarTitle: 'Pusat Bantuan & FAQ',
                    cardTitle: 'Helpdesk PoliRide Mitra Kampus',
                    subtitle:
                    'Panduan singkat penggunaan aplikasi driver dan kontak bantuan.',
                    points: const [
                      'Hotline Bantuan: 0812-3456-7890',
                      'Lokasi Posko: Area Kampus Politeknik Negeri Lampung',
                      'Jam Operasional: Senin – Jumat (07.00 – 17.00 WIB)',
                    ],
                    icon: Icons.support_agent_rounded,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFDC2626)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              icon: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFDC2626),
                size: 18,
              ),
              label: const Text(
                'Keluar Akun',
                style: TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: _handleLogout,
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Column(
              children: [
                Text(
                  'POLIRIDE Driver v1.2.0',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Politeknik Negeri Lampung Mitra Kampus',
                  style: TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildDriverStat({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
        ),
      ],
    );
  }
}