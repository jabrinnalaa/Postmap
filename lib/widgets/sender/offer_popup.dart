// lib/widgets/sender/offer_popup.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/offer_model.dart';
import '../../models/order_model.dart';

class OfferPopup extends StatelessWidget {
  final OfferModel offer;
  final OrderModel currentOrder;
  final int countdownSeconds;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  const OfferPopup({
    super.key,
    required this.offer,
    required this.currentOrder,
    required this.countdownSeconds,
    required this.onAccept,
    required this.onDecline,
  });

  String _formatCountdown(int totalSeconds) {
    int minutes = totalSeconds ~/ 60;
    int seconds = totalSeconds % 60;
    return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(offer.deliveryManId).get(),
      builder: (context, userSnapshot) {
        String courierName = "Courier";
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          courierName = (userSnapshot.data!.data() as Map<String, dynamic>)['name'] ?? 'Courier';
        }

        double priceDiff = offer.price - (currentOrder.estimatedPrice ?? 0);
        String diffText = priceDiff >= 0
            ? "+\$${priceDiff.toStringAsFixed(2)}"
            : "−\$${(-priceDiff).toStringAsFixed(2)}";

        return Stack(
          children: [
            Container(color: Colors.black54),
            Center(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("New Offer!", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Text("From: ${currentOrder.pickupAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text("To: ${currentOrder.dropAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Row(children: [const Icon(Icons.person, color: Colors.grey), const SizedBox(width: 8), Text(courierName)]),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Your price:", style: TextStyle(color: Colors.grey)),
                        Text("\$${currentOrder.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Offer (${diffText}):", style: const TextStyle(color: Colors.grey)),
                        Text("\$${offer.price.toStringAsFixed(2)}", style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: priceDiff < 0 ? Colors.green : Colors.orange,
                        )),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (offer.message.isNotEmpty) ...[
                      const Text("Message:", style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(offer.message),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      "Auto-decline in: ${_formatCountdown(countdownSeconds)}",
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: onDecline,
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.grey),
                            child: const Text("Decline", style: TextStyle(color: Colors.white)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: onAccept,
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                            child: const Text("Accept", style: TextStyle(color: Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}