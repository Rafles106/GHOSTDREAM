import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Menyamakan format nomor HP Indonesia ke awalan `08...`
  String _normalizePhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('62')) {
      return '0${digits.substring(2)}';
    }
    return digits;
  }

  /// Mencari email pribadi terdaftar berdasarkan input Email, NPM/ID, atau No. HP.
  Future<String> resolveEmailByIdentifier(String rawInput) async {
    final input = rawInput.trim();
    if (input.isEmpty) {
      throw Exception('Email pribadi, NPM, atau Nomor HP wajib diisi.');
    }

    if (input.contains('@')) {
      return input.toLowerCase();
    }

    final byNpm = await _db
        .collection('drivers')
        .where('npm', isEqualTo: input)
        .limit(1)
        .get()
        .timeout(const Duration(seconds: 15));

    if (byNpm.docs.isNotEmpty) {
      final email = (byNpm.docs.first.data()['email'] ?? '').toString().trim();
      if (email.contains('@')) return email.toLowerCase();
    }

    final normalizedPhone = _normalizePhone(input);
    if (normalizedPhone.isNotEmpty) {
      final byPhone = await _db
          .collection('drivers')
          .where('phone', isEqualTo: normalizedPhone)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 15));

      if (byPhone.docs.isNotEmpty) {
        final email =
        (byPhone.docs.first.data()['email'] ?? '').toString().trim();
        if (email.contains('@')) return email.toLowerCase();
      }

      if (normalizedPhone != input) {
        final byRawPhone = await _db
            .collection('drivers')
            .where('phone', isEqualTo: input)
            .limit(1)
            .get()
            .timeout(const Duration(seconds: 15));

        if (byRawPhone.docs.isNotEmpty) {
          final email =
          (byRawPhone.docs.first.data()['email'] ?? '').toString().trim();
          if (email.contains('@')) return email.toLowerCase();
        }
      }
    }

    throw Exception(
      'Akun tidak ditemukan. Periksa kembali Email pribadi, NPM, atau Nomor HP Anda.',
    );
  }

  /// Login menggunakan Email pribadi, NPM/ID, atau Nomor HP + Kata Sandi.
  Future<UserModel> login({
    required String identifier,
    required String password,
  }) async {
    final rawInput = identifier.trim();
    if (rawInput.isEmpty || password.trim().isEmpty) {
      throw Exception('Email/NPM/No. HP dan Kata Sandi wajib diisi');
    }

    if (password.length < 6) {
      throw Exception('Kata sandi minimal 6 karakter');
    }

    try {
      final emailToUse = await resolveEmailByIdentifier(rawInput);

      final credential = await _auth
          .signInWithEmailAndPassword(
        email: emailToUse,
        password: password,
      )
          .timeout(const Duration(seconds: 20));

      final uid = credential.user!.uid;
      await _waitForAuthTokenSync(credential.user!);

      final doc = await _db
          .collection('drivers')
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 20));

      if (!doc.exists || doc.data() == null) {
        await _safeSignOut();
        throw Exception(
          'Data profil pengemudi tidak ditemukan di database. Hubungi Admin PoliRIDE.',
        );
      }

      final data = doc.data()!;
      final status =
      (data['status'] ?? 'Pending').toString().trim().toLowerCase();

      if (status == 'pending' || status == 'menunggu') {
        await _safeSignOut();
        throw Exception(
          'Akun kamu masih menunggu verifikasi dokumen oleh Admin.',
        );
      }
      if (status != 'aktif') {
        await _safeSignOut();
        throw Exception(
          'Akun kamu sedang dinonaktifkan/suspended. Hubungi Admin PoliRIDE.',
        );
      }

      return UserModel.fromJson({
        ...data,
        'id': uid,
        'email': (data['email'] ?? credential.user?.email ?? '').toString(),
      });
    } on TimeoutException {
      throw Exception(
        'Koneksi ke server terlalu lambat. Periksa internet lalu coba lagi.',
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Registrasi akun pengemudi baru
  Future<UserModel> register({
    required String name,
    required String npm,
    required String email,
    required String phone,
    required String gender,
    required String major,
    required String password,
    String plateNumber = '',
    String vehicleType = '',
    String vehicleColor = '',
    String taxExpiryDate = '',
    String ktmPicture = '',
    String stnkPicture = '',
    bool isEmailVerified = true,
  }) async {
    final cleanName = name.trim();
    final cleanNpm = npm.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanPhone = _normalizePhone(phone.trim());
    final cleanMajor = major.trim();
    final cleanPlate = plateNumber.trim().toUpperCase();
    final cleanVehicleType = vehicleType.trim();
    final cleanVehicleColor = vehicleColor.trim();
    final cleanTaxExpiry = taxExpiryDate.trim();

    if (cleanName.isEmpty ||
        cleanNpm.isEmpty ||
        cleanEmail.isEmpty ||
        password.trim().isEmpty) {
      throw Exception('Semua data berbintang (*) wajib diisi');
    }

    if (!cleanEmail.contains('@')) {
      throw Exception('Format email pribadi tidak valid');
    }

    if (password.length < 6) {
      throw Exception('Kata sandi minimal 6 karakter');
    }

    if (ktmPicture.length + stnkPicture.length > 850000) {
      throw Exception(
        'Ukuran foto identitas & STNK terlalu besar. Ambil ulang foto yang lebih kecil.',
      );
    }

    User? createdUser;

    try {
      final credential = await _auth
          .createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      )
          .timeout(const Duration(seconds: 20));

      createdUser = credential.user;
      final uid = createdUser!.uid;

      await _waitForAuthTokenSync(createdUser);

      final userModel = UserModel(
        id: uid,
        npm: cleanNpm,
        name: cleanName,
        email: cleanEmail,
        major: cleanMajor,
        phone: cleanPhone,
        gender: gender,
        status: 'Pending',
        balance: 0.0,
        points: 0,
        tier: 'Bronze',
        rating: 0.0,
      );

      final vehicleInfoSummary = [
        if (cleanVehicleType.isNotEmpty) cleanVehicleType,
        if (cleanVehicleColor.isNotEmpty) cleanVehicleColor,
      ].join(' - ');

      final docRef = _db.collection('drivers').doc(uid);
      final payload = {
        ...userModel.toJson(),
        'role': 'driver',
        'isOnline': false,
        'isOnTrip': false,
        'activeOrderId': null,
        'emailVerified': isEmailVerified,
        'plateNumber': cleanPlate,
        'vehicleType': cleanVehicleType,
        'vehicleColor': cleanVehicleColor,
        'vehicleInfo': vehicleInfoSummary,
        'taxExpiryDate': cleanTaxExpiry,
        'stnkExpiryDate': cleanTaxExpiry,
        'ktmPicture': ktmPicture,
        'stnkPicture': stnkPicture,
        'createdAt': FieldValue.serverTimestamp(),
      };

      Future<void> writeProfile() async {
        await docRef.set(payload).timeout(const Duration(seconds: 30));
      }

      try {
        try {
          await writeProfile();
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied') {
            await createdUser
                .getIdToken(true)
                .timeout(const Duration(seconds: 10));
            await Future.delayed(const Duration(milliseconds: 1200));
            await writeProfile();
          } else {
            rethrow;
          }
        }
      } on TimeoutException {
        bool confirmedOnServer = false;
        try {
          final check = await docRef
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 10));
          confirmedOnServer = check.exists;
        } catch (_) {
          confirmedOnServer = false;
        }

        if (!confirmedOnServer) {
          await _rollbackCreatedUser(createdUser);
          throw Exception(
            'Koneksi terlalu lambat dan data gagal tersimpan. Coba ganti jaringan lalu daftar ulang.',
          );
        }
      }

      await _safeSignOut();
      return userModel;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e.code));
    } on FirebaseException catch (e) {
      if (createdUser != null && _auth.currentUser?.uid == createdUser.uid) {
        await _rollbackCreatedUser(createdUser);
      }
      throw Exception('Firestore menolak (${e.code}): ${e.message ?? e.code}');
    } catch (e) {
      if (createdUser != null && _auth.currentUser?.uid == createdUser.uid) {
        await _rollbackCreatedUser(createdUser);
      }
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<String> sendPasswordReset(String rawIdentifier) async {
    try {
      final email = await resolveEmailByIdentifier(rawIdentifier);
      await _auth
          .sendPasswordResetEmail(email: email)
          .timeout(const Duration(seconds: 15));
      return email;
    } on TimeoutException {
      throw Exception('Koneksi lambat saat mengirim email pemulihan sandi.');
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _waitForAuthTokenSync(User user) async {
    try {
      await user.getIdToken(true).timeout(const Duration(seconds: 10));
      await _auth
          .idTokenChanges()
          .firstWhere((u) => u?.uid == user.uid)
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 700));
  }

  Future<void> _safeSignOut() async {
    try {
      await _auth.signOut().timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _rollbackCreatedUser(User? user) async {
    if (user == null) return;
    try {
      await user.delete().timeout(const Duration(seconds: 10));
    } catch (_) {
      await _safeSignOut();
    }
  }

  Future<void> logout() async {
    await _safeSignOut();
  }

  String _mapAuthError(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'Email pribadi ini sudah terdaftar.';
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'weak-password':
        return 'Kata sandi minimal 6 karakter.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email/NPM/No. HP atau kata sandi salah.';
      case 'network-request-failed':
        return 'Koneksi internet bermasalah.';
      default:
        return 'Autentikasi gagal ($code).';
    }
  }
}