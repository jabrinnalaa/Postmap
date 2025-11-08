// lib/widgets/sender/update_offer_widget.dart
import 'package:flutter/material.dart';
import 'dart:async';

import '../../models/order_model.dart';

class UpdateOfferWidget extends StatefulWidget {
  final OrderModel currentOrder;
  final Future<void> Function(double newPrice) onUpdateOffer;
  final DateTime expiresAt;

  const UpdateOfferWidget({
    super.key,
    required this.currentOrder,
    required this.onUpdateOffer,
    required this.expiresAt,
  });

  @override
  State<UpdateOfferWidget> createState() => _UpdateOfferWidgetState();
}

class _UpdateOfferWidgetState extends State<UpdateOfferWidget> {
  double _adjustment = 0.0;
  late Timer _countdownTimer;
  Duration _remainingTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemainingTime();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _updateRemainingTime();
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer.cancel();
    super.dispose();
  }

  void _updateRemainingTime() {
    final now = DateTime.now();
    if (now.isAfter(widget.expiresAt)) {
      setState(() {
        _remainingTime = Duration.zero;
      });
      return;
    }
    setState(() {
      _remainingTime = widget.expiresAt.difference(now);
    });
  }

  String _formatDuration(Duration duration) {
    if (duration == Duration.zero) return "Expired";
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return "${minutes}m ${seconds}s";
  }

  double get _adjustedPrice => (widget.currentOrder.estimatedPrice! + _adjustment).clamp(1.0, 500.0) as double;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Text(
            "Current offer: \$${_adjustedPrice.toStringAsFixed(2)}",
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.teal,
            ),
          ),
          const SizedBox(height: 24),

          // "Raise by" label
          const Text(
            "Raise by:",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Minus Button
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.red, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: IconButton(
                  padding: const EdgeInsets.all(8),
                  onPressed: () => setState(() => _adjustment -= 0.5),
                  icon: const Icon(Icons.remove, color: Colors.red, size: 20),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey, width: 1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  "\$0.50",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.green, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: IconButton(
                  padding: const EdgeInsets.all(8),
                  onPressed: () => setState(() => _adjustment += 0.5),
                  icon: const Icon(Icons.add, color: Colors.green, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                final newPrice = _adjustedPrice;
                setState(() => _adjustment = 0.0); // reset after update
                await widget.onUpdateOffer(newPrice);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                "Update Offer Fair",
                style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Text(
            "Expires in: ${_formatDuration(_remainingTime)}",
            style: TextStyle(
              color: _remainingTime.inSeconds < 60 ? Colors.red : Colors.orange,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}