// lib/screens/delivery_request_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import '../models/order_model.dart';
import '../widgets/delivery/delivery_drawer.dart';

class DeliveryRequestScreen extends StatefulWidget {
  const DeliveryRequestScreen({super.key});

  @override
  State<DeliveryRequestScreen> createState() => _DeliveryRequestScreenState();
}

class _DeliveryRequestScreenState extends State<DeliveryRequestScreen> {
  Position? _currentPosition;
  bool _locationLoading = true;
  final double _radiusKm = 10.0;

  String? _userName;
  String? _userEmail;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>?;
        setState(() {
          _userName = data?['name'] ?? "Delivery Partner";
          _userEmail = data?['email'] ?? user.email;
        });
      } else {
        setState(() {
          _userName = "Delivery Partner";
          _userEmail = user.email;
        });
      }
    } catch (e) {
      setState(() {
        _userName = "Delivery Partner";
        _userEmail = user.email;
      });
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _locationLoading = false);
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _locationLoading = false);
          return;
        }
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        _currentPosition = position;
        _locationLoading = false;
      });
    } catch (e) {
      setState(() => _locationLoading = false);
    }
  }

  bool _isOrderWithinRadius(OrderModel order) {
    if (_currentPosition == null || order.pickupLatitude == null || order.pickupLongitude == null) {
      return false;
    }

    double distanceInMeters = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      order.pickupLatitude!,
      order.pickupLongitude!,
    );

    return (distanceInMeters / 1000) <= _radiusKm;
  }

  bool _isOrderExpired(DateTime? createdAt) {
    if (createdAt == null) return true;
    final now = DateTime.now();
    final expiryDuration = const Duration(minutes: 30); // Orders expire after 30 minutes
    return now.difference(createdAt.toLocal()) > expiryDuration;
  }

  String _formatTimePosted(DateTime? createdAt) {
    if (createdAt == null) return "Just now";
    final now = DateTime.now();
    final difference = now.difference(createdAt.toLocal());

    if (difference.inSeconds < 60) return "Just now";
    if (difference.inMinutes < 60) return "${difference.inMinutes} min ago";
    if (difference.inHours < 24) return "${difference.inHours} hr ago";
    return "${difference.inDays} days ago";
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text("Not logged in")));
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        title: const Text(
          "Delivery Requests",
          style: TextStyle(color: Colors.black),
        ),
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu, color: Colors.black),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        elevation: 0,
      ),
      drawer: DeliveryDrawer(
        userName: _userName,
        userEmail: _userEmail,
        onLogout: () {
          FirebaseAuth.instance.signOut();
          Navigator.of(context).pushReplacementNamed('/login');
        },
        onSwitchToSenderMode: () {
          Navigator.of(context).pushReplacementNamed('/sender-home');
        },
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('status', isEqualTo: 'posted')
                .where('senderId', isNotEqualTo: user.uid)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }

              List<OrderModel> availableOrders = [];
              if (snapshot.hasData) {
                availableOrders = snapshot.data!.docs
                    .map((doc) => OrderModel.fromJson(doc.data() as Map<String, dynamic>))
                    .where((order) =>
                _isOrderWithinRadius(order) &&
                    !_isOrderExpired(order.createdAt)
                )
                    .toList();
              }

              if (availableOrders.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.inbox, size: 60, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        _locationLoading
                            ? "Getting your location..."
                            : "No delivery requests within $_radiusKm km",
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _locationLoading = true);
                          _getCurrentLocation();
                        },
                        child: const Text("Refresh Location"),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                itemCount: availableOrders.length,
                itemBuilder: (context, index) {
                  final order = availableOrders[index];
                  return _buildOrderCard(context, order);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, OrderModel order) {
    double distanceToPickup = 0.0;
    if (_currentPosition != null && order.pickupLatitude != null && order.pickupLongitude != null) {
      distanceToPickup = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        order.pickupLatitude!,
        order.pickupLongitude!,
      ) / 1000; // Convert to km
    }

    String parcelType = "Parcel";
    if (order.notes?.toLowerCase().contains('food') ?? false) {
      parcelType = "Food";
    } else if (order.notes?.toLowerCase().contains('document') ?? false) {
      parcelType = "Document";
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance.collection('users').doc(order.senderId).get(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
                      final data = snapshot.data!.data() as Map<String, dynamic>?;
                      String? imageUrl = data?['profileImageUrl'];
                      if (imageUrl != null && imageUrl.isNotEmpty) {
                        return CircleAvatar(
                          radius: 20,
                          backgroundImage: NetworkImage(imageUrl),
                          backgroundColor: Colors.grey[200],
                        );
                      }
                    }
                    return CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.grey[200],
                      child: const Icon(Icons.person_outline, color: Colors.grey, size: 16),
                    );
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FutureBuilder<DocumentSnapshot>(
                    future: FirebaseFirestore.instance.collection('users').doc(order.senderId).get(),
                    builder: (context, snapshot) {
                      String senderName = "Sender";
                      if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
                        final data = snapshot.data!.data() as Map<String, dynamic>?;
                        senderName = data?['name'] ?? 'Sender';
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            senderName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          Text(
                            _formatTimePosted(order.createdAt),
                            style: const TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    "\$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}",
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Addresses
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: "From: ",
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                  ),
                  TextSpan(
                    text: order.pickupAddress.split(',').first,
                    style: const TextStyle(color: Colors.black87),
                  ),
                ],
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: "To: ",
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                  ),
                  TextSpan(
                    text: order.dropAddress.split(',').first,
                    style: const TextStyle(color: Colors.black87),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            Row(
              children: [
                // Distance to pickup
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 14, color: Colors.blue),
                      const SizedBox(width: 4),
                      Text(
                        "${distanceToPickup.toStringAsFixed(1)} km",
                        style: const TextStyle(color: Colors.blue, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Parcel type
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    parcelType,
                    style: const TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Notes (if available)
            if (order.notes != null && order.notes!.isNotEmpty)
              Text(
                '"${order.notes}"',
                style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

            const SizedBox(height: 16),

            // Details Button
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    '/delivery-request-details',
                    arguments: order.orderId,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: const Text(
                  "View Details",
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}