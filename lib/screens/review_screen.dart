// lib/screens/review_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/offer_model.dart';

class ReviewScreen extends StatefulWidget {
  final String orderId;
  final OfferModel acceptedOffer;

  const ReviewScreen({
    super.key,
    required this.orderId,
    required this.acceptedOffer,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  String? _courierName;
  String? _courierPhotoUrl;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCourierInfo();
  }

  Future<void> _loadCourierInfo() async {
    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.acceptedOffer.deliveryManId)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>;
        setState(() {
          _courierName = data['name'] ?? 'Courier';
          _courierPhotoUrl = data['profileImageUrl'];
        });
      }
    } catch (e) {
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Review Order"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Your Courier",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (_courierPhotoUrl != null)
                      CircleAvatar(
                        radius: 24,
                        backgroundImage: NetworkImage(_courierPhotoUrl!),
                      )
                    else
                      const CircleAvatar(
                        radius: 24,
                        child: Icon(Icons.person, color: Colors.white),
                      ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _courierName ?? "Courier",
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const Text("Rated 4.8 ★", style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                const Text(
                  "Delivery Details",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _buildAddressCard(
                  icon: Icons.location_on,
                  title: "Pickup Address",
                  address: widget.acceptedOffer.message,
                ),
                const SizedBox(height: 16),
                _buildAddressCard(
                  icon: Icons.location_off,
                  title: "Drop-off Address",
                  address: "Destination address",
                ),
                const SizedBox(height: 24),

                const Text(
                  "Price Summary",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _buildPriceRow("Delivery Fee", widget.acceptedOffer.price),
                const SizedBox(height: 8),
                _buildPriceRow("Total", widget.acceptedOffer.price, isTotal: true),

                const Spacer(),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pushNamed(
                        context,
                        '/payments',
                        arguments: {
                          'orderId': widget.orderId,
                          'amount': widget.acceptedOffer.price,
                        },
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text(
                      "Confirm & Pay",
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddressCard({
    required IconData icon,
    required String title,
    required String address,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.deepPurple),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(address),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceRow(String label, double amount, {bool isTotal = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontWeight: isTotal ? FontWeight.bold : FontWeight.normal)),
        Text(
          "\$${amount.toStringAsFixed(2)}${isTotal ? ' USD' : ''}",
          style: TextStyle(
            fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            fontSize: isTotal ? 18 : null,
            color: isTotal ? Colors.green : null,
          ),
        ),
      ],
    );
  }
}