// lib/screens/payments_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart' hide Card;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/payment_service.dart';

class PaymentsScreen extends StatefulWidget {
  final String orderId;
  final double amount;
  const PaymentsScreen({
    super.key,
    required this.orderId,
    required this.amount,
  });

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  String _selectedPaymentMethod = "stripe";
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    Stripe.publishableKey = PaymentService.stripePublishableKey;
    Stripe.merchantIdentifier = 'merchant.com.yourapp';
  }

  String _generatePickupCode() {
    return (DateTime.now().millisecondsSinceEpoch % 1000000).toString().padLeft(6, '0');
  }

  Future<void> _finalizeOrder(String paymentMethod, String pickupCode) async {
    await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).update({
      'status': 'payment_confirmed',
      'paymentMethod': paymentMethod,
      'paymentStatus': 'confirmed',
      'pickupCode': pickupCode,
    });
  }

  Future<void> _payWithStripe() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not logged in");

      final result = await PaymentService.createStripePaymentIntent(
        orderId: widget.orderId,
        amount: widget.amount,
        currency: 'usd',
      );
      final clientSecret = result['clientSecret'] as String?;
      if (clientSecret == null) throw Exception("No client secret");

      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          style: ThemeMode.light,
          merchantDisplayName: "PostMap Delivery",
        ),
      );
      await Stripe.instance.presentPaymentSheet();

      final pickupCode = _generatePickupCode();
      await _finalizeOrder('stripe', pickupCode);
      Navigator.pop(context, {
        'paymentMethod': 'stripe',
        'pickupCode': pickupCode,
      });
    } catch (e) {
      if (mounted) {
        String msg = e is StripeException
            ? e.error.localizedMessage ?? "Stripe error"
            : e.toString();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$msg")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _payWithPayPal() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not logged in");

      final result = await PaymentService.createPayPalOrder(
        orderId: widget.orderId,
        amount: widget.amount,
        currency: 'usd',
      );
      final approvalUrl = result['approvalUrl'] as String?;
      final paypalOrderId = result['orderId'] as String?;
      if (approvalUrl == null || paypalOrderId == null) {
        throw Exception("No PayPal approval URL");
      }

      if (await canLaunchUrl(Uri.parse(approvalUrl))) {
        await launchUrl(Uri.parse(approvalUrl), mode: LaunchMode.externalApplication);
        final shouldCapture = await _showPayPalReturnDialog();
        if (shouldCapture) {
          await PaymentService.capturePayPalOrder(
            orderId: widget.orderId,
            paypalOrderId: paypalOrderId,
          );
          final pickupCode = _generatePickupCode();
          await _finalizeOrder('paypal', pickupCode);
          Navigator.pop(context, {
            'paymentMethod': 'paypal',
            'pickupCode': pickupCode,
          });
        }
      } else {
        throw Exception("Can't open PayPal");
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("PayPal error: ${e.toString()}")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool> _showPayPalReturnDialog() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("PayPal Payment"),
        content: const Text("Did you complete the payment on PayPal?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("No")),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text("Yes")),
        ],
      ),
    ) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Payment Method"),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Select Payment Method", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              _buildPaymentOption(title: "Credit/Debit Card", subtitle: "Test card: 4242...", icon: Icons.credit_card, value: "stripe"),
              const SizedBox(height: 16),
              _buildPaymentOption(title: "PayPal", subtitle: "Sandbox test account", icon: Icons.account_balance_wallet, value: "paypal"),
              const SizedBox(height: 16),
              _buildPaymentOption(title: "Cash on Delivery", subtitle: "Pay when delivery arrives", icon: Icons.money, value: "cash"),
              const SizedBox(height: 30),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Total Amount:", style: TextStyle(fontSize: 16)),
                  Text("\$${widget.amount.toStringAsFixed(2)} USD", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                    if (_selectedPaymentMethod == "cash") {
                      final pickupCode = _generatePickupCode();
                      _finalizeOrder('cash', pickupCode).then((_) {
                        Navigator.pop(context, {
                          'paymentMethod': 'cash',
                          'pickupCode': pickupCode,
                        });
                      });
                    } else if (_selectedPaymentMethod == "stripe") {
                      _payWithStripe();
                    } else {
                      _payWithPayPal();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                    _selectedPaymentMethod == "stripe"
                        ? "Pay with Card"
                        : _selectedPaymentMethod == "paypal"
                        ? "Pay with PayPal"
                        : "Confirm Cash on Delivery",
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentOption({required String title, required String subtitle, required IconData icon, required String value}) {
    final isSelected = _selectedPaymentMethod == value;
    return Card(
      color: isSelected ? Colors.blueAccent.withOpacity(0.1) : null,
      child: RadioListTile<String>(
        title: Text(title),
        subtitle: Text(subtitle),
        secondary: Icon(icon, color: Colors.blueAccent),
        value: value,
        groupValue: _selectedPaymentMethod,
        onChanged: (value) => setState(() => _selectedPaymentMethod = value!),
        activeColor: Colors.blueAccent,
      ),
    );
  }
}