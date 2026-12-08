import 'package:intl/intl.dart';

class TarifService {
  // Tarif Rp 250 per kelipatan 100 meter
  static const int tarifPer100Meter = 250;
  static const double satuanJarakMeter = 100.0;

  /// Menghitung estimasi biaya (dalam Rupiah) berdasarkan jarak dalam meter.
  /// Jika [minimumTarif] diaktifkan (default true), jarak > 0 atau tidak valid
  /// minimal bernilai [tarifPer100Meter] (Rp 250).
  static int hitungEstimasiBiaya(
      double? distanceMeters, {
        bool minimumTarif = true,
      }) {
    if (distanceMeters == null || distanceMeters <= 0) {
      return minimumTarif ? tarifPer100Meter : 0;
    }
    final int kelipatan = (distanceMeters / satuanJarakMeter).ceil();
    final int total = kelipatan * tarifPer100Meter;
    return minimumTarif && total < tarifPer100Meter ? tarifPer100Meter : total;
  }

  /// Versi double untuk kebutuhan field/model yang memakai tipe double.
  static double hitungEstimasiBiayaDouble(
      double? distanceMeters, {
        bool minimumTarif = true,
      }) {
    return hitungEstimasiBiaya(distanceMeters, minimumTarif: minimumTarif)
        .toDouble();
  }

  /// Format angka menjadi format Rupiah Indonesia (contoh: Rp 4.000 atau Rp4.000).
  static String formatRupiah(num amount, {bool withSpace = true}) {
    final formatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: withSpace ? 'Rp ' : 'Rp',
      decimalDigits: 0,
    );
    return formatter.format(amount.round());
  }

  /// Menampilkan rincian kelipatan tarif, contoh: "16 × Rp 250 (Rp 250 / 100 m)".
  static String getContohPerhitungan(double? distanceMeters) {
    final String labelTarif = formatRupiah(tarifPer100Meter);
    if (distanceMeters == null || distanceMeters <= 0) {
      return '1 × $labelTarif ($labelTarif / 100 m)';
    }
    final int kelipatan = (distanceMeters / satuanJarakMeter).ceil();
    return '$kelipatan × $labelTarif ($labelTarif / 100 m)';
  }
}