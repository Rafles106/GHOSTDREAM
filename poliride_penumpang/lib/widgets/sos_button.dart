import 'package:flutter/material.dart';
import '../services/sos_service.dart';

class SosButton extends StatefulWidget {
  final String emergencyPhone;
  final String orderId;
  final String tripStatus;
  final String pickupPoint;
  final String destinationPoint;
  final String driverName;
  final String driverPlate;
  final String? driverRatingText;
  final String? passengerName;
  final String? passengerPhone;
  final SosService? sosService;

  const SosButton({
    super.key,
    this.emergencyPhone = SosService.defaultEmergencyWhatsApp,
    required this.orderId,
    required this.tripStatus,
    required this.pickupPoint,
    required this.destinationPoint,
    required this.driverName,
    required this.driverPlate,
    this.driverRatingText,
    this.passengerName,
    this.passengerPhone,
    this.sosService,
  });

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton> {
  bool _isSending = false;

  Future<void> _confirmAndSendSos() async {
    if (_isSending) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: const Row(
            children: [
              Icon(Icons.sos_rounded, color: Colors.redAccent, size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kirim Sinyal Darurat SOS?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: Text(
            'Aplikasi akan mengambil koordinat GPS terkini beserta data driver (${widget.driverName} • ${widget.driverPlate}) dan detail perjalanan (${widget.pickupPoint} → ${widget.destinationPoint}), lalu membuka WhatsApp darurat.',
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buka WhatsApp SOS'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSending = true);

    try {
      final service = widget.sosService ?? SosService();
      await service.triggerSosWhatsApp(
        emergencyPhone: widget.emergencyPhone,
        orderId: widget.orderId,
        tripStatus: widget.tripStatus,
        pickupPoint: widget.pickupPoint,
        destinationPoint: widget.destinationPoint,
        driverName: widget.driverName,
        driverPlate: widget.driverPlate,
        driverRatingText: widget.driverRatingText,
        passengerName: widget.passengerName,
        passengerPhone: widget.passengerPhone,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.red.shade50,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _isSending ? null : _confirmAndSendSos,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isSending)
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.red.shade700,
                  ),
                )
              else
                Icon(
                  Icons.sos_rounded,
                  size: 18,
                  color: Colors.red.shade700,
                ),
              const SizedBox(width: 4),
              Text(
                _isSending ? 'GPS...' : 'SOS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.red.shade700,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}