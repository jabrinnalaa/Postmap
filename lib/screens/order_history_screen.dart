// lib/screens/order_history_screen.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/order_model.dart';
import '../models/user_model.dart';
import 'invoice_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  String _filterStatus = 'all';
  String _dateRange = 'all';
  DateTimeRange? _customDateRange;

  static const List<String> _statusOptions = [
    'all',
    'posted',
    'accepted',
    'picked',
    'delivered',
    'cancelled',
    'expired',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Order History"),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterDialog,
          ),
        ],
      ),
      body: _buildOrderList(),
    );
  }

  Widget _buildOrderList() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Center(child: Text("Not logged in"));
    }

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(user.uid).get(),
      builder: (context, userSnapshot) {
        if (userSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
          return const Center(child: Text("User profile not found"));
        }

        final userData = UserModel.fromJson(userSnapshot.data!.data() as Map<String, dynamic>);
        bool isDeliveryAgent = userData.role == 'delivery' && userData.isApproved;

        Query orderQuery = FirebaseFirestore.instance.collection('orders');
        if (isDeliveryAgent) {
          orderQuery = orderQuery.where('delivererId', isEqualTo: user.uid);
        } else {
          orderQuery = orderQuery.where('senderId', isEqualTo: user.uid);
        }

        if (_filterStatus != 'all') {
          orderQuery = orderQuery.where('status', isEqualTo: _filterStatus);
        }

        Timestamp? startTimestamp;
        Timestamp? endTimestamp;
        if (_dateRange == '7') {
          startTimestamp = Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 7)));
        } else if (_dateRange == '30') {
          startTimestamp = Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 30)));
        } else if (_dateRange == 'custom' && _customDateRange != null) {
          startTimestamp = Timestamp.fromDate(_customDateRange!.start);
          endTimestamp = Timestamp.fromDate(_customDateRange!.end.add(const Duration(days: 1)));
        }

        if (startTimestamp != null) {
          orderQuery = orderQuery.where('createdAt', isGreaterThanOrEqualTo: startTimestamp);
        }
        if (endTimestamp != null) {
          orderQuery = orderQuery.where('createdAt', isLessThanOrEqualTo: endTimestamp);
        }

        return StreamBuilder<QuerySnapshot>(
          stream: orderQuery.orderBy('createdAt', descending: true).snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text("Error: ${snapshot.error}"));
            }
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const Center(child: Text("No orders found"));
            }

            return ListView.builder(
              itemCount: snapshot.data!.docs.length,
              itemBuilder: (context, index) {
                final order = OrderModel.fromJson(snapshot.data!.docs[index].data() as Map<String, dynamic>);
                return Card(
                  margin: const EdgeInsets.all(8),
                  child: ListTile(
                    title: Text("Order #${_safeTruncate(order.orderId, 8)}"),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_truncateAddress(order.pickupAddress)),
                        Text("→ ${_truncateAddress(order.dropAddress)}"),
                        Text("Price: \$${order.finalPrice.toStringAsFixed(2)}"),
                        Text("Date: ${_formatDate(order.createdAt)}"),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (order.status == 'delivered')
                          IconButton(
                            icon: const Icon(Icons.description, color: Colors.green),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => InvoiceScreen(order: order),
                                ),
                              );
                            },
                            tooltip: "View Invoice",
                          ),
                        _buildStatusBadge(order.status),
                      ],
                    ),
                    onTap: () => Navigator.pushNamed(context, '/order-tracking', arguments: order.orderId),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color = _getStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color, width: 1),
      ),
      child: Text(
        _formatStatus(status),
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'delivered': return Colors.green;
      case 'picked': return Colors.blue;
      case 'accepted': return Colors.blueAccent;
      case 'posted': return Colors.orange;
      case 'cancelled': return Colors.red;
      case 'expired': return Colors.grey;
      default: return Colors.grey;
    }
  }

  String _formatStatus(String status) {
    return status
        .split('_')
        .map((word) => word[0].toUpperCase() + (word.length > 1 ? word.substring(1) : ''))
        .join(' ');
  }

  String _truncateAddress(String address) {
    return address.split(',').first.trim();
  }

  String _formatDate(DateTime dateTime) {
    return "${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')}";
  }

  String _safeTruncate(String text, int length) {
    return text.length > length ? text.substring(0, length) : text;
  }

  Future<void> _showFilterDialog() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Filter Orders", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            const Text("Status:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: _statusOptions.map((status) {
                String label = status == 'all' ? 'All' : _formatStatus(status);
                return FilterChip(
                  label: Text(label),
                  selected: _filterStatus == status,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _filterStatus = status);
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            const Text("Date Range:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                _buildDateChip('all', 'All Time'),
                _buildDateChip('7', 'Last 7 Days'),
                _buildDateChip('30', 'Last 30 Days'),
                _buildDateChip('custom', 'Custom'),
              ],
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Apply Filters"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateChip(String value, String label) {
    bool isSelected = _dateRange == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) async {
        if (selected) {
          if (value == 'custom') {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
              currentDate: DateTime.now(),
            );
            if (picked != null) {
              setState(() {
                _dateRange = value;
                _customDateRange = picked;
              });
            }
          } else {
            setState(() {
              _dateRange = value;
              _customDateRange = null;
            });
          }
        }
      },
    );
  }
}