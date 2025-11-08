// lib/screens/order_confirmed_screen.dart
import 'package:flutter/material.dart';

class OrderConfirmedScreen extends StatelessWidget {
  final String orderId;
  final String pickupCode;
  final String paymentMethod;

  const OrderConfirmedScreen({
    super.key,
    required this.orderId,
    required this.pickupCode,
    required this.paymentMethod,
  });

  @override
  Widget build(BuildContext context) {
    String methodLabel = {
      'stripe': 'Credit/Debit Card',
      'paypal': 'PayPal',
      'cash': 'Cash on Delivery',
    }[paymentMethod] ?? 'Payment';

    return Scaffold(
      appBar: AppBar(title: const Text('Order Confirmed')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 80),
              const SizedBox(height: 20),
              const Text(
                'Your order has been confirmed!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text('Payment: $methodLabel', style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 16),
              const Text(
                'Share this pickup code with your delivery person:',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  pickupCode,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 3),
                ),
              ),
              const SizedBox(height: 30),
              ElevatedButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/sender-home', (route) => false),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}