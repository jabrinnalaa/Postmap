// lib/widgets/delivery/available_delivery_card.dart
import 'package:flutter/material.dart';
import '../../models/order_model.dart';

class AvailableDeliveryCard extends StatelessWidget {
  final OrderModel order;
  final double distanceKm;
  final VoidCallback onOfferFair;

  const AvailableDeliveryCard({
    super.key,
    required this.order,
    required this.distanceKm,
    required this.onOfferFair,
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
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.location_on, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text("${distanceKm.toStringAsFixed(1)} km away", style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text("📍 ${_getFirstLine(order.pickupAddress)}", style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 4),
                  Text("📍 ${_getFirstLine(order.dropAddress)}", style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Column(
              children: [
                Icon(Icons.directions_car, color: Colors.blue, size: 48),
                const SizedBox(height: 8),
                Text("\$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}", style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}