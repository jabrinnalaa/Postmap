// lib/widgets/delivery/active_delivery_card.dart
import 'package:flutter/material.dart';
import '../../models/order_model.dart';

class ActiveDeliveryCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onOpenMap;
  final VoidCallback onMarkDelivered;

  const ActiveDeliveryCard({
    super.key,
    required this.order,
    required this.onOpenMap,
    required this.onMarkDelivered,
  });

  String _getFirstLine(String? address) {
    if (address == null || address.isEmpty) return "Unknown";
    return address.split(',').first.trim();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "From: ${_getFirstLine(order.pickupAddress)}",
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              "To: ${_getFirstLine(order.dropAddress)}",
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    "📍 ${_getFirstLine(order.pickupAddress)}",
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "📍 ${_getFirstLine(order.dropAddress)}",
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: onOpenMap,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue[200],
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text("Open Map"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onMarkDelivered,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text("Mark as Delivered"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}