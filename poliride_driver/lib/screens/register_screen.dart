import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import '../services/email_otp_service.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/otp_verification_sheet.dart';
import '../widgets/poliride_brand.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _npmController = TextEditingController();
  final _majorController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _plateController = TextEditingController();
  final _motorTypeController = TextEditingController();
  final _motorColorController = TextEditingController();
  final _taxExpiryController = TextEditingController();

  final _authService = AuthService();
  final _otpService = EmailOtpService();
  final _picker = ImagePicker();

  File? _ktmImage;
  File? _stnkImage;

  bool _isLoading = false;
  bool _isPasswordObscured = true;
  bool _isConfirmPasswordObscured = true;
  String _selectedGender = 'Laki-laki';
  DateTime? _selectedTaxExpiryDate;
  bool _agreeTerms = true;

  @override
  void dispose() {
    _nameController.dispose();
    _npmController.dispose();
    _majorController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _plateController.dispose();
    _motorTypeController.dispose();
    _motorColorController.dispose();
    _taxExpiryController.dispose();
    super.dispose();
  }

  Future<void> _pickTaxExpiryDate() async {
    final now = DateTime.now();
    final initialDate = _selectedTaxExpiryDate ??
        DateTime(now.year + 1, now.month, now.day);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
      helpText: 'Pilih Masa Berlaku / Pajak STNK',
    );

    if (picked != null && mounted) {
      final dd = picked.day.toString().padLeft(2, '0');
      final mm = picked.month.toString().padLeft(2, '0');
      final yyyy = picked.year.toString();
      setState(() {
        _selectedTaxExpiryDate = picked;
        _taxExpiryController.text = '$dd-$mm-$yyyy';
      });
    }
  }

  Future<void> _pickDocumentImage({
    required ImageSource source,
    required String label,
    required ValueChanged<File> onPicked,
  }) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 45,
        maxWidth: 640,
        maxHeight: 480,
      );
      if (picked != null && mounted) {
        setState(() {
          onPicked(File(picked.path));
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengambil foto $label: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleRegister() async {
    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anda harus menyetujui Syarat & Ketentuan'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (_ktmImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Silakan ambil atau pilih foto kartu identitas terlebih dahulu',
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_stnkImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan ambil atau pilih foto STNK terlebih dahulu'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final email = _emailController.text.trim().toLowerCase();
    setState(() => _isLoading = true);

    try {
      await _otpService.sendOtpToEmail(
        email: email,
        purpose: 'register',
      );
      if (!mounted) return;
      setState(() => _isLoading = false);

      final bool? isOtpVerified = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => OtpVerificationSheet(
          title: 'Verifikasi OTP Pendaftaran',
          subtitle: 'Masukkan 6 digit kode OTP yang dikirim ke email:',
          targetLabel: email,
          onVerify: (code) => _otpService.verifyOtp(
            email: email,
            purpose: 'register',
            inputOtp: code,
          ),
          onResend: () => _otpService.sendOtpToEmail(
            email: email,
            purpose: 'register',
          ),
        ),
      );

      if (isOtpVerified != true || !mounted) return;

      setState(() => _isLoading = true);
      final ktmBase64 = base64Encode(await _ktmImage!.readAsBytes());
      final stnkBase64 = base64Encode(await _stnkImage!.readAsBytes());

      final majorText = _majorController.text.trim();
      final motorTypeText = _motorTypeController.text.trim();
      final motorColorText = _motorColorController.text.trim();
      final taxExpiryText = _taxExpiryController.text.trim();
      final plateText = _plateController.text.trim().toUpperCase();

      // MEMPERBAIKI PEMANGGILAN DENGAN MENGIRIM DATA KENDARAAN
      final user = await _authService.register(
        name: _nameController.text,
        npm: _npmController.text,
        email: email,
        phone: _phoneController.text,
        gender: _selectedGender,
        major: majorText,
        password: _passwordController.text,
        plateNumber: plateText,
        vehicleType: motorTypeText,     // <-- TERKIRIM KE AUTH SERVICE
        vehicleColor: motorColorText,   // <-- TERKIRIM KE AUTH SERVICE
        taxExpiryDate: taxExpiryText,   // <-- TERKIRIM KE AUTH SERVICE
        ktmPicture: ktmBase64,
        stnkPicture: stnkBase64,
        isEmailVerified: true,
      );

      await _otpService.clearOtp(email: email, purpose: 'register');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Email terverifikasi & pendaftaran berhasil! Tunggu verifikasi Admin.',
          ),
          backgroundColor: Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, user.npm);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          tooltip: 'Kembali',
        ),
        centerTitle: true,
        title: const PolirideBrand(fontSize: 18),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Pendaftaran Akun Baru',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Daftar Akun Pengemudi',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Bergabung menjadi mitra pengemudi di lingkungan Politeknik Negeri Lampung',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildField(
                        controller: _nameController,
                        label: 'Nama Lengkap*',
                        hint: 'cth: Budi Santoso',
                        icon: Icons.person_outline_rounded,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Nama lengkap wajib diisi'
                            : null,
                        capitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _npmController,
                        label: 'NPM / ID Civitas*',
                        hint: 'cth: 22753012 atau ID pegawai',
                        icon: Icons.badge_outlined,
                        keyboardType: TextInputType.text,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'NPM / ID wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _majorController,
                        label: 'Jurusan*',
                        hint: 'cth: Teknologi Informasi / Budidaya Tanaman Pangan',
                        icon: Icons.school_outlined,
                        capitalization: TextCapitalization.words,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Jurusan wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Jenis Kelamin*',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildGenderChoice(
                              title: 'Laki-laki',
                              icon: Icons.male_rounded,
                              isSelected: _selectedGender == 'Laki-laki',
                              onTap: () =>
                                  setState(() => _selectedGender = 'Laki-laki'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildGenderChoice(
                              title: 'Perempuan',
                              icon: Icons.female_rounded,
                              isSelected: _selectedGender == 'Perempuan',
                              onTap: () =>
                                  setState(() => _selectedGender = 'Perempuan'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _emailController,
                        label: 'Email*',
                        hint: 'cth: nama@gmail.com',
                        icon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        validator: (val) => val == null || !val.contains('@')
                            ? 'Masukkan alamat email yang valid'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _phoneController,
                        label: 'No. WhatsApp / HP Aktif*',
                        hint: 'cth: 081234567890',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Nomor WhatsApp wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _passwordController,
                        label: 'Kata Sandi*',
                        hint: 'Minimal 6 karakter',
                        icon: Icons.lock_outline_rounded,
                        obscureText: _isPasswordObscured,
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                                () => _isPasswordObscured = !_isPasswordObscured,
                          ),
                          icon: Icon(
                            _isPasswordObscured
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        validator: (val) => val == null || val.length < 6
                            ? 'Kata sandi minimal 6 karakter'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _confirmPasswordController,
                        label: 'Ulangi Kata Sandi*',
                        hint: 'Ketik ulang kata sandi',
                        icon: Icons.lock_outline_rounded,
                        obscureText: _isConfirmPasswordObscured,
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                                () => _isConfirmPasswordObscured =
                            !_isConfirmPasswordObscured,
                          ),
                          icon: Icon(
                            _isConfirmPasswordObscured
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        validator: (val) => val != _passwordController.text
                            ? 'Konfirmasi kata sandi belum sama'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _plateController,
                        label: 'Plat Kendaraan*',
                        hint: 'cth: BE 1234 AA',
                        icon: Icons.directions_car_outlined,
                        capitalization: TextCapitalization.characters,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Plat kendaraan wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _motorTypeController,
                        label: 'Tipe Motor*',
                        hint: 'cth: Honda Beat / Yamaha NMAX',
                        icon: Icons.two_wheeler_rounded,
                        capitalization: TextCapitalization.words,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Tipe motor wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _motorColorController,
                        label: 'Warna Motor*',
                        hint: 'cth: Hitam / Merah / Putih',
                        icon: Icons.palette_outlined,
                        capitalization: TextCapitalization.words,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Warna motor wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        controller: _taxExpiryController,
                        label: 'Masa Berlaku / Pajak*',
                        hint: 'Pilih tanggal (cth: 15-08-2027)',
                        icon: Icons.event_available_rounded,
                        keyboardType: TextInputType.datetime,
                        suffixIcon: IconButton(
                          onPressed: _pickTaxExpiryDate,
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 19,
                            color: Color(0xFF0284C7),
                          ),
                          tooltip: 'Pilih Tanggal',
                        ),
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Masa berlaku / pajak wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _buildPhotoPickerBox(
                        title: 'Foto Kartu Identitas / KTM*',
                        docName: 'kartu identitas',
                        imageFile: _ktmImage,
                        emptyHint:
                        'Ambil foto kartu identitas dari kamera atau pilih dari galeri',
                        emptyIcon: Icons.credit_card_rounded,
                        onPicked: (file) => _ktmImage = file,
                        onClear: () => setState(() => _ktmImage = null),
                      ),
                      const SizedBox(height: 14),
                      _buildPhotoPickerBox(
                        title: 'Foto STNK*',
                        docName: 'STNK',
                        imageFile: _stnkImage,
                        emptyHint:
                        'Ambil foto STNK dari kamera atau pilih dari galeri',
                        emptyIcon: Icons.description_outlined,
                        onPicked: (file) => _stnkImage = file,
                        onClear: () => setState(() => _stnkImage = null),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: _agreeTerms,
                              activeColor: const Color(0xFF0284C7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              onChanged: (val) =>
                                  setState(() => _agreeTerms = val ?? true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: 'Saya menyetujui ',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                                children: const [
                                  TextSpan(
                                    text: 'Syarat & Ketentuan',
                                    style: TextStyle(
                                      color: Color(0xFF0284C7),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(text: ' serta '),
                                  TextSpan(
                                    text: 'Kebijakan Privasi',
                                    style: TextStyle(
                                      color: Color(0xFF0284C7),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(text: ' PoliRIDE'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      CustomButton(
                        text: 'Daftar',
                        isLoading: _isLoading,
                        backgroundColor: const Color(0xFF0284C7),
                        onPressed: _handleRegister,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Sudah punya akun?',
                      style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'Masuk',
                        style: TextStyle(
                          color: Color(0xFF0284C7),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Center(
                  child: Text(
                    'Hak Cipta Layanan Ojek Kampus PoliRIDE 2026',
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPickerBox({
    required String title,
    required String docName,
    required File? imageFile,
    required String emptyHint,
    required IconData emptyIcon,
    required ValueChanged<File> onPicked,
    required VoidCallback onClear,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: imageFile != null
                  ? const Color(0xFF10B981)
                  : const Color(0xFFCBD5E1),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (imageFile != null) ...[
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        imageFile,
                        width: double.infinity,
                        height: 150,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: InkWell(
                        onTap: onClear,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFFEF4444),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ] else ...[
                Row(
                  children: [
                    Icon(emptyIcon, color: const Color(0xFF0284C7), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        emptyHint,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => _pickDocumentImage(
                        source: ImageSource.camera,
                        label: docName,
                        onPicked: onPicked,
                      ),
                      icon: const Icon(
                        Icons.camera_alt_rounded,
                        size: 17,
                        color: Color(0xFF0284C7),
                      ),
                      label: const Text(
                        'Kamera',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        side: const BorderSide(color: Color(0xFF0284C7)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => _pickDocumentImage(
                        source: ImageSource.gallery,
                        label: docName,
                        onPicked: onPicked,
                      ),
                      icon: const Icon(
                        Icons.photo_library_rounded,
                        size: 17,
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
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        side: const BorderSide(color: Color(0xFF0284C7)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGenderChoice({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
            isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? const Color(0xFF0284C7)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization capitalization = TextCapitalization.none,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return CustomTextField(
      controller: controller,
      label: label,
      hintText: hint,
      prefixIcon: icon,
      suffixIcon: suffixIcon,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      validator: validator,
    );
  }
}