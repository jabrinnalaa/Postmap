// lib/screens/invoice_screen.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/sender/sender_drawer.dart';

import '../models/order_model.dart';


class InvoiceScreen extends StatefulWidget {
  final OrderModel order;

  const InvoiceScreen({super.key, required this.order});

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  String? _deliveryManName;

  String? _userName;
  String? _userEmail;

  @override
  void initState() {
    super.initState();
    _loadDeliveryManName();
    _loadUserData();
  }

  Future<void> _loadDeliveryManName() async {
    if (widget.order.delivererId == null) return;
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.order.delivererId!)
          .get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        setState(() {
          _deliveryManName = data['name'] as String? ?? 'Delivery Agent';
        });
      }
    } catch (e) {
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = doc.data() as Map<String, dynamic>?;
      if (mounted) {
        setState(() {
          _userName = data?['name'] ?? "Sender";
          _userEmail = data?['email'] ?? user.email ?? "";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _userName = "Sender";
          _userEmail = user.email ?? "";
        });
      }
    }
  }

  void _logout() async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  void _switchToDeliveryMode() {
    Navigator.pop(context);
    Navigator.pushNamed(context, '/role-selection');
  }

  Future<void> _shareCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Location service is disabled.")),
      );
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Location permission denied.")),
      );
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final googleMapsUrl =
          'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      if (await canLaunchUrl(Uri.parse(googleMapsUrl))) {
        await launchUrl(
          Uri.parse(googleMapsUrl),
          mode: LaunchMode.externalApplication,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open Google Maps")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Failed to get location.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: SenderDrawer(
        userName: _userName,
        userEmail: _userEmail,
        onLogout: _logout,
        onSwitchToDeliveryMode: _switchToDeliveryMode,
      ),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        title: Text(
          "Invoice - ${_getStatusTitle()}",
          style: const TextStyle(color: Colors.black),
        ),
        leading: IconButton(
          icon: const Icon(Icons.menu, color: Colors.black),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.black),
            onPressed: () => _shareInvoice(),
          ),
        ],
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Column(
                  children: [
                    const Text(
                      "ORDER INVOICE",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.deepPurple,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Order #${_safeTruncate(widget.order.orderId, 8)}",
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getStatusTitle(),
                      style: const TextStyle(fontSize: 14, color: Colors.green),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              _buildSectionHeader("SENDER (FROM)"),
              _buildAddressCard(widget.order.pickupAddress),
              const SizedBox(height: 20),
              _buildSectionHeader("RECIPIENT (TO)"),
              _buildAddressCard(widget.order.dropAddress),
              const SizedBox(height: 20),
              if (_deliveryManName != null || widget.order.delivererId != null) ...[
                _buildSectionHeader("DELIVERY AGENT"),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _deliveryManName ?? 'Agent ID: ${_safeTruncate(widget.order.delivererId!, 8)}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        if (widget.order.delivererId != null)
                          Text(
                            "ID: ${_safeTruncate(widget.order.delivererId!, 12)}",
                            style: const TextStyle(color: Colors.grey, fontSize: 14),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              _buildSectionHeader("ORDER DETAILS"),
              _buildDetailRow("Order ID", widget.order.orderId),
              _buildDetailRow("Created", _formatDateTime(widget.order.createdAt)),
              if (widget.order.acceptedAt != null)
                _buildDetailRow("Accepted", _formatDateTime(widget.order.acceptedAt!)),
              if (widget.order.pickedAt != null)
                _buildDetailRow("Picked Up", _formatDateTime(widget.order.pickedAt!)),
              if (widget.order.deliveredAt != null)
                _buildDetailRow("Delivered", _formatDateTime(widget.order.deliveredAt!)),
              _buildDetailRow("Status", _getStatusTitle()),
              const SizedBox(height: 20),
              if (widget.order.pickupCode.isNotEmpty || widget.order.deliveryCode != null) ...[
                _buildSectionHeader("SECURITY CODES"),
                if (widget.order.pickupCode.isNotEmpty)
                  _buildCodeRow("Pickup Code", widget.order.pickupCode),
                if (widget.order.deliveryCode != null)
                  _buildCodeRow("Delivery Code", widget.order.deliveryCode!),
                const SizedBox(height: 20),
              ],
              _buildSectionHeader("PAYMENT SUMMARY"),
              _buildPaymentRow("Service Fee", "\$${widget.order.finalPrice.toStringAsFixed(2)}"),
              if (widget.order.paymentMethod != null)
                _buildDetailRow("Payment Method", widget.order.paymentMethod!),
              if (widget.order.paymentStatus != null)
                _buildDetailRow("Payment Status", widget.order.paymentStatus!),
              const Divider(height: 30),
              _buildPaymentRow(
                "TOTAL PAID",
                "\$${widget.order.finalPrice.toStringAsFixed(2)}",
                isTotal: true,
              ),
              const Spacer(),
              const Text(
                "Thank you for using our delivery service!",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getStatusTitle() {
    switch (widget.order.status) {
      case 'accepted':
        return "Order Accepted";
      case 'picked':
        return "Package Picked Up";
      case 'delivered':
        return "Order Delivered";
      default:
        return widget.order.status.toUpperCase();
    }
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.black,
      ),
    );
  }

  Widget _buildAddressCard(String address) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          address,
          style: const TextStyle(fontSize: 15, height: 1.4),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 15, color: Colors.black87),
          ),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: Colors.black,
                overflow: TextOverflow.ellipsis,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeRow(String label, String code) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              code,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentRow(String label, String value, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              color: Colors.black87,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
              color: isTotal ? Colors.deepPurple : Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    return "${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  String _safeTruncate(String text, int length) {
    if (text.length <= length) return text;
    return text.substring(0, length);
  }

  Future<void> _shareInvoice() async {
    String status = _getStatusTitle();
    String deliveryManInfo = _deliveryManName != null
        ? "Delivery Agent: $_deliveryManName\n"
        : (widget.order.delivererId != null
        ? "Agent ID: ${widget.order.delivererId}\n"
        : "");

    String codes = "";
    if (widget.order.pickupCode.isNotEmpty) {
      codes += "Pickup Code: ${widget.order.pickupCode}\n";
    }
    if (widget.order.deliveryCode != null) {
      codes += "Delivery Code: ${widget.order.deliveryCode}\n";
    }

    String invoiceText = '''
ORDER INVOICE
Order #${widget.order.orderId}
Status: $status

SENDER (FROM):
${widget.order.pickupAddress}

RECIPIENT (TO):
${widget.order.dropAddress}

DELIVERY DETAILS:
$deliveryManInfo
Created: ${_formatDateTime(widget.order.createdAt)}
${widget.order.acceptedAt != null ? "Accepted: ${_formatDateTime(widget.order.acceptedAt!)}\n" : ""}
${widget.order.pickedAt != null ? "Picked Up: ${_formatDateTime(widget.order.pickedAt!)}\n" : ""}
${widget.order.deliveredAt != null ? "Delivered: ${_formatDateTime(widget.order.deliveredAt!)}\n" : ""}

SECURITY CODES:
$codes

PAYMENT SUMMARY:
Service Fee: \$${widget.order.finalPrice.toStringAsFixed(2)}
Payment Method: ${widget.order.paymentMethod ?? "N/A"}
Payment Status: ${widget.order.paymentStatus ?? "N/A"}

TOTAL PAID: \$${widget.order.finalPrice.toStringAsFixed(2)}

Thank you for using our delivery service!
''';

    await Share.share(invoiceText);
  }
}