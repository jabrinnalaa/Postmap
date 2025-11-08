// lib/screens/verification_code_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/order_model.dart';

class VerificationCodeScreen extends StatefulWidget {
  final String mode;
  final String orderId;
  const VerificationCodeScreen({
    super.key,
    required this.mode,
    required this.orderId,
  });

  @override
  State<VerificationCodeScreen> createState() => _VerificationCodeScreenState();
}

class _VerificationCodeScreenState extends State<VerificationCodeScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelivery() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || code.length != 6) {
      setState(() => _errorMessage = "Please enter a 6-digit delivery code");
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
      if (order.status != 'picked') {
        setState(() => _errorMessage = "Order is not in 'picked' state");
        return;
      }

      if (order.deliveryCode != code) {
        setState(() => _errorMessage = "Invalid delivery code");
        return;
      }

      final double earnings = order.finalPrice;

      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .update({
        'status': 'delivered',
        'deliveredAt': Timestamp.now(),
        'deliveredByDeviceId': FirebaseAuth.instance.currentUser?.uid,
        'deliveryManEarnings': earnings,
      });

      if (order.delivererId != null) {
        if (order.isPrepaid) {
          // Prepaid: add to BOTH
          await FirebaseFirestore.instance
              .collection('users')
              .doc(order.delivererId)
              .update({
            'totalEarnings': FieldValue.increment(earnings),
            'availableForWithdrawal': FieldValue.increment(earnings),
          });
        } else {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(order.delivererId)
              .update({
            'totalEarnings': FieldValue.increment(earnings),
          });
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Delivery confirmed!")),
      );
      Navigator.pop(context, true);

    } catch (e) {
      setState(() => _errorMessage = "Failed to confirm delivery: ${e.toString()}");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Confirm Delivery"),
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
                "Enter the 6-digit delivery code provided by the sender:",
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
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  counterText: "",
                  hintText: "••••••",
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _confirmDelivery,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Confirm Delivery", style: TextStyle(color: Colors.white, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}