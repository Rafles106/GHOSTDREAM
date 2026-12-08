import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/user_model.dart';

class AuthService extends ChangeNotifier {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal() {
    _auth.authStateChanges().listen((firebaseUser) async {
      if (firebaseUser == null) {
        _currentUser = null;
        _photoBytes = null;
        _ktmBytes = null;
        notifyListeners();
      } else if (_currentUser == null || _currentUser!.id != firebaseUser.uid) {
        await ensureSessionLoaded();
      }
    });
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  UserModel? _currentUser;
  Uint8List? _photoBytes;
  Uint8List? _ktmBytes;

  UserModel? get currentUser => _currentUser;
  Uint8List? get photoBytes => _photoBytes;
  Uint8List? get ktmBytes => _ktmBytes;
  bool get isLoggedIn => _auth.currentUser != null || _currentUser != null;

  Uint8List? _decodePhoto(UserModel user, Map<String, dynamic> rawData) {
    final encoded = user.profilePicture.isNotEmpty
        ? user.profilePicture
        : (rawData['photoBase64'] ?? '').toString();

    if (encoded.isNotEmpty) {
      try {
        return base64Decode(encoded);
      } catch (_) {}
    }

    final legacyPath = (rawData['photoPath'] ?? '').toString();
    if (legacyPath.isNotEmpty) {
      try {
        final file = File(legacyPath);
        if (file.existsSync()) {
          return file.readAsBytesSync();
        }
      } catch (_) {}
    }
    return null;
  }

  Uint8List? _decodeKtm(UserModel user) {
    if (user.ktmPicture.isNotEmpty) {
      try {
        return base64Decode(user.ktmPicture);
      } catch (_) {}
    }
    return null;
  }

  Future<UserModel?> ensureSessionLoaded() async {
    if (_currentUser != null) {
      return _currentUser;
    }

    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) {
      return null;
    }

    try {
      final uid = firebaseUser.uid;
      final doc = await _db.collection('passengers').doc(uid).get();
      final data = doc.data() ?? {};

      final user = UserModel.fromJson({
        ...data,
        'id': data['id'] ?? uid,
        'email': (data['email'] ?? firebaseUser.email ?? '').toString(),
      });

      _photoBytes = _decodePhoto(user, data);
      _ktmBytes = _decodeKtm(user);
      _currentUser = user;
      notifyListeners();
      return user;
    } catch (_) {
      return null;
    }
  }

  Future<String> _resolveEmailForLogin(String rawInput) async {
    if (rawInput.contains('@')) {
      return rawInput;
    }

    final snapPassengers = await _db
        .collection('passengers')
        .where('npm', isEqualTo: rawInput)
        .limit(1)
        .get();

    if (snapPassengers.docs.isNotEmpty) {
      final email = (snapPassengers.docs.first.data()['email'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (email.contains('@')) return email;
    }

    final snapUsers = await _db
        .collection('users')
        .where('npm', isEqualTo: rawInput)
        .limit(1)
        .get();

    if (snapUsers.docs.isNotEmpty) {
      final email = (snapUsers.docs.first.data()['email'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (email.contains('@')) return email;
    }

    throw Exception(
      'Akun untuk NPM "$rawInput" tidak ditemukan. Masukkan email pribadi Anda.',
    );
  }

  Future<UserModel> login({
    required String identifier,
    required String password,
  }) async {
    final rawInput = identifier.trim().toLowerCase();
    if (rawInput.isEmpty || password.trim().isEmpty) {
      throw Exception('NPM / Email Pribadi dan Kata Sandi wajib diisi');
    }

    if (password.length < 6) {
      throw Exception('Kata sandi minimal 6 karakter');
    }

    try {
      final String emailToUse = await _resolveEmailForLogin(rawInput);

      final credential = await _auth.signInWithEmailAndPassword(
        email: emailToUse,
        password: password,
      );

      final uid = credential.user!.uid;
      final doc = await _db.collection('passengers').doc(uid).get();
      final data = doc.data() ?? {};

      final user = UserModel.fromJson({
        ...data,
        'id': data['id'] ?? uid,
        'npm': (data['npm'] ?? (!rawInput.contains('@') ? rawInput : ''))
            .toString(),
        'email': (data['email'] ?? credential.user?.email ?? '').toString(),
      });

      _photoBytes = _decodePhoto(user, data);
      _ktmBytes = _decodeKtm(user);
      _currentUser = user;
      notifyListeners();
      return user;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<UserModel> register({
    required String name,
    required String npm,
    required String email,
    required String phone,
    required String password,
    String major = '',
    String gender = '',
    String angkatan = '',
    String semester = '',
    String status = '',
    String profilePicture = '',
    String ktmPicture = '',
  }) async {
    final cleanName = name.trim();
    final cleanNpm = npm.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanPhone = phone.trim();
    final cleanMajor = major.trim();
    final cleanGender = gender.trim();

    if (cleanName.isEmpty ||
        cleanNpm.isEmpty ||
        cleanEmail.isEmpty ||
        password.trim().isEmpty) {
      throw Exception('Semua data wajib diisi');
    }

    if (!cleanEmail.contains('@')) {
      throw Exception('Format email pribadi tidak valid');
    }

    if (password.length < 6) {
      throw Exception('Kata sandi minimal 6 karakter');
    }

    User? createdUser;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      createdUser = credential.user;
      final uid = createdUser!.uid;

      final user = UserModel(
        id: uid,
        npm: cleanNpm,
        name: cleanName,
        email: cleanEmail,
        major: cleanMajor,
        phone: cleanPhone,
        gender: cleanGender,
        angkatan: angkatan.trim(),
        semester: semester.trim(),
        status: status.trim(),
        profilePicture: profilePicture,
        ktmPicture: ktmPicture,
        balance: 0.0,
        points: 0,
        tier: '',
        rating: 0.0,
      );

      await _db.collection('passengers').doc(uid).set({
        ...user.toJson(),
        'uid': uid,
        'role': 'passenger',
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _currentUser = user;
      _photoBytes =
      profilePicture.isNotEmpty ? base64Decode(profilePicture) : null;
      _ktmBytes = ktmPicture.isNotEmpty ? base64Decode(ktmPicture) : null;
      notifyListeners();
      return user;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      if (createdUser != null) {
        try {
          await createdUser.delete();
        } catch (_) {}
      }
      throw Exception('Gagal mendaftarkan akun penumpang: $e');
    }
  }

  Future<void> topUpBalance(double amount) async {
    if (_currentUser == null) return;
    final updatedBalance = _currentUser!.balance + amount;
    final updatedPoints = _currentUser!.points + (amount / 1000).round();

    _currentUser = _currentUser!.copyWith(
      balance: updatedBalance,
      points: updatedPoints,
    );
    notifyListeners();

    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await _db.collection('passengers').doc(uid).set({
        'balance': updatedBalance,
        'points': updatedPoints,
      }, SetOptions(merge: true));
    }
  }

  Future<void> deductBalance(double amount) async {
    if (_currentUser == null || _currentUser!.balance < amount) return;
    final updatedBalance = _currentUser!.balance - amount;

    _currentUser = _currentUser!.copyWith(balance: updatedBalance);
    notifyListeners();

    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await _db.collection('passengers').doc(uid).set({
        'balance': updatedBalance,
      }, SetOptions(merge: true));
    }
  }

  Future<void> updateProfile({
    required String name,
    required String npm,
    required String major,
    String? phone,
    String? gender,
    String? angkatan,
    String? semester,
    String? status,
    String? photoPath,
  }) async {
    if (_currentUser == null) return;
    final cleanName = name.trim();
    final cleanNpm = npm.trim();
    final cleanMajor = major.trim();
    final cleanPhone = phone?.trim() ?? _currentUser!.phone;

    String updatedPicture = _currentUser!.profilePicture;
    if (photoPath != null && photoPath.isNotEmpty) {
      final file = File(photoPath);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        _photoBytes = bytes;
        updatedPicture = base64Encode(bytes);
      }
    }

    _currentUser = _currentUser!.copyWith(
      name: cleanName,
      npm: cleanNpm,
      phone: cleanPhone,
      major: cleanMajor,
      gender: gender?.trim() ?? _currentUser!.gender,
      angkatan: angkatan?.trim() ?? _currentUser!.angkatan,
      semester: semester?.trim() ?? _currentUser!.semester,
      status: status?.trim() ?? _currentUser!.status,
      profilePicture: updatedPicture,
    );
    notifyListeners();

    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await _db.collection('passengers').doc(uid).set({
        ..._currentUser!.toJson(),
        'uid': uid,
      }, SetOptions(merge: true));
    }
  }

  Future<void> logout() async {
    await _auth.signOut();
    _currentUser = null;
    _photoBytes = null;
    _ktmBytes = null;
    notifyListeners();
  }

  String _mapAuthError(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'Email / NPM ini sudah terdaftar.';
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'weak-password':
        return 'Kata sandi minimal 6 karakter.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'NPM / Email atau kata sandi salah.';
      case 'network-request-failed':
        return 'Koneksi internet bermasalah.';
      default:
        return 'Autentikasi gagal ($code).';
    }
  }
}