// lib/screens/my_orders_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/sender/sender_drawer.dart';

import '../models/order_model.dart';

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  String? _userName;
  String? _userEmail;

  @override
  void initState() {
    super.initState();
    _loadUserData();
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Location service is disabled.")));
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Location permission denied.")));
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final googleMapsUrl = 'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      if (await canLaunchUrl(Uri.parse(googleMapsUrl))) {
        await launchUrl(Uri.parse(googleMapsUrl), mode: LaunchMode.externalApplication);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Could not open Google Maps")));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to get location.")));
    }
  }

  int _getStatusPriority(String status) {
    switch (status) {
      case 'accepted': return 0;
      case 'picked': return 1;
      case 'delivered': return 2;
      case 'cancelled':
      case 'not_completed': return 3;
      default: return 4;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text("Please log in to view your orders"),
              ElevatedButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false),
                child: const Text("Go to Login"),
              ),
            ],
          ),
        ),
      );
    }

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
        title: const Text("My Orders", style: TextStyle(color: Colors.black)),
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu, color: Colors.black),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('senderId', isEqualTo: user.uid)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return _buildEmptyState();
              }

              List<QueryDocumentSnapshot> docs = [...snapshot.data!.docs];
              docs.removeWhere((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return data['status'] == 'posted';
              });

              if (docs.isEmpty) {
                return _buildEmptyState();
              }

              docs.sort((a, b) {
                final orderA = OrderModel.fromJson(a.data() as Map<String, dynamic>);
                final orderB = OrderModel.fromJson(b.data() as Map<String, dynamic>);
                int pA = _getStatusPriority(orderA.status);
                int pB = _getStatusPriority(orderB.status);
                if (pA != pB) return pA.compareTo(pB);
                return orderB.createdAt.compareTo(orderA.createdAt);
              });

              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final order = OrderModel.fromJson(docs[index].data() as Map<String, dynamic>);
                  return _buildOrderCard(context, order);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle_outline, size: 60, color: Colors.green),
          const SizedBox(height: 16),
          const Text("No confirmed orders yet", style: TextStyle(fontSize: 18, color: Colors.grey)),
          const SizedBox(height: 8),
          const Text("Confirmed orders will appear here", textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, OrderModel order) {
    String statusText;
    Color statusColor;

    switch (order.status) {
      case 'accepted':
        statusText = "Courier assigned";
        statusColor = Colors.blue;
        break;
      case 'picked':
        statusText = "Picked up";
        statusColor = Colors.purple;
        break;
      case 'delivered':
        statusText = "Delivered";
        statusColor = Colors.green;
        break;
      case 'cancelled':
        statusText = "Cancelled";
        statusColor = Colors.red;
        break;
      case 'not_completed':
        statusText = "Not Completed";
        statusColor = Colors.redAccent;
        break;
      default:
        statusText = order.status;
        statusColor = Colors.grey;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(
              "To: ${_truncateAddress(order.dropAddress)}",
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "From: ${_truncateAddress(order.pickupAddress)}",
                  style: const TextStyle(color: Colors.black87),
                ),
                Text(
                  "Price: \$${order.finalPrice.toStringAsFixed(2)} • $statusText",
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (order.paymentStatus != null)
                  Text(
                    "Payment: ${order.paymentStatus}",
                    style: TextStyle(
                      color: order.paymentStatus == 'confirmed' ? Colors.green : Colors.red,
                    ),
                  ),
                const SizedBox(height: 4),
                if (order.status == 'accepted')
                  Text.rich(
                    TextSpan(
                      text: "Pickup Code: ",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      children: [
                        TextSpan(
                          text: order.pickupCode,
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                if ((order.status == 'picked' || order.status == 'delivered') &&
                    order.deliveryCode != null)
                  Text.rich(
                    TextSpan(
                      text: "Delivery Code: ",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      children: [
                        TextSpan(
                          text: order.deliveryCode!,
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            trailing: CircleAvatar(radius: 6, backgroundColor: statusColor),
            onTap: () => _showOrderDetails(context, order),
          ),
          if (order.status == 'picked')
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 12),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, '/order-tracking', arguments: order.orderId);
                  },
                  icon: const Icon(Icons.location_on, color: Colors.deepPurple),
                  label: const Text("Track Order", style: TextStyle(color: Colors.deepPurple)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.deepPurple),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ),
          if (order.status == 'delivered')
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  "Order Completed",
                  style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showOrderDetails(BuildContext context, OrderModel order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (context) {
        return FutureBuilder<String?>(
          future: _loadDeliveryManName(order.delivererId),
          builder: (context, nameSnapshot) {
            String? courierName = nameSnapshot.data;
            return DraggableScrollableSheet(
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              builder: (context, scrollController) {
                return SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Order Details", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 20),
                      _buildDetailRow("Order ID", _safeTruncate(order.orderId, 8)),
                      _buildDetailRow("From", order.pickupAddress),
                      _buildDetailRow("To", order.dropAddress),
                      _buildDetailRow("Price", "\$${order.finalPrice.toStringAsFixed(2)}"),
                      if (order.paymentMethod != null)
                        _buildDetailRow("Payment Method", order.paymentMethod!),
                      if (order.paymentStatus != null)
                        _buildDetailRow("Payment Status", order.paymentStatus!),
                      if (order.delivererId != null)
                        _buildDetailRow("Courier", courierName ?? "Loading..."),
                      if (order.pickupCode.isNotEmpty)
                        _buildDetailRow("Pickup Code", order.pickupCode),
                      if (order.deliveryCode != null)
                        _buildDetailRow("Delivery Code", order.deliveryCode!),
                      if (order.notes?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        const Text("Notes:", style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(order.notes!, style: const TextStyle(color: Colors.black)),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Text("Timeline", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      if (order.createdAt != null)
                        _buildTimelineItem("Order Created", order.createdAt!),
                      if (order.acceptedAt != null)
                        _buildTimelineItem("Accepted by Courier", order.acceptedAt!),
                      if (order.pickedAt != null)
                        _buildTimelineItem("Picked Up", order.pickedAt!),
                      if (order.deliveredAt != null)
                        _buildTimelineItem("Delivered", order.deliveredAt!),


                      const SizedBox(height: 30), // Add fixed space instead
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.grey),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text("Close", style: TextStyle(color: Colors.black)),
                            ),
                          ),
                          if (order.status == 'delivered') ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  _showInvoice(context, order);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: const Text("View Invoice", style: TextStyle(fontSize: 16, color: Colors.white)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildTimelineItem(String label, DateTime time) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(width: 16, height: 16, decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(_formatDateTime(time), style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showInvoice(BuildContext context, OrderModel order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (context) {
        return FutureBuilder<String?>(
          future: _loadDeliveryManName(order.delivererId),
          builder: (context, snapshot) {
            String? deliveryManName = snapshot.data;
            return DraggableScrollableSheet(
              initialChildSize: 0.9,
              maxChildSize: 0.95,
              builder: (context, scrollController) {
                return SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            const Text("ORDER INVOICE", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.deepPurple)),
                            const SizedBox(height: 8),
                            Text("Order #${_safeTruncate(order.orderId, 8)}", style: const TextStyle(fontSize: 16, color: Colors.grey)),
                            const SizedBox(height: 4),
                            Text("Order ${_getReadableStatus(order.status)}", style: TextStyle(fontSize: 14, color: _getStatusColor(order.status))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 25),
                      _buildSectionHeader("SENDER (FROM)"),
                      _buildAddressCard(order.pickupAddress),
                      const SizedBox(height: 20),
                      _buildSectionHeader("RECIPIENT (TO)"),
                      _buildAddressCard(order.dropAddress),
                      const SizedBox(height: 20),
                      if (deliveryManName != null || order.delivererId != null) ...[
                        _buildSectionHeader("DELIVERY AGENT"),
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  deliveryManName ?? 'Agent ID: ${_safeTruncate(order.delivererId!, 8)}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                if (order.delivererId != null)
                                  Text("ID: ${_safeTruncate(order.delivererId!, 12)}", style: const TextStyle(color: Colors.grey, fontSize: 14)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                      _buildSectionHeader("ORDER DETAILS"),
                      _buildDetailRow("Order ID", order.orderId),
                      _buildDetailRow("Created", _formatDateTime(order.createdAt)),
                      if (order.acceptedAt != null) _buildDetailRow("Accepted", _formatDateTime(order.acceptedAt!)),
                      if (order.pickedAt != null) _buildDetailRow("Picked Up", _formatDateTime(order.pickedAt!)),
                      if (order.deliveredAt != null) _buildDetailRow("Delivered", _formatDateTime(order.deliveredAt!)),
                      const SizedBox(height: 20),
                      if (order.pickupCode.isNotEmpty || order.deliveryCode != null) ...[
                        _buildSectionHeader("SECURITY CODES"),
                        if (order.pickupCode.isNotEmpty) _buildCodeRow("Pickup Code", order.pickupCode),
                        if (order.deliveryCode != null) _buildCodeRow("Delivery Code", order.deliveryCode!),
                        const SizedBox(height: 20),
                      ],
                      _buildSectionHeader("PAYMENT SUMMARY"),
                      _buildPaymentRow("Service Fee", "\$${order.finalPrice.toStringAsFixed(2)}"),
                      if (order.paymentMethod != null) _buildDetailRow("Payment Method", order.paymentMethod!),
                      if (order.paymentStatus != null) _buildDetailRow("Payment Status", order.paymentStatus!),
                      const Divider(height: 30),
                      _buildPaymentRow("TOTAL PAID", "\$${order.finalPrice.toStringAsFixed(2)}", isTotal: true),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text("Close", style: TextStyle(color: Colors.black)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _shareInvoice(context, order, deliveryManName),
                              icon: const Icon(Icons.share),
                              label: const Text("Share"),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // --- Helpers ---
  String _getReadableStatus(String status) {
    switch (status) {
      case 'posted': return 'Posted';
      case 'accepted': return 'Accepted';
      case 'picked': return 'Picked Up';
      case 'delivered': return 'Delivered';
      case 'cancelled': return 'Cancelled';
      case 'not_completed': return 'Not Completed';
      default: return status;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'delivered': return Colors.green;
      case 'cancelled':
      case 'not_completed': return Colors.red;
      case 'posted': return Colors.orange;
      case 'accepted': return Colors.blue;
      case 'picked': return Colors.purple;
      default: return Colors.grey;
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("$label:", style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 16), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold));
  }

  Widget _buildAddressCard(String address) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(address, style: const TextStyle(fontSize: 15)),
      ),
    );
  }

  Widget _buildCodeRow(String label, String code) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(6)),
            child: Text(code, style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Monospace')),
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
          Text(label, style: TextStyle(fontWeight: isTotal ? FontWeight.bold : FontWeight.normal)),
          Text(value, style: TextStyle(fontWeight: isTotal ? FontWeight.bold : FontWeight.w500, color: isTotal ? Colors.deepPurple : null)),
        ],
      ),
    );
  }

  String _truncateAddress(String address) {
    final parts = address.split(',');
    return parts.isNotEmpty ? parts[0].trim() : address;
  }

  String _safeTruncate(String text, int length) {
    if (text.length <= length) return text;
    return text.substring(0, length);
  }

  String _formatDateTime(DateTime date) {
    return "${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  Future<String?> _loadDeliveryManName(String? delivererId) async {
    if (delivererId == null) return null;
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(delivererId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return data['name'] as String?;
      }
    } catch (e) {
      // Ignore
    }
    return null;
  }

  Future<void> _shareInvoice(BuildContext context, OrderModel order, String? deliveryManName) async {
    String deliveryInfo = deliveryManName != null
        ? "Delivery Agent: $deliveryManName\n"
        : (order.delivererId != null ? "Agent ID: ${order.delivererId}\n" : "");
    String codes = "";
    if (order.pickupCode.isNotEmpty) codes += "Pickup Code: ${order.pickupCode}\n";
    if (order.deliveryCode != null) codes += "Delivery Code: ${order.deliveryCode}\n";

    String invoiceText = '''
ORDER INVOICE
Order #${order.orderId}
Status: ${_getReadableStatus(order.status)}

SENDER (FROM):
${order.pickupAddress}

RECIPIENT (TO):
${order.dropAddress}

DELIVERY DETAILS:
$deliveryInfo
Created: ${_formatDateTime(order.createdAt)}
${order.acceptedAt != null ? "Accepted: ${_formatDateTime(order.acceptedAt!)}\n" : ""}
${order.pickedAt != null ? "Picked Up: ${_formatDateTime(order.pickedAt!)}\n" : ""}
${order.deliveredAt != null ? "Delivered: ${_formatDateTime(order.deliveredAt!)}\n" : ""}

SECURITY CODES:
$codes

PAYMENT SUMMARY:
Service Fee: \$${order.finalPrice.toStringAsFixed(2)}
Payment Method: ${order.paymentMethod ?? "N/A"}
Payment Status: ${order.paymentStatus ?? "N/A"}

TOTAL PAID: \$${order.finalPrice.toStringAsFixed(2)}

Thank you for using our delivery service!
''';

    await Share.share(invoiceText);
  }
}