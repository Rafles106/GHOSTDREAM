import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/ride_service.dart';
import '../widgets/poliride_brand.dart';
import 'login_screen.dart';
import 'notifikasi_screen.dart';

class AkunScreen extends StatefulWidget {
  final ValueChanged<int>? onSelectTab;

  const AkunScreen({super.key, this.onSelectTab});

  @override
  State<AkunScreen> createState() => _AkunScreenState();
}

class _AkunScreenState extends State<AkunScreen> {
  final AuthService _auth = AuthService();
  final NotificationService _notifService = NotificationService();
  final RideService _rideService = RideService();
  final ImagePicker _picker = ImagePicker();

  String _sosName = '';
  String _sosRelation = '';
  String _sosPhone = '';

  @override
  void initState() {
    super.initState();
    _auth.addListener(_refresh);
    _notifService.addListener(_refresh);
    if (_auth.currentUser == null) {
      _auth.ensureSessionLoaded();
    }
    _loadSosContact();
  }

  @override
  void dispose() {
    _auth.removeListener(_refresh);
    _notifService.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Widget _buildTopProfileAvatar(String displayName) {
    final photoBytes = _auth.photoBytes;
    return InkWell(
      onTap: _showEditProfileDialog,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(right: 12, left: 2),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF0284C7),
          border: Border.all(color: const Color(0xFFBAE6FD), width: 1.5),
        ),
        child: ClipOval(
          child: photoBytes != null
              ? Image.memory(
            photoBytes,
            width: 32,
            height: 32,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          )
              : Center(
            child: displayName.isNotEmpty
                ? Text(
              displayName[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            )
                : const Icon(
              Icons.person_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }

  String _sosStorageKey() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final npm = _auth.currentUser?.npm ?? '';
    return uid.isNotEmpty ? uid : (npm.isNotEmpty ? npm : 'guest');
  }

  Future<void> _loadSosContact() async {
    final prefs = await SharedPreferences.getInstance();
    final key = _sosStorageKey();

    String name = prefs.getString('sos_name_$key') ?? '';
    String relation = prefs.getString('sos_relation_$key') ?? '';
    String phone = prefs.getString('sos_phone_$key') ?? '';

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('passengers')
            .doc(uid)
            .get();
        final data = doc.data();
        if (data != null) {
          final remotePhone = (data['sosPhone'] ?? '').toString().trim();
          if (remotePhone.isNotEmpty) {
            name = (data['sosName'] ?? name).toString();
            relation = (data['sosRelation'] ?? relation).toString();
            phone = remotePhone;
            await prefs.setString('sos_name_$key', name);
            await prefs.setString('sos_relation_$key', relation);
            await prefs.setString('sos_phone_$key', phone);
          }
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _sosName = name;
        _sosRelation = relation;
        _sosPhone = phone;
      });
    }
  }

  Future<void> _saveSosContact({
    required String name,
    required String relation,
    required String phone,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _sosStorageKey();

    await prefs.setString('sos_name_$key', name);
    await prefs.setString('sos_relation_$key', relation);
    await prefs.setString('sos_phone_$key', phone);

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('passengers').doc(uid).set({
          'sosName': name,
          'sosRelation': relation,
          'sosPhone': phone,
        }, SetOptions(merge: true));
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _sosName = name;
        _sosRelation = relation;
        _sosPhone = phone;
      });
    }
  }

  String _formatPhoneForWhatsApp(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0')) {
      return '62${digits.substring(1)}';
    }
    return digits;
  }

  Future<void> _triggerSosCall() async {
    if (_sosPhone.trim().isEmpty) {
      _showEditSosDialog();
      return;
    }
    final cleanNumber = _sosPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleanNumber);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak dapat membuka aplikasi telepon di perangkat ini.'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _triggerSosWhatsApp() async {
    if (_sosPhone.trim().isEmpty) {
      _showEditSosDialog();
      return;
    }

    final user = _auth.currentUser;
    final activeOrder = _rideService.activeOrder;
    final namaMhs = (user?.name ?? '').trim().isNotEmpty
        ? user!.name.trim()
        : 'Mahasiswa Polinela';
    final npmMhs =
    (user?.npm ?? '').trim().isNotEmpty ? user!.npm.trim() : '-';

    String infoTrip = '\n• Status: Sedang berada di area Kampus Polinela';
    if (activeOrder != null) {
      final driverInfo = (activeOrder.driverName ?? '').trim().isNotEmpty
          ? '${activeOrder.driverName!.trim()}${(activeOrder.plateNumber ?? '').trim().isNotEmpty ? ' (${activeOrder.plateNumber!.trim()})' : ''}'
          : 'Sedang dicari / dalam proses';
      infoTrip =
      '\n• Rute Aktif: ${activeOrder.pickup} -> ${activeOrder.destination}'
          '\n• Driver: $driverInfo';
    }

    final pesanDarurat = Uri.encodeComponent(
      'DARURAT SOS - POLIRIDE POLINELA\n'
          'Halo $_sosName, saya *$namaMhs* (NPM: $npmMhs) sedang dalam situasi darurat / bahaya dan butuh bantuan segera!$infoTrip\n\n'
          'Mohon segera hubungi saya!',
    );

    final waNumber = _formatPhoneForWhatsApp(_sosPhone);
    final waUri = Uri.parse('https://wa.me/$waNumber?text=$pesanDarurat');

    if (await canLaunchUrl(waUri)) {
      await launchUrl(waUri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('WhatsApp tidak terpasang. Mengalihkan ke panggilan...'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _triggerSosCall();
    }
  }

  void _showSosActionSheet() {
    if (_sosPhone.trim().isEmpty) {
      _showEditSosDialog();
      return;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.sos_rounded,
                  color: Color(0xFFDC2626),
                  size: 32,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Panggilan Darurat SOS',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Kontak Terdekat: $_sosName${_sosRelation.isNotEmpty ? ' ($_sosRelation)' : ''}\n$_sosPhone',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _triggerSosCall();
                  },
                  icon: const Icon(Icons.call_rounded),
                  label: const Text(
                    'Telepon Sekarang',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _triggerSosWhatsApp();
                  },
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text(
                    'Kirim Pesan Darurat WhatsApp',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _showEditSosDialog();
                },
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Ubah Nomor Orang Terdekat'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEditSosDialog() {
    final nameCtrl = TextEditingController(text: _sosName);
    final relationCtrl = TextEditingController(text: _sosRelation);
    final phoneCtrl = TextEditingController(text: _sosPhone);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Icon(Icons.sos_rounded, color: Color(0xFFDC2626)),
                        SizedBox(width: 8),
                        Text(
                          'Atur Kontak Darurat (SOS)',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Nomor ini akan langsung dihubungi saat kamu menekan tombol SOS dalam keadaan bahaya.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nama Orang Terdekat (Contoh: Ibu / Ayah)',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: relationCtrl,
                      decoration: InputDecoration(
                        labelText: 'Hubungan (Contoh: Orang Tua / Kakak / Teman)',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Nomor HP / WhatsApp Darurat',
                        hintText: 'Contoh: 081234567890',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                          final cleanPhone = phoneCtrl.text.trim();
                          final cleanName = nameCtrl.text.trim();
                          if (cleanPhone.isEmpty || cleanName.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Nama dan Nomor HP darurat wajib diisi.',
                                ),
                                backgroundColor: Color(0xFFEF4444),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }

                          setModalState(() => isSaving = true);
                          await _saveSosContact(
                            name: cleanName,
                            relation: relationCtrl.text.trim(),
                            phone: cleanPhone,
                          );

                          if (modalContext.mounted) {
                            Navigator.pop(modalContext);
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Kontak darurat SOS berhasil disimpan.',
                                ),
                                backgroundColor: Color(0xFF10B981),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isSaving
                            ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                            : const Text(
                          'Simpan Kontak SOS',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      nameCtrl.dispose();
      relationCtrl.dispose();
      phoneCtrl.dispose();
    });
  }

  Future<File?> _pickImageFromGallery() async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 320,
        maxHeight: 320,
      );
      if (picked != null) {
        return File(picked.path);
      }
    } catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuka galeri: $e'),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return null;
  }

  void _showEditProfileDialog() {
    final user = _auth.currentUser;
    final nameCtrl = TextEditingController(text: user?.name ?? '');
    final npmCtrl = TextEditingController(text: user?.npm ?? '');
    final majorCtrl = TextEditingController(text: user?.major ?? '');
    File? tempImage;
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final currentName = nameCtrl.text.trim();
            final initialLetter =
            currentName.isNotEmpty ? currentName[0].toUpperCase() : '';

            final ImageProvider? previewImage = tempImage != null
                ? FileImage(tempImage!)
                : (_auth.photoBytes != null
                ? MemoryImage(_auth.photoBytes!)
                : null);

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Edit Profil Mahasiswa',
                      style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: const Color(0xFFE0F2FE),
                            backgroundImage: previewImage,
                            child: previewImage == null
                                ? (initialLetter.isNotEmpty
                                ? Text(
                              initialLetter,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0284C7),
                              ),
                            )
                                : const Icon(
                              Icons.person_rounded,
                              size: 28,
                              color: Color(0xFF0284C7),
                            ))
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Foto Profil',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  previewImage != null
                                      ? 'Foto profil terpasang'
                                      : 'Tambahkan foto dari galeri HP',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: isSaving
                                ? null
                                : () async {
                              final picked =
                              await _pickImageFromGallery();
                              if (picked != null &&
                                  modalContext.mounted) {
                                setModalState(() => tempImage = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.photo_library_rounded,
                              size: 18,
                              color: Color(0xFF0284C7),
                            ),
                            label: Text(
                              previewImage != null ? 'Ganti' : 'Galeri',
                              style: const TextStyle(
                                fontSize: 12,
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Nama Lengkap',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: npmCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'NPM',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: majorCtrl,
                      decoration: InputDecoration(
                        labelText: 'Program Studi / Jurusan',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                          setModalState(() => isSaving = true);
                          try {
                            await _auth.updateProfile(
                              name: nameCtrl.text.trim(),
                              npm: npmCtrl.text.trim(),
                              major: majorCtrl.text.trim(),
                              photoPath: tempImage?.path,
                            );
                            if (modalContext.mounted) {
                              Navigator.pop(modalContext);
                            }
                            if (mounted) {
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Profil mahasiswa tersimpan permanen.',
                                  ),
                                  backgroundColor: Color(0xFF10B981),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } catch (e) {
                            if (modalContext.mounted) {
                              setModalState(() => isSaving = false);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal menyimpan: $e'),
                                  backgroundColor:
                                  const Color(0xFFEF4444),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isSaving
                            ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                            : const Text('Simpan Perubahan'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      nameCtrl.dispose();
      npmCtrl.dispose();
      majorCtrl.dispose();
    });
  }

  void _handleLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Konfirmasi Keluar'),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun PoliRide?',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              _auth.logout();
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                    (route) => false,
              );
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    final photoBytes = _auth.photoBytes;
    final unreadCount = _notifService.unreadCount;
    final displayName = (user?.name ?? '').trim();
    final displayNpm = (user?.npm ?? '').trim();
    final displayMajor = (user?.major ?? '').trim();
    final hasSos = _sosPhone.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const PolirideBrand(fontSize: 20),
        actions: [
          IconButton(
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              backgroundColor: const Color(0xFFEF4444),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: Color(0xFF0F172A),
              ),
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const NotifikasiScreen(),
                ),
              );
            },
          ),
          _buildTopProfileAvatar(displayName),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _showEditProfileDialog,
                        child: CircleAvatar(
                          radius: 30,
                          backgroundColor: const Color(0xFFE0F2FE),
                          backgroundImage: photoBytes != null
                              ? MemoryImage(photoBytes)
                              : null,
                          child: photoBytes == null
                              ? (displayName.isNotEmpty
                              ? Text(
                            displayName[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0284C7),
                            ),
                          )
                              : const Icon(
                            Icons.person_rounded,
                            size: 30,
                            color: Color(0xFF0284C7),
                          ))
                              : null,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName.isNotEmpty ? displayName : '-',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'NPM: ${displayNpm.isNotEmpty ? displayNpm : '-'}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            if (displayMajor.isNotEmpty)
                              Text(
                                displayMajor,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF0284C7),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _showEditProfileDialog,
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          const Text(
                            'Total Perjalanan',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          StreamBuilder(
                            stream: _rideService.watchMyOrders(),
                            builder: (context, snapshot) {
                              final rawSnapshot = snapshot.data;
                              final docs = rawSnapshot is QuerySnapshot
                                  ? rawSnapshot.docs
                                  : <QueryDocumentSnapshot>[];

                              final completedCount = docs.where((doc) {
                                final rawData = doc.data();
                                if (rawData is Map<String, dynamic>) {
                                  return (rawData['status'] ?? '')
                                      .toString() ==
                                      'selesai';
                                }
                                return false;
                              }).length;

                              return Text(
                                '$completedCount Trip',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      Container(
                        height: 24,
                        width: 1,
                        color: const Color(0xFFE2E8F0),
                      ),
                      Column(
                        children: [
                          const Text(
                            'Poin Loyalitas',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${user?.points ?? 0} Poin',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        height: 24,
                        width: 1,
                        color: const Color(0xFFE2E8F0),
                      ),
                      const Column(
                        children: [
                          Text(
                            'Status Akun',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Mahasiswa',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.sos_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Darurat SOS (Orang Terdekat)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasSos
                              ? '$_sosName • $_sosPhone'
                              : 'Belum diatur. Ketuk Atur untuk menambahkan nomor darurat',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB91C1C),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed:
                    hasSos ? _showSosActionSheet : _showEditSosDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      hasSos ? 'SOS' : 'Atur',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildMenuItem(
                    icon: Icons.contact_phone_outlined,
                    color: const Color(0xFFDC2626),
                    title: 'Kontak Darurat SOS',
                    subtitle: hasSos
                        ? 'Terhubung ke $_sosName ($_sosPhone)'
                        : 'Simpan nomor orang terdekat untuk keadaan bahaya',
                    onTap: _showEditSosDialog,
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildMenuItem(
                    icon: Icons.shield_outlined,
                    color: const Color(0xFF10B981),
                    title: 'Keamanan & Tata Tertib Kampus',
                    subtitle:
                    'Pedoman berkendara aman dan helm wajib mahasiswa',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const _KeamananKampusScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildMenuItem(
                    icon: Icons.help_outline_rounded,
                    color: const Color(0xFF64748B),
                    title: 'Pusat Bantuan & Layanan BAAK',
                    subtitle: 'Hubungi admin jika ada kendala pemesanan',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const _PusatBantuanScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildMenuItem(
                    icon: Icons.info_outline_rounded,
                    color: const Color(0xFF64748B),
                    title: 'Tentang PoliRide Kampus',
                    subtitle: 'Versi 1.0.0 • Didukung OpenStreetMap',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const _TentangPolirideScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _handleLogout,
                icon: const Icon(
                  Icons.logout_rounded,
                  color: Color(0xFFEF4444),
                ),
                label: const Text(
                  'Keluar dari Akun',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFEF4444),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Color(0xFF0F172A),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: Color(0xFFCBD5E1),
        size: 22,
      ),
    );
  }
}

class _KeamananKampusScreen extends StatelessWidget {
  const _KeamananKampusScreen();

  @override
  Widget build(BuildContext context) {
    final rules = [
      (
      icon: Icons.sports_motorsports_rounded,
      title: 'Wajib Menggunakan Helm SNI',
      desc:
      'Penumpang dan driver wajib mengenakan helm berstandar SNI selama perjalanan di area Politeknik Negeri Lampung.',
      ),
      (
      icon: Icons.speed_rounded,
      title: 'Batas Kecepatan Lingkungan Kampus',
      desc:
      'Kecepatan kendaraan dibatasi maksimal 25 km/jam di seluruh jalur antar gedung perkuliahan dan area parkir.',
      ),
      (
      icon: Icons.verified_user_rounded,
      title: 'Verifikasi Identitas Mahasiswa',
      desc:
      'Pastikan nama driver dan pelat nomor kendaraan sesuai dengan rincian pesanan pada aplikasi sebelum berangkat.',
      ),
      (
      icon: Icons.pin_drop_rounded,
      title: 'Titik Jemput & Turun Resmi',
      desc:
      'Gunakan titik jemput resmi di depan gedung kuliah agar tidak menghambat arus lalu lintas kampus.',
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Keamanan & Tata Tertib',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: rules.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = rules[index];
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    item.icon,
                    color: const Color(0xFF10B981),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.desc,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PusatBantuanScreen extends StatelessWidget {
  const _PusatBantuanScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Pusat Bantuan & BAAK',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.support_agent_rounded,
                      color: Color(0xFF0284C7),
                      size: 28,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Helpdesk PoliRide & Layanan BAAK',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Text(
                  'Jika mengalami kendala pemesanan, ketidaksesuaian driver, atau masalah akun mahasiswa, hubungi layanan bantuan resmi:',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    height: 1.4,
                  ),
                ),
                SizedBox(height: 14),
                Divider(height: 1),
                SizedBox(height: 14),
                Text(
                  '• Hotline Helpdesk: 0812-3456-7890',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  '• Lokasi Pos Layanan: Gedung BAAK Politeknik Negeri Lampung',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  '• Jam Operasional: Senin – Jumat (07.00 – 17.00 WIB)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TentangPolirideScreen extends StatelessWidget {
  const _TentangPolirideScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Tentang PoliRide Kampus',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: Color(0xFFE0F2FE),
                child: Icon(
                  Icons.two_wheeler_rounded,
                  color: Color(0xFF0284C7),
                  size: 34,
                ),
              ),
              SizedBox(height: 14),
              Text(
                'PoliRide Penumpang',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Versi 1.0.0',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0284C7),
                ),
              ),
              SizedBox(height: 14),
              Text(
                'Aplikasi layanan transportasi internal mahasiswa dan civitas akademika Politeknik Negeri Lampung untuk memudahkan mobilitas antar gedung perkuliahan.\n\nPeta kampus didukung oleh OpenStreetMap (OSM).',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}