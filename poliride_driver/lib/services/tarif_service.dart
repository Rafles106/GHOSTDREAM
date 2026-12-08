class TarifService {
  // Tarif Rp1.000 per 500 meter (2,5 km = 2.500 m -> Rp5.000)
  static int hitungEstimasiBiaya(double distanceMeters) {
    if (distanceMeters <= 0) return 0;
    final int kelipatan = (distanceMeters / 500).ceil();
    return kelipatan * 1000;
  }

  static String getContohPerhitungan(double distanceMeters) {
    if (distanceMeters <= 0) return '0 × Rp1.000 (Rp1.000 per 500 m)';
    final int kelipatan = (distanceMeters / 500).ceil();
    return '$kelipatan × Rp1.000 (Rp1.000 per 500 m)';
  }
}