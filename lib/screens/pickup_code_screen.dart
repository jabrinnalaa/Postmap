// lib/screens/pickup_code_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/order_model.dart';

class PickupCodeScreen extends StatefulWidget {
  final String orderId;
  const PickupCodeScreen({super.key, required this.orderId});

  @override
  State<PickupCodeScreen> createState() => _PickupCodeScreenState();
}

class _PickupCodeScreenState extends State<PickupCodeScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _confirmPickup() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || code.length != 6) {
      setState(() => _errorMessage = "Please enter a 6-digit pickup code");
      return;
    }

    setState(() => _isLoading = true);
    try {
      final orderDoc = await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .get();

      if (!orderDoc.exists) {
        setState(() => _errorMessage = "Order not found");
        return;
      }

      final order = OrderModel.fromJson(orderDoc.data() as Map<String, dynamic>);
      if (order.status != 'accepted') {
        setState(() => _errorMessage = "Order is not in 'accepted' state");
        return;
      }

      if (!order.isValidPickupCode(code)) {
        setState(() => _errorMessage = "Invalid pickup code");
        return;
      }

      String deliveryCode = _generateDeliveryCode(widget.orderId);

      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .update({
        'status': 'picked',
        'pickedAt': Timestamp.now(),
        'pickedByDeviceId': FirebaseAuth.instance.currentUser?.uid,
        'deliveryCode': deliveryCode,
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Pickup confirmed!")),
      );
      Navigator.pop(context, true);

    } catch (e) {
      setState(() => _errorMessage = "Failed to confirm pickup: ${e.toString()}");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _generateDeliveryCode(String orderId) {
    int hash = orderId.hashCode;
    if (hash < 0) hash = -hash;
    return (hash % 1000000).toString().padLeft(6, '0');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Confirm Pickup"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Enter the 6-digit pickup code provided by the sender:",
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  counterText: "",
                  hintText: "••••••",
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _confirmPickup,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Confirm Pickup", style: TextStyle(color: Colors.white, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}