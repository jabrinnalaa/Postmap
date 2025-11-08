// lib/screens/sender_orders_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../models/order_model.dart';
import '../services/order_service.dart';
import '../widgets/offer_expiry_timer_widget.dart';

bool isOrderExpired(OrderModel order) {
  if (order.status != 'posted') return false;
  if (order.expiresAt == null) return false;
  return DateTime.now().isAfter(order.expiresAt!);
}

bool isOrderLocked(OrderModel order) {
  return order.delivererId != null && order.status == 'accepted';
}

class SenderOrdersScreen extends StatefulWidget {
  const SenderOrdersScreen({super.key});

  @override
  State<SenderOrdersScreen> createState() => _SenderOrdersScreenState();
}

class _SenderOrdersScreenState extends State<SenderOrdersScreen> {
  String _filter = 'All'; // All, Posted, Accepted, Delivered, Cancelled, Expired

  @override
  Widget build(BuildContext context) {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(body: const Center(child: Text("Not logged in")));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("My Orders"),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) => setState(() => _filter = value),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'All', child: Text('All')),
              PopupMenuItem(value: 'Posted', child: Text('Posted')),
              PopupMenuItem(value: 'Accepted', child: Text('Accepted')),
              PopupMenuItem(value: 'Picked', child: Text('Picked')),
              PopupMenuItem(value: 'Delivered', child: Text('Delivered')),
              PopupMenuItem(value: 'Cancelled', child: Text('Cancelled')),
              PopupMenuItem(value: 'Expired', child: Text('Expired')),
            ],
            icon: const Icon(Icons.filter_list),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('senderId', isEqualTo: user.uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text("No orders found"));
          }

          List<OrderModel> orders = snapshot.data!.docs
              .map((doc) => OrderModel.fromJson(doc.data() as Map<String, dynamic>))
              .toList();

          if (_filter != 'Expired') {
            orders = orders.where((order) => !isOrderExpired(order)).toList();
          }

          if (_filter != 'All') {
            orders = orders.where((order) =>
            _filter == 'Expired'
                ? isOrderExpired(order)
                : order.status == _filter.toLowerCase()
            ).toList();
          }

          return ListView.builder(
            itemCount: orders.length,
            itemBuilder: (context, index) {
              OrderModel order = orders[index];
              return _buildOrderCard(order);
            },
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(OrderModel order) {
    bool isLocked = isOrderLocked(order);
    bool isExpired = isOrderExpired(order);

    return Card(
      margin: const EdgeInsets.all(8),
      child: ExpansionTile(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Order #${order.orderId.substring(0, 8)}", style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(order.pickupAddress.split(',').first, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text("→ ${order.dropAddress.split(',').first}", maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        subtitle: Text("\$${order.finalPrice.toStringAsFixed(2)} • ${_formatStatus(order.status)}"),
        trailing: _buildStatusBadge(order.status, isExpired),
        children: [
          _buildOrderDetails(order),
          if (order.status == 'posted' && !isExpired && !isLocked)
            _buildRequestsSection(order),
        ],
      ),
    );
  }

  Widget _buildRequestsSection(OrderModel order) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('orders').doc(order.orderId).get(),
      builder: (context, orderSnapshot) {
        if (!orderSnapshot.hasData || !orderSnapshot.data!.exists) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text("Order data unavailable"),
          );
        }

        final orderData = orderSnapshot.data!.data() as Map<String, dynamic>;
        List<dynamic> requests = List.from(orderData['requests'] ?? []);

        // Filter pending requests
        List<dynamic> pendingRequests = requests
            .where((req) => req['status'] == 'pending')
            .toList();

        if (pendingRequests.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text("No offers yet. Couriers will see your request soon!"),
          );
        }

        return Column(
          children: pendingRequests.map((req) => _buildRequestCard(order.orderId, req)).toList(),
        );
      },
    );
  }

  Widget _buildRequestCard(String orderId, dynamic request) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(request['delivererId']).get(),
      builder: (context, userSnapshot) {
        String courierName = "Courier";
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          courierName = (userSnapshot.data!.data() as Map<String, dynamic>)['name'] ?? 'Courier';
        }

        bool isCounter = request['isCounter'] == true;
        String price = "\$${request['proposedPrice'].toStringAsFixed(2)}";
        String title = isCounter ? "Counter: $price • You" : "$price • $courierName";

        return Card(
          margin: const EdgeInsets.all(8),
          child: ListTile(
            title: Text(title),
            subtitle: Text(request['message'] ?? ''),
            trailing: isCounter
                ? null
                : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.check, color: Colors.green),
                  onPressed: () => _acceptRequest(orderId, request['id']),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.red),
                  onPressed: () => _rejectRequest(orderId, request['id']),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBadge(String status, bool isExpired) {
    Color color;
    String displayStatus = _formatStatus(status);

    if (isExpired) {
      color = Colors.red;
      displayStatus = "Expired";
    } else {
      switch (status) {
        case 'delivered': color = Colors.green; break;
        case 'picked': color = Colors.blue; break;
        case 'accepted': color = Colors.blueAccent; break;
        case 'posted': color = Colors.grey; break;
        case 'cancelled': color = Colors.red; break;
        default: color = Colors.grey;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color, width: 1),
      ),
      child: Text(displayStatus, style: TextStyle(color: color, fontSize: 12)),
    );
  }

  String _formatStatus(String status) {
    return status.split('_').map((word) => word[0].toUpperCase() + word.substring(1)).join(' ');
  }

  Widget _buildOrderDetails(OrderModel order) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Pickup: ${order.pickupAddress}", style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text("Drop-off: ${order.dropAddress}", style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text("Price: \$${order.finalPrice.toStringAsFixed(2)}", style: const TextStyle(fontSize: 16, color: Colors.green)),
          const SizedBox(height: 5),
          Text("Created: ${_formatDateTime(order.createdAt)}"),
          if (order.expiresAt != null && order.status == 'posted' && !isOrderExpired(order))
            OfferExpiryTimer(
              expiresAt: order.expiresAt!,
              onExpired: () {
                setState(() {}); // Refresh UI
              },
            ),
        ],
      ),
    );
  }

  Future<void> _acceptRequest(String orderId, String requestId) async {
    try {
      await OrderService().acceptOffer(orderId, requestId);
      Fluttertoast.showToast(msg: "Offer accepted! Courier assigned.");
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to accept offer. Try again.");
    }
  }

  Future<void> _rejectRequest(String orderId, String requestId) async {
    try {
      DocumentSnapshot orderDoc = await FirebaseFirestore.instance.collection('orders').doc(orderId).get();
      List<dynamic> requests = List.from(orderDoc.get('requests') ?? []);

      for (int i = 0; i < requests.length; i++) {
        if (requests[i]['id'] == requestId) {
          requests[i]['status'] = 'rejected';
          break;
        }
      }

      await FirebaseFirestore.instance.collection('orders').doc(orderId).update({
        'requests': requests,
      });

      Fluttertoast.showToast(msg: "Offer rejected");
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to reject offer");
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return "${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}";
  }
}