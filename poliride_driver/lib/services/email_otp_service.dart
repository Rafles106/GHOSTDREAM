import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

class EmailOtpService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Random _random = Random.secure();

  static const String _collectionName = 'email_otps';
  static const Duration _otpTtl = Duration(minutes: 5);

  static const String _emailJsUrl = 'https://api.emailjs.com/api/v1.0/email/send';
  static const String _serviceId = 'service_p9mu5m8';
  static const String _templateId = 'template_t3p4utl';
  static const String _publicKey = 'A9eh0YxvJYwPqlyez';

  String _generateOtpCode() {
    final code = 100000 + _random.nextInt(900000);
    return code.toString();
  }

  String _docId(String email, String purpose) {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPurpose = purpose.trim().toLowerCase();
    return '${cleanPurpose}_$cleanEmail';
  }

  Future<void> _sendViaEmailJs({
    required String toEmail,
    required String otpCode,
    required String purpose,
  }) async {
    final response = await http.post(
      Uri.parse(_emailJsUrl),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'service_id': _serviceId,
        'template_id': _templateId,
        'user_id': _publicKey,
        'template_params': {
          'to_email': toEmail,
          'otp_code': otpCode,
          'purpose': purpose,
        },
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Gagal mengirim email OTP (${response.statusCode}): ${response.body}',
      );
    }
  }

  /// Membuat OTP 6 digit untuk email pribadi (`purpose`: `'register'` atau `'reset_password'`)
  /// lalu mengirimkannya ke email tujuan melalui EmailJS.
  Future<void> sendOtpToEmail({
    required String email,
    required String purpose,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPurpose = purpose.trim().toLowerCase();

    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw Exception('Alamat email pribadi tidak valid.');
    }

    final otpCode = _generateOtpCode();
    final expiresAt = DateTime.now().add(_otpTtl);
    final docRef = _firestore.collection(_collectionName).doc(_docId(cleanEmail, cleanPurpose));

    await docRef.set({
      'email': cleanEmail,
      'purpose': cleanPurpose,
      'otp': otpCode,
      'verified': false,
      'expiresAt': Timestamp.fromDate(expiresAt),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    try {
      await _sendViaEmailJs(
        toEmail: cleanEmail,
        otpCode: otpCode,
        purpose: cleanPurpose,
      );
    } catch (_) {
      // Hapus dokumen OTP jika pengiriman email gagal agar tidak ada OTP yatim
      await docRef.delete().catchError((_) {});
      rethrow;
    }
  }

  /// Memverifikasi kode OTP 6 digit dan mengecek masa berlakunya.
  Future<bool> verifyOtp({
    required String email,
    required String purpose,
    required String inputOtp,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanOtp = inputOtp.trim();
    if (cleanOtp.length != 6) return false;

    final docRef = _firestore.collection(_collectionName).doc(_docId(cleanEmail, purpose));
    final snapshot = await docRef.get();
    if (!snapshot.exists) return false;

    final data = snapshot.data();
    if (data == null) return false;

    final savedOtp = (data['otp'] ?? '').toString().trim();
    final expiresAt = data['expiresAt'] as Timestamp?;
    final alreadyVerified = data['verified'] == true;

    if (alreadyVerified) return false;
    if (expiresAt == null || DateTime.now().isAfter(expiresAt.toDate())) {
      return false;
    }
    if (savedOtp != cleanOtp) {
      return false;
    }

    await docRef.update({
      'verified': true,
      'verifiedAt': FieldValue.serverTimestamp(),
    });
    return true;
  }

  /// Menghapus dokumen OTP setelah alur selesai (opsional).
  Future<void> clearOtp({
    required String email,
    required String purpose,
  }) async {
    await _firestore
        .collection(_collectionName)
        .doc(_docId(email, purpose))
        .delete();
  }
}