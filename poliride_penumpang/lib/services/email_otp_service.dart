import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

class EmailOtpService {
  EmailOtpService._();
  static final EmailOtpService instance = EmailOtpService._();

  // Konfigurasi EmailJS
  static const String _serviceId = 'service_p9mu5m8';
  static const String _templateId = 'template_t3p4utl';
  static const String _publicKey = 'A9eh0YxvJYwPqlyez';
  static const String _emailJsEndpoint =
      'https://api.emailjs.com/api/v1.0/email/send';

  // Konfigurasi Firestore & durasi OTP
  static const String _collectionName = 'passenger_otps';
  static const Duration otpLifetime = Duration(minutes: 5);
  static const Duration resendCooldown = Duration(seconds: 60);

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Random _random = Random.secure();

  /// Membuat kode OTP acak 6 digit (100000 - 999999).
  String generateSixDigitOtp() {
    final number = 100000 + _random.nextInt(900000);
    return number.toString();
  }

  /// Membuat ID dokumen unik berdasarkan email dan tujuan ('register' / 'login').
  String _docId(String email, String purpose) {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPurpose = purpose.trim().toLowerCase();
    return '${cleanEmail}_$cleanPurpose';
  }

  /// Validasi format email sederhana.
  bool _isValidEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return false;
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    return regex.hasMatch(trimmed);
  }

  /// Mengecek apakah masih dalam masa tunggu kirim ulang OTP.
  /// Mengembalikan sisa detik jika masih cooldown, atau 0 jika sudah bisa kirim ulang.
  Future<int> getRemainingCooldownSeconds({
    required String email,
    required String purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_isValidEmail(normalizedEmail)) return 0;

    final docId = _docId(normalizedEmail, purpose);
    final doc = await _firestore.collection(_collectionName).doc(docId).get();
    if (!doc.exists || doc.data() == null) return 0;

    final data = doc.data()!;
    final lastSentTs = data['lastSentAt'] as Timestamp?;
    if (lastSentTs == null) return 0;

    final elapsed = DateTime.now().difference(lastSentTs.toDate());
    final remaining = resendCooldown.inSeconds - elapsed.inSeconds;
    return remaining > 0 ? remaining : 0;
  }

  /// Mengirim kode OTP 6 digit ke email via EmailJS dan menyimpannya ke Firestore.
  Future<void> sendOtp({
    required String email,
    required String purpose, // 'register' atau 'login'
    String? name,
    bool enforceCooldown = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedPurpose = purpose.trim().toLowerCase();

    if (!_isValidEmail(normalizedEmail)) {
      throw Exception('Alamat email tidak valid.');
    }

    if (normalizedPurpose != 'register' && normalizedPurpose != 'login') {
      throw Exception('Tujuan OTP tidak valid.');
    }

    final docId = _docId(normalizedEmail, normalizedPurpose);

    if (enforceCooldown) {
      final remainingSeconds = await getRemainingCooldownSeconds(
        email: normalizedEmail,
        purpose: normalizedPurpose,
      );
      if (remainingSeconds > 0) {
        throw Exception(
          'Tunggu $remainingSeconds detik sebelum mengirim ulang kode OTP.',
        );
      }
    }

    final otpCode = generateSixDigitOtp();
    final now = DateTime.now();
    final expiresAt = now.add(otpLifetime);

    final purposeLabel = normalizedPurpose == 'register'
        ? 'Registrasi Akun PoliRide Penumpang'
        : 'Login Akun PoliRide Penumpang';

    final displayName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : normalizedEmail.split('@').first;

    // Simpan data OTP ke Firestore
    await _firestore.collection(_collectionName).doc(docId).set({
      'email': normalizedEmail,
      'otp': otpCode,
      'purpose': normalizedPurpose,
      'verified': false,
      'attempts': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'lastSentAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(expiresAt),
    });

    // Kirim email OTP lewat EmailJS API
    try {
      final response = await http
          .post(
        Uri.parse(_emailJsEndpoint),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'service_id': _serviceId,
          'template_id': _templateId,
          'user_id': _publicKey,
          'template_params': {
            'to_email': normalizedEmail,
            'user_email': normalizedEmail,
            'email': normalizedEmail,
            'to_name': displayName,
            'user_name': displayName,
            'otp_code': otpCode,
            'otp': otpCode,
            'purpose': purposeLabel,
            'expires_in': '${otpLifetime.inMinutes} menit',
          },
        }),
      )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Gagal mengirim email OTP (${response.statusCode}): ${response.body}',
        );
      }
    } on TimeoutException {
      throw Exception(
        'Koneksi ke server email terlalu lama (timeout). Coba lagi.',
      );
    } on http.ClientException catch (e) {
      throw Exception('Gagal terhubung ke layanan email: ${e.message}');
    }
  }

  /// Memverifikasi kode OTP yang diinput pengguna.
  Future<bool> verifyOtp({
    required String email,
    required String purpose,
    required String inputOtp,
    int maxAttempts = 5,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedPurpose = purpose.trim().toLowerCase();
    final cleanOtp = inputOtp.trim();

    if (!_isValidEmail(normalizedEmail)) {
      throw Exception('Alamat email tidak valid.');
    }

    if (cleanOtp.length != 6) {
      throw Exception('Kode OTP harus terdiri dari 6 digit.');
    }

    final docId = _docId(normalizedEmail, normalizedPurpose);
    final docRef = _firestore.collection(_collectionName).doc(docId);
    final doc = await docRef.get();

    if (!doc.exists || doc.data() == null) {
      throw Exception(
        'Kode OTP tidak ditemukan. Silakan tekan Kirim OTP terlebih dahulu.',
      );
    }

    final data = doc.data()!;
    final savedOtp = (data['otp'] ?? '').toString().trim();
    final expiresAtTs = data['expiresAt'] as Timestamp?;
    final currentAttempts = (data['attempts'] as int?) ?? 0;

    if (currentAttempts >= maxAttempts) {
      throw Exception(
        'Terlalu banyak percobaan OTP salah. Silakan kirim ulang kode OTP baru.',
      );
    }

    if (expiresAtTs == null || DateTime.now().isAfter(expiresAtTs.toDate())) {
      throw Exception(
        'Kode OTP sudah kedaluwarsa. Silakan kirim ulang kode OTP.',
      );
    }

    if (savedOtp != cleanOtp) {
      await docRef.update({
        'attempts': FieldValue.increment(1),
      });
      final sisaPercobaan = maxAttempts - (currentAttempts + 1);
      throw Exception(
        sisaPercobaan > 0
            ? 'Kode OTP salah. Sisa percobaan: $sisaPercobaan.'
            : 'Kode OTP salah. Batas percobaan tercapai, kirim ulang OTP.',
      );
    }

    await docRef.update({
      'verified': true,
      'verifiedAt': FieldValue.serverTimestamp(),
    });

    return true;
  }

  /// Mengecek apakah dokumen OTP terakhir sudah berstatus verified.
  Future<bool> isOtpVerified({
    required String email,
    required String purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedPurpose = purpose.trim().toLowerCase();
    if (!_isValidEmail(normalizedEmail)) return false;

    final docId = _docId(normalizedEmail, normalizedPurpose);
    final doc = await _firestore.collection(_collectionName).doc(docId).get();
    if (!doc.exists || doc.data() == null) return false;

    return doc.data()!['verified'] == true;
  }

  /// Menghapus data OTP di Firestore setelah proses registrasi/login selesai.
  Future<void> clearOtp({
    required String email,
    required String purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedPurpose = purpose.trim().toLowerCase();
    if (!_isValidEmail(normalizedEmail)) return;

    final docId = _docId(normalizedEmail, normalizedPurpose);
    await _firestore
        .collection(_collectionName)
        .doc(docId)
        .delete()
        .catchError((_) {});
  }
}