import 'package:cloud_firestore/cloud_firestore.dart';

enum RideType { poliRide }

enum RideStatus {
  menunggu,
  menujuJemput,
  dalamPerjalanan,
  dalamProses,
  selesai,
  dibatalkan,
}

class RideOrder {
  final String id;
  final RideType type;
  final String title;
  final String pickup;
  final String destination;
  final String dateTime;
  final double fare;
  final String driverName;
  final String vehicleInfo;
  final double driverRating;
  final RideStatus status;
  final String? review;
  final String paymentMethod;
  final String? foodItems;
  final String? pickupNote;
  final String? destinationNote;
  final String? plateNumber;
  final int? driverTrips;
  final String? cancellationReason;
  final String? cancellationType;
  final String? driverNote;

  const RideOrder({
    required this.id,
    required this.type,
    required this.title,
    required this.pickup,
    required this.destination,
    required this.dateTime,
    required this.fare,
    required this.driverName,
    required this.vehicleInfo,
    this.driverRating = 4.9,
    required this.status,
    this.review,
    this.paymentMethod = 'Tunai (Bayar Langsung ke Driver)',
    this.foodItems,
    this.pickupNote,
    this.destinationNote,
    this.plateNumber,
    this.driverTrips,
    this.cancellationReason,
    this.cancellationType,
    this.driverNote,
  });

  static RideStatus parseStatus(String? rawStatus) {
    switch (rawStatus) {
      case 'menunggu':
        return RideStatus.menunggu;
      case 'menuju_jemput':
      case 'menujuJemput':
      case 'diterima':
        return RideStatus.menujuJemput;
      case 'dalam_perjalanan':
      case 'dalamPerjalanan':
        return RideStatus.dalamPerjalanan;
      case 'dalam_proses':
      case 'dalamProses':
        return RideStatus.dalamProses;
      case 'selesai':
        return RideStatus.selesai;
      case 'dibatalkan':
        return RideStatus.dibatalkan;
      default:
        return RideStatus.selesai;
    }
  }

  static String _formatDateTime(dynamic raw) {
    if (raw is Timestamp) {
      final dt = raw.toDate().toLocal();
      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$day/$month/${dt.year} • $hour:$minute';
    }
    if (raw is DateTime) {
      final dt = raw.toLocal();
      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$day/$month/${dt.year} • $hour:$minute';
    }
    if (raw != null && raw.toString().trim().isNotEmpty) {
      return raw.toString();
    }
    return 'Baru saja';
  }

  factory RideOrder.fromMap(Map<String, dynamic> map, {String docId = ''}) {
    final passengerName = (map['passengerName'] ?? 'Mahasiswa').toString();
    final pickup = (map['pickup'] ?? '-').toString();
    final destination = (map['destination'] ?? '-').toString();
    final resolvedId = (map['orderId'] ?? docId).toString();
    final ts = map['completedAt'] ?? map['updatedAt'] ?? map['createdAt'];

    return RideOrder(
      id: resolvedId,
      type: RideType.poliRide,
      title: (map['title'] ?? 'Antar $passengerName').toString(),
      pickup: pickup,
      destination: destination,
      dateTime: _formatDateTime(ts),
      fare: ((map['fare'] ?? map['summaryFare'] ?? 5000) as num).toDouble(),
      driverName: (map['driverName'] ?? '').toString(),
      vehicleInfo: (map['vehicleInfo'] ?? '').toString(),
      driverRating: (map['driverRating'] as num?)?.toDouble() ?? 4.9,
      status: parseStatus(map['status']?.toString()),
      review: map['review']?.toString(),
      paymentMethod:
      (map['paymentMethod'] ?? 'Tunai (Bayar Langsung ke Driver)').toString(),
      foodItems: map['foodItems']?.toString(),
      pickupNote: map['pickupNote']?.toString(),
      destinationNote: map['destinationNote']?.toString(),
      plateNumber: map['plateNumber']?.toString(),
      driverTrips: (map['driverTrips'] as num?)?.toInt(),
      cancellationReason: map['cancellationReason']?.toString(),
      cancellationType: map['cancellationType']?.toString(),
      driverNote: map['driverNote']?.toString(),
    );
  }
}