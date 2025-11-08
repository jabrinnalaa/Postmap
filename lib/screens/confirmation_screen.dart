// lib/screens/confirmation_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/order_model.dart';

class ConfirmationScreen extends StatelessWidget {
  final String orderId;

  const ConfirmationScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Order Confirmed")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('orders').doc(orderId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final order = OrderModel.fromJson(snapshot.data!.data() as Map<String, dynamic>);
          if (order.status != 'accepted') {
            return const Center(child: Text("Order not confirmed yet..."));
          }

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Order Confirmed!", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Text("Pickup: ${order.pickupAddress}"),
                Text("Drop-off: ${order.dropAddress}"),
                Text("Price: \$${order.finalPrice.toStringAsFixed(2)}"),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text("Back to Home"),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}