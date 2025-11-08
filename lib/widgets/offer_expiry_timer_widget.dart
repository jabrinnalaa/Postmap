// lib/widgets/offer_expiry_timer_widget.dart
import 'package:flutter/material.dart';

class OfferExpiryTimer extends StatelessWidget {
  final DateTime expiresAt;
  final VoidCallback onExpired;

  const OfferExpiryTimer({
    super.key,
    required this.expiresAt,
    required this.onExpired,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
      builder: (context, snapshot) {
        Duration remaining = expiresAt.difference(DateTime.now());
        if (remaining.inSeconds <= 0) {
          onExpired();
          return const Text("Expired", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold));
        }
        String timer = '${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}';
        return Text("Expires in: $timer", style: const TextStyle(color: Colors.orange));
      },
    );
  }
}