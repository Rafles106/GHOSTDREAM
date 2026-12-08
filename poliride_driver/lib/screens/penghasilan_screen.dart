import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/driver_model.dart';
import '../models/ride_model.dart';

class PenghasilanScreen extends StatefulWidget {
  final DriverModel driver;

  const PenghasilanScreen({super.key, required this.driver});

  @override
  State<PenghasilanScreen> createState() => _PenghasilanScreenState();
}

class _PenghasilanScreenState extends State<PenghasilanScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  int _selectedPeriod = 0; // 0: Hari Ini, 1: Mingguan, 2: Bulanan

  String get _effectiveDriverId {
    final authUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (authUid.isNotEmpty) return authUid;
    return widget.driver.id;
  }

  String _formatRupiah(num amount) {
    final intVal = amount.round();
    final str = intVal.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = str.length - 1; i >= 0; i--) {
      buffer.write(str[i]);
      count++;
      if (count % 3 == 0 && i != 0) {
        buffer.write('.');
      }
    }
    return 'Rp ${buffer.toString().split('').reversed.join()}';
  }

  bool _isWithinPeriod(dynamic ts) {
    if (ts is! Timestamp) return _selectedPeriod == 0;
    final date = ts.toDate().toLocal();
    final now = DateTime.now();

    if (_selectedPeriod == 0) {
      return date.year == now.year &&
          date.month == now.month &&
          date.day == now.day;
    } else if (_selectedPeriod == 1) {
      final weekAgo = now.subtract(const Duration(days: 7));
      return date.isAfter(weekAgo);
    } else {
      return date.year == now.year && date.month == now.month;
    }
  }

  Widget _buildPeriodTab(int index, String label) {
    final isSelected = _selectedPeriod == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedPeriod = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
            ),
          ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected
                ? const Color(0xFF0284C7)
                : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driverId = _effectiveDriverId;

    return StreamBuilder<QuerySnapshot>(
      // Mengambil dari koleksi 'orders' agar data rating dan review (ulasan) ikut terbaca
      stream: _firestore
          .collection('orders')
          .where('driverId', isEqualTo: driverId)
          .where('status', isEqualTo: 'selesai')
          .snapshots(),
      builder: (context, snapshot) {
        final allDocs = snapshot.data?.docs ?? [];
        final filteredOrders = [];
        double totalFare = 0;

        for (final doc in allDocs) {
        final data = doc.data() as Map<String, dynamic>? ?? {};
        // Menggunakan 'updatedAt' atau 'createdAt' sebagai patokan tanggal selesai
        final timestamp = data['updatedAt'] ?? data['createdAt'];

        if (_isWithinPeriod(timestamp)) {
        filteredOrders.add(data);
        final fareNum = (data['fare'] as num?) ?? 0;
        totalFare += fareNum.toDouble();
        }
        }

        final pendapatanText = _formatRupiah(totalFare);
        final totalTripText = '${filteredOrders.length} Trip';

        return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
        const Text(
        'Ringkasan',
        style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Color(0xFF0F172A),
        ),
        ),
        Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
        children: [
        _buildPeriodTab(0, 'Hari Ini'),
        _buildPeriodTab(1, 'Mingguan'),
        _buildPeriodTab(2, 'Bulanan'),
        ],
        ),
        ),
        ],
        ),
        const SizedBox(height: 14),
        Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        const Text(
        'Pendapatan',
        style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 6),
        Text(
        pendapatanText,
        style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w900,
        color: Color(0xFF15803D),
        ),
        ),
        const SizedBox(height: 6),
        Text(
        'Total Antaran: $totalTripText',
        style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Color(0xFF0284C7),
        ),
        ),
        ],
        ),
        ),
        const SizedBox(height: 16),
        const Text(
        'Antaran Tercatat',
        style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: Color(0xFF0F172A),
        ),
        ),
        const SizedBox(height: 10),
        if (filteredOrders.isEmpty)
        Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Text(
        'Belum ada antaran selesai pada periode ini.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        )
        else
        ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: filteredOrders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
        final data = filteredOrders[index];
        final title = (data['title'] ?? 'PoliRide Motor').toString();
        final passengerName = (data['passengerName'] ?? 'Penumpang').toString();
        final pickup = (data['pickup'] ?? '').toString();
        final destination = (data['destination'] ?? '').toString();
        final fare = (data['fare'] as num?) ?? 0;

        // Mengambil data rating dan ulasan dari Firestore
        final double rating = (data['ratingGiven'] as num?)?.toDouble() ?? 0.0;
        final String reviewText = (data['review'] ?? '').toString().trim();

        return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
        Expanded(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Text(
        '$title • $passengerName',
        style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14,
        color: Color(0xFF0F172A),
        ),
        ),
        const SizedBox(height: 2),
        Text(
        '$pickup ➔ $destination',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
        fontSize: 12,
        color: Color(0xFF64748B),
        ),
        ),
        ],
        ),
        ),
        const SizedBox(width: 12),
        Text(
        _formatRupiah(fare),
        style: const TextStyle(
        fontWeight: FontWeight.bold,
        color: Color(0xFF15803D),
        ),
        ),
        ],
        ),

        // Kotak Rating & Ulasan dari Penumpang (Hanya muncul jika rating > 0)
        if (rating > 0) ...[
        const SizedBox(height: 10),
        const Divider(height: 1, color: Color(0xFFF1F5F9)),
        const SizedBox(height: 8),
        Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
        children: [
        const Icon(
        Icons.star_rounded,
        color: Color(0xFFF59E0B),
        size: 16,
        ),
        const SizedBox(width: 4),
        Text(
        rating.toStringAsFixed(1),
        style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 12,
        color: Color(0xFF0F172A),
        ),
        ),
        const SizedBox(width: 6),
        const Text(
        '• Ulasan Penumpang',
        style: TextStyle(
        fontSize: 11,
        color: Color(0xFF64748B),
        ),
        ),
        ],
        ),
        if (reviewText.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
        '"$reviewText"',
        style: const TextStyle(
        fontSize: 12,
        fontStyle: FontStyle.italic,
        color: Color(0xFF334155),
        ),
        ),
        ],
        ],
        ),
        ),
        ],
        ],
        ),
        );
        },
        ),
        ],
        ),
        );
        },
    );
  }
}