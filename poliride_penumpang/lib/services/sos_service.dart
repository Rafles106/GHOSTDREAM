import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

class SosService {
  /// Nomor WhatsApp tujuan darurat (format internasional tanpa '+' atau spasi, misal: '6281234567890')
  static const String defaultEmergencyWhatsApp = '6281234567890';

  /// Mengambil koordinat GPS terkini pengguna dengan fallback ke posisi terakhir jika perlu.
  Future<Position?> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Layanan lokasi (GPS) pada perangkat belum aktif.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Izin akses lokasi ditolak.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Izin akses lokasi ditolak permanen. Aktifkan lewat Pengaturan aplikasi.',
      );
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      return await Geolocator.getLastKnownPosition();
    }
  }

  /// Menyusun format pesan darurat SOS lengkap dengan data driver, rute, dan GPS.
  String buildEmergencyMessage({
    required String orderId,
    required String tripStatus,
    required String pickupPoint,
    required String destinationPoint,
    required String driverName,
    required String driverPlate,
    String? vehicleType,
    String? vehicleColor,
    String? driverPhone,
    String? driverRatingText,
    String? passengerName,
    String? passengerPhone,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
  }) {
    final now = DateTime.now().toIso8601String();
    final hasCoords = latitude != null && longitude != null;
    final coordsText = hasCoords
        ? '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}'
        : 'Tidak tersedia';
    final mapsLink = hasCoords
        ? 'https://www.google.com/maps?q=$latitude,$longitude'
        : 'Tidak tersedia';
    final accuracyText = accuracyMeters != null
        ? '±${accuracyMeters.toStringAsFixed(0)} m'
        : '-';

    final cleanVehicleType = (vehicleType ?? '').trim();
    final cleanVehicleColor = (vehicleColor ?? '').trim();
    final motorTypeDisplay = cleanVehicleType.isNotEmpty
        ? (cleanVehicleColor.isNotEmpty
        ? '$cleanVehicleType ($cleanVehicleColor)'
        : cleanVehicleType)
        : (cleanVehicleColor.isNotEmpty ? cleanVehicleColor : '-');

    final buffer = StringBuffer()
      ..writeln('🚨 *SOS DARURAT POLIRIDE* 🚨')
      ..writeln('ID Pesanan: $orderId')
      ..writeln('Status Perjalanan: $tripStatus')
      ..writeln('Waktu: $now')
      ..writeln('')
      ..writeln('📍 *Lokasi Terkini:*')
      ..writeln(coordsText)
      ..writeln(mapsLink)
      ..writeln('Jemput: $pickupPoint')
      ..writeln('Tujuan: $destinationPoint')
      ..writeln('Akurasi GPS: $accuracyText')
      ..writeln('')
      ..writeln('🛵 *Data Driver:*')
      ..writeln('Nama: $driverName');

    if (driverPhone != null && driverPhone.trim().isNotEmpty) {
      buffer.writeln('No. HP: ${driverPhone.trim()}');
    }

    buffer
      ..writeln('Tipe Motor: $motorTypeDisplay')
      ..writeln('Plat Nomor: $driverPlate');

    if (driverRatingText != null && driverRatingText.trim().isNotEmpty) {
      buffer.writeln('Rating/Trip: $driverRatingText');
    }

    if ((passengerName != null && passengerName.trim().isNotEmpty) ||
        (passengerPhone != null && passengerPhone.trim().isNotEmpty)) {
      buffer
        ..writeln('')
        ..writeln('👤 *Data Penumpang:*');
      if (passengerName != null && passengerName.trim().isNotEmpty) {
        buffer.writeln('Nama: $passengerName');
      }
      if (passengerPhone != null && passengerPhone.trim().isNotEmpty) {
        buffer.writeln('No. HP: $passengerPhone');
      }
    }

    return buffer.toString().trim();
  }

  /// Mengambil lokasi GPS terbaru lalu membuka WhatsApp dengan pesan darurat terisi.
  Future<void>  triggerSosWhatsApp({
    String emergencyPhone = defaultEmergencyWhatsApp,
    required String orderId,
    required String tripStatus,
    required String pickupPoint,
    required String destinationPoint,
    required String driverName,
    required String driverPlate,
    String? vehicleType,
    String? vehicleColor,
    String? driverPhone,
    String? driverRatingText,
    String? passengerName,
    String? passengerPhone,
  }) async {
    final cleanPhone = emergencyPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.isEmpty) {
      throw Exception('Nomor WhatsApp darurat belum dikonfigurasi.');
    }

    Position? position;
    try {
      position = await getCurrentLocation();
    } catch (_) {
      // Tetap lanjutkan menyusun pesan darurat walau koordinat GPS gagal diambil
      position = null;
    }

    final message = buildEmergencyMessage(
      orderId: orderId,
      tripStatus: tripStatus,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
      driverName: driverName,
      driverPlate: driverPlate,
      vehicleType: vehicleType,
      vehicleColor: vehicleColor,
      driverPhone: driverPhone,
      driverRatingText: driverRatingText,
      passengerName: passengerName,
      passengerPhone: passengerPhone,
      latitude: position?.latitude,
      longitude: position?.longitude,
      accuracyMeters: position?.accuracy,
    );

    final encodedText = Uri.encodeComponent(message);
    final whatsappUri = Uri.parse('https://wa.me/$cleanPhone?text=$encodedText');

    final launched = await launchUrl(
      whatsappUri,
      mode: LaunchMode.externalApplication,
    );

    if (!launched) {
      throw Exception('Tidak dapat membuka aplikasi WhatsApp di perangkat ini.');
    }
  }
}