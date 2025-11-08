// lib/screens/delivery_orders_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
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

class DeliveryOrdersScreen extends StatefulWidget {
  const DeliveryOrdersScreen({super.key});

  @override
  State<DeliveryOrdersScreen> createState() => _DeliveryOrdersScreenState();
}

class _DeliveryOrdersScreenState extends State<DeliveryOrdersScreen> {
  GoogleMapController? _mapController;
  Position? _currentPosition;
  List<OrderModel> _availableOrders = [];
  bool _isLoading = true;
  final double _radiusKm = 20.0;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Fluttertoast.showToast(msg: "Please enable Location Services");
      setState(() => _isLoading = false);
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        Fluttertoast.showToast(msg: "Location permission denied");
        setState(() => _isLoading = false);
        return;
      }
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        _currentPosition = position;
      });

      if (_mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(position.latitude, position.longitude),
            13,
          ),
        );
      }

      _listenToAvailableOrders();
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to get location");
      setState(() => _isLoading = false);
    }
  }

  void _listenToAvailableOrders() {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    FirebaseFirestore.instance
        .collection('orders')
        .where('status', whereIn: ['posted', 'negotiating'])
        .snapshots()
        .listen((snapshot) {
      List<OrderModel> orders = [];
      for (var doc in snapshot.docs) {
        OrderModel order = OrderModel.fromJson(doc.data());

        bool alreadyInvolved = false;
        if (doc.data().containsKey('requests')) {
          List<dynamic> requests = List.from(doc.data()['requests']);
          alreadyInvolved = requests.any((req) =>
          req['delivererId'] == user.uid ||
              req['originalDelivererId'] == user.uid);
        }

        if (!alreadyInvolved && _isOrderWithinRadius(order)) {
          orders.add(order);
        }
      }

      setState(() {
        _availableOrders = orders;
        _isLoading = false;
      });
    }, onError: (error) {
      Fluttertoast.showToast(msg: "Error loading orders");
      setState(() => _isLoading = false);
    });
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

  Future<void> _sendOffer(OrderModel order) async {
    TextEditingController priceController = TextEditingController(
      text: order.estimatedPrice?.toStringAsFixed(2) ?? '10.00',
    );
    TextEditingController messageController = TextEditingController(
      text: "I'm nearby and can deliver quickly!",
    );

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Send Offer"),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: priceController,
                decoration: const InputDecoration(labelText: "Your Price (USD)"),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: messageController,
                decoration: const InputDecoration(labelText: "Message to Sender"),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              String priceText = priceController.text.trim();
              if (priceText.isEmpty) {
                Fluttertoast.showToast(msg: "Please enter a price");
                return;
              }

              double? price = double.tryParse(priceText);
              if (price == null || price <= 0) {
                Fluttertoast.showToast(msg: "Enter a valid price");
                return;
              }

              _submitOffer(order.orderId, price, messageController.text);
              Navigator.pop(context);
            },
            child: const Text("Send Offer"),
          ),
        ],
      ),
    );
  }

  Future<void> _submitOffer(String orderId, double price, String message) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await OrderService().addOffer(orderId, user.uid, price, message);
      Fluttertoast.showToast(msg: "Offer sent successfully!");
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to send offer. Please try again.");
      print("Offer submission error: $e");
    }
  }

  Set<Marker> _buildMarkers() {
    Set<Marker> markers = {};

    if (_currentPosition != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('current_location'),
          position: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
          infoWindow: const InfoWindow(title: "You are here"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        ),
      );
    }

    for (var order in _availableOrders) {
      if (order.pickupLatitude != null && order.pickupLongitude != null) {
        markers.add(
          Marker(
            markerId: MarkerId(order.orderId),
            position: LatLng(order.pickupLatitude!, order.pickupLongitude!),
            infoWindow: InfoWindow(
              title: "Order #${order.orderId.substring(0, 6)}",
              snippet: "Est. \$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}",
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          ),
        );
      }
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Available Orders"),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadOrdersManually,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          SizedBox(
            height: 200,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _currentPosition != null
                    ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
                    : const LatLng(0, 0),
                zoom: 13,
              ),
              markers: _buildMarkers(),
              onMapCreated: (controller) {
                _mapController = controller;
                if (_currentPosition != null) {
                  controller.animateCamera(
                    CameraUpdate.newLatLngZoom(
                      LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                      13,
                    ),
                  );
                }
              },
            ),
          ),
          Expanded(
            child: _availableOrders.isEmpty
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.inbox, size: 60, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text(
                      "No orders within $_radiusKm km",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _availableOrders.length,
              itemBuilder: (context, index) {
                OrderModel order = _availableOrders[index];
                bool isExpired = isOrderExpired(order);

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Order #${order.orderId.substring(0, 8)}",
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: "From: ", style: TextStyle(fontWeight: FontWeight.bold)),
                              TextSpan(text: order.pickupAddress.split(',').first),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: "To: ", style: TextStyle(fontWeight: FontWeight.bold)),
                              TextSpan(text: order.dropAddress.split(',').first),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Est. Price: \$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}",
                          style: const TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        if (order.expiresAt != null && !isExpired)
                          OfferExpiryTimer(
                            expiresAt: order.expiresAt!,
                            onExpired: () {
                              setState(() {});
                            },
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isExpired
                                ? null
                                : () => _sendOffer(order),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isExpired ? Colors.grey : Colors.blueAccent,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: Text(
                              isExpired ? "Expired" : "Send Offer",
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _loadOrdersManually() {
    if (_currentPosition != null) {
      _listenToAvailableOrders();
    } else {
      _getCurrentLocation();
    }
  }
}