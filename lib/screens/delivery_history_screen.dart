// lib/screens/delivery_history_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';

import '../models/order_model.dart';

class DeliveryHistoryScreen extends StatelessWidget {
  const DeliveryHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text("Please log in to view delivery history"),
              ElevatedButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false),
                child: const Text("Go to Login"),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        foregroundColor: Colors.black,
        backgroundColor: Colors.white,
        title: const Text("Delivery History"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('delivererId', isEqualTo: user.uid)
                .where('status', isEqualTo: 'delivered')
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Center(child: Text("No completed deliveries yet"));
              }

              return ListView.builder(
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  final doc = snapshot.data!.docs[index];
                  final order = OrderModel.fromJson(doc.data() as Map<String, dynamic>);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: ListTile(
                      title: Text(
                        "Delivered: ${order.dropAddress}",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        "From: ${order.pickupAddress} • \$${order.deliveryManEarnings.toStringAsFixed(2)}",
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DeliveryDetailsScreen(orderId: order.orderId),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class DeliveryDetailsScreen extends StatelessWidget {
  final String orderId;

  const DeliveryDetailsScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        foregroundColor: Colors.black, // icon & title color
        backgroundColor: Colors.white,
        title: const Text("Delivery Details"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () async {
              final doc = await FirebaseFirestore.instance.collection('orders').doc(orderId).get();
              if (!doc.exists) return;

              final order = OrderModel.fromJson(doc.data() as Map<String, dynamic>);
              final invoiceText = _generateFullInvoiceText(order);
              await Share.share(invoiceText);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: FutureBuilder<DocumentSnapshot>(
            future: FirebaseFirestore.instance.collection('orders').doc(orderId).get(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!snapshot.hasData || !snapshot.data!.exists) {
                return const Center(child: Text("Delivery not found"));
              }

              final order = OrderModel.fromJson(snapshot.data!.data() as Map<String, dynamic>);

              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Delivery Summary",
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),

                    // Sender Info
                    const Text("Sender", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    _buildDetailRow("Mobile", order.senderMobileNumber ?? "Not provided"),
                    const SizedBox(height: 16),

                    // Addresses
                    const Text("Addresses", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    _buildDetailRow("Pickup", order.pickupAddress),
                    _buildDetailRow("Drop-off", order.dropAddress),
                    const SizedBox(height: 16),

                    // Timeline
                    const Text("Timeline", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    _buildOptionalTimeRow("Order Placed", order.createdAt),
                    _buildOptionalTimeRow("Accepted", order.acceptedAt),
                    _buildOptionalTimeRow("Picked Up", order.pickedAt),
                    _buildOptionalTimeRow("Delivered", order.deliveredAt),
                    const SizedBox(height: 16),

                    // Earnings & Payment
                    const Text("Payment & Earnings", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    _buildDetailRow("Payment Method", order.paymentMethod ?? "N/A"),
                    _buildDetailRow("Payment Status", order.paymentStatus?.capitalize() ?? "N/A"),
                    _buildDetailRow("Total Paid", "\$${order.finalPrice.toStringAsFixed(2)}"),
                    _buildDetailRow("Your Earnings", "\$${order.deliveryManEarnings.toStringAsFixed(2)}"),
                    const SizedBox(height: 16),

                    // Codes
                    const Text("Verification Codes", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(),
                    _buildDetailRow("Pickup Code", order.pickupCode),
                    if (order.deliveryCode != null) ...[
                      _buildDetailRow("Delivery Code", order.deliveryCode!),
                    ],
                    const SizedBox(height: 16),

                    // Notes
                    if (order.notes?.isNotEmpty == true) ...[
                      const Text("Notes", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const Divider(),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(order.notes!),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Share Button
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonal(
                        onPressed: () async {
                          final invoiceText = _generateFullInvoiceText(order);
                          await Share.share(invoiceText);
                        },
                        child: const Text("Share Full Invoice"),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text("Close"),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              "$label:",
              style: const TextStyle(fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.black),
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildOptionalTimeRow(String label, DateTime? time) {
    final display = time != null ? _formatDateTime(time) : "—";
    return _buildDetailRow(label, display);
  }

  String _formatDateTime(DateTime date) {
    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  String _generateFullInvoiceText(OrderModel order) {
    final buffer = StringBuffer();

    buffer.writeln("📦 DELIVERY INVOICE");
    buffer.writeln("=" * 30);
    buffer.writeln("");

    // Sender
    buffer.writeln("👤 SENDER");
    buffer.writeln("Mobile: ${order.senderMobileNumber ?? "Not provided"}");
    buffer.writeln("");

    // Addresses
    buffer.writeln("📍 ADDRESSES");
    buffer.writeln("Pickup: ${order.pickupAddress}");
    buffer.writeln("Drop-off: ${order.dropAddress}");
    buffer.writeln("");

    // Timeline
    buffer.writeln("⏱️ TIMELINE");
    buffer.writeln("Order Placed: ${_formatDateTime(order.createdAt)}");
    if (order.acceptedAt != null) {
      buffer.writeln("Accepted: ${_formatDateTime(order.acceptedAt!)}");
    }
    if (order.pickedAt != null) {
      buffer.writeln("Picked Up: ${_formatDateTime(order.pickedAt!)}");
    }
    if (order.deliveredAt != null) {
      buffer.writeln("Delivered: ${_formatDateTime(order.deliveredAt!)}");
    }
    buffer.writeln("");

    // Payment
    buffer.writeln("💰 PAYMENT & EARNINGS");
    buffer.writeln("Payment Method: ${order.paymentMethod ?? "N/A"}");
    buffer.writeln("Payment Status: ${order.paymentStatus?.capitalize() ?? "N/A"}");
    buffer.writeln("Total Paid by Sender: \$${order.finalPrice.toStringAsFixed(2)}");
    buffer.writeln("Your Earnings: \$${order.deliveryManEarnings.toStringAsFixed(2)}");
    buffer.writeln("");

    // Codes
    buffer.writeln("🔑 VERIFICATION CODES");
    buffer.writeln("Pickup Code: ${order.pickupCode}");
    if (order.deliveryCode != null) {
      buffer.writeln("Delivery Code: ${order.deliveryCode!}");
    }
    buffer.writeln("");

    // Notes
    if (order.notes?.isNotEmpty == true) {
      buffer.writeln("📝 NOTES");
      buffer.writeln(order.notes!);
      buffer.writeln("");
    }

    buffer.writeln("Issued on: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}");
    buffer.writeln("Thank you for your service!");

    return buffer.toString();
  }
}

extension StringCapitalize on String {
  String capitalize() {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1).toLowerCase()}';
  }
}