// lib/screens/delivery_home_screen.dart
import 'dart:math' as Math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/order_model.dart';
import '../models/user_model.dart';
import '../widgets/delivery/delivery_drawer.dart';

const String _googleApiKey = "AIzaSyBjnKHkpFrQkE5t_dOgamETgb2Y-Z5oass";

class DeliveryHomeScreen extends StatefulWidget {
  const DeliveryHomeScreen({super.key});

  @override
  State<DeliveryHomeScreen> createState() => _DeliveryHomeScreenState();
}

class _DeliveryHomeScreenState extends State<DeliveryHomeScreen> {
  Position? _currentPosition;
  bool _locationLoading = true;
  final double _radiusKm = 20.0;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    if (!context.mounted) return;
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Location service is disabled.")),
          );
        }
        setState(() => _locationLoading = false);
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Location permission denied.")),
            );
          }
          setState(() => _locationLoading = false);
          return;
        }
      }
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 10));
      if (context.mounted) {
        setState(() {
          _currentPosition = position;
          _locationLoading = false;
        });
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to get location: $e")),
        );
        setState(() => _locationLoading = false);
      }
    }
  }

  bool _isOrderWithinRadius(OrderModel order) {
    if (_currentPosition == null ||
        order.pickupLatitude == null ||
        order.pickupLongitude == null) {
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

  void _refreshLocation() {
    setState(() => _locationLoading = true);
    _getCurrentLocation();
  }

  void _showFullScreenMap({
    required double pickupLat,
    required double pickupLng,
    required double dropLat,
    required double dropLng,
    required String pickupAddress,
    required String dropAddress,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => FullScreenMapWidget(
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        dropLat: dropLat,
        dropLng: dropLng,
        pickupAddress: pickupAddress,
        dropAddress: dropAddress,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text("Not logged in")));
    }
    return Scaffold(
      drawer: DeliveryDrawer(
        userName: user.displayName ?? "Delivery Partner",
        userEmail: user.email,
        onLogout: () async {
          await FirebaseAuth.instance.signOut();
          if (!context.mounted) return;
          Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
        },
        onSwitchToSenderMode: () {
          Navigator.pop(context);
          Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
        },
      ),
      appBar: AppBar(
        title: const Text("Delivery Dashboard"),
        iconTheme: const IconThemeData(color: Colors.black),
        actionsIconTheme: const IconThemeData(color: Colors.black),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshLocation,
          ),
          IconButton(
            icon: const Icon(Icons.person),
            onPressed: () => _showProfileMenu(context, user.uid),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
            builder: (context, userSnapshot) {
              if (userSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
                return const Center(child: Text("User profile not found"));
              }
              final data = userSnapshot.data!.data() as Map<String, dynamic>;
              final userData = UserModel.fromJson(data);
              return _buildHomeView(user.uid, userData);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHomeView(String userId, UserModel userData) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('delivererId', isEqualTo: userId)
          .where('status', whereIn: ['accepted', 'picked'])
          .snapshots(),
      builder: (context, activeSnapshot) {
        if (activeSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        List<OrderModel> activeOrders = [];
        if (activeSnapshot.hasData && activeSnapshot.data!.docs.isNotEmpty) {
          activeOrders = activeSnapshot.data!.docs
              .map((doc) => OrderModel.fromJson(doc.data() as Map<String, dynamic>))
              .toList();
        }
        return RefreshIndicator(
          onRefresh: () async {
            _refreshLocation();
          },
          child: ListView(
            children: [
              if (activeOrders.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Active Delivery", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: activeOrders.length > 1 ? 320 : null,
                      child: ListView.builder(
                        shrinkWrap: true,
                        physics: activeOrders.length > 1
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        itemCount: activeOrders.length,
                        itemBuilder: (context, index) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ActiveDeliveryCard(
                              order: activeOrders[index],
                              currentPosition: _currentPosition,
                              onFullScreenMap: _showFullScreenMap,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              const Text("Available Deliveries Near You", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('orders')
                    .where('status', isEqualTo: 'posted')
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Center(child: Text("No Available Delivery Near You", style: TextStyle(color: Colors.grey))),
                    );
                  }

                  // ✅ FILTER OUT EXPIRED ORDERS HERE
                  List<OrderModel> availableOrders = snapshot.data!.docs
                      .map((doc) => OrderModel.fromJson(doc.data() as Map<String, dynamic>))
                      .where((order) => order.isPostedAndNotExpired) // 👈 THIS IS THE KEY LINE
                      .where((order) => _isOrderWithinRadius(order))
                      .toList();

                  if (availableOrders.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          _locationLoading
                              ? "Fetching location..."
                              : "No orders within $_radiusKm km",
                          style: const TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: availableOrders.map((order) {
                      double distance = Geolocator.distanceBetween(
                        _currentPosition!.latitude,
                        _currentPosition!.longitude,
                        order.pickupLatitude!,
                        order.pickupLongitude!,
                      ) / 1000;
                      return GestureDetector(
                        onTap: () => Navigator.pushNamed(context, '/delivery-request-details', arguments: order.orderId),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("To: ${order.dropAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text("From: ${order.pickupAddress.split(',').first}", style: const TextStyle(color: Colors.grey)),
                              const SizedBox(height: 8),
                              Text("Price: \$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Icon(Icons.location_on, color: Colors.blue, size: 16),
                                  const SizedBox(width: 4),
                                  Text("${distance.toStringAsFixed(1)} km away", style: const TextStyle(fontSize: 12)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Earnings",
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "\$${userData.earningsBalance?.toStringAsFixed(2) ?? '0.00'}",
                      style: const TextStyle(fontSize: 20, color: Colors.blueAccent),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: SizedBox(
                        width: 200,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pushNamed(context, '/delivery-history'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blueAccent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 2,
                            shadowColor: Colors.deepPurple.withOpacity(0.2),
                          ),
                          child: const Text(
                            "View History",
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showProfileMenu(BuildContext context, String userId) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Account", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('users').doc(userId).snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const CircularProgressIndicator();
                  if (!snapshot.data!.exists) return const Text("User not found");
                  final data = snapshot.data!.data() as Map<String, dynamic>;
                  return Column(
                    children: [
                      Text("Name: ${data['name'] ?? 'N/A'}", style: const TextStyle(fontSize: 16)),
                      Text("Email: ${data['email'] ?? 'N/A'}", style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.pushNamed(context, '/delivery-profile');
                          },
                          icon: const Icon(Icons.edit),
                          label: const Text("Edit Profile"),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
                          },
                          icon: const Icon(Icons.swap_horiz),
                          label: const Text("Switch to Sender"),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.pop(context);
                            await FirebaseAuth.instance.signOut();
                            if (!context.mounted) return;
                            Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
                          },
                          icon: const Icon(Icons.logout),
                          label: const Text("Logout"),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.red),
                            foregroundColor: Colors.red,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class ActiveDeliveryCard extends StatefulWidget {
  final OrderModel order;
  final Position? currentPosition;
  final Function({
  required double pickupLat,
  required double pickupLng,
  required double dropLat,
  required double dropLng,
  required String pickupAddress,
  required String dropAddress,
  }) onFullScreenMap;

  const ActiveDeliveryCard({
    super.key,
    required this.order,
    this.currentPosition,
    required this.onFullScreenMap,
  });

  @override
  State<ActiveDeliveryCard> createState() => _ActiveDeliveryCardState();
}

class _ActiveDeliveryCardState extends State<ActiveDeliveryCard> {
  late GoogleMapController _mapController;
  Set<Polyline> _polylines = {};
  Set<Marker> _markers = {};

  @override
  void initState() {
    super.initState();
    _setupMap();
  }

  void _setupMap() {
    LatLng? pickup = widget.order.pickupLatitude != null && widget.order.pickupLongitude != null
        ? LatLng(widget.order.pickupLatitude!, widget.order.pickupLongitude!)
        : null;
    LatLng? drop = widget.order.dropLatitude != null && widget.order.dropLongitude != null
        ? LatLng(widget.order.dropLatitude!, widget.order.dropLongitude!)
        : null;
    if (pickup != null && drop != null) {
      _markers = {
        Marker(
          markerId: const MarkerId('pickup'),
          position: pickup,
          infoWindow: const InfoWindow(title: 'Pickup'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ),
        Marker(
          markerId: const MarkerId('drop'),
          position: drop,
          infoWindow: const InfoWindow(title: 'Drop-off'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      };
      _polylines = {
        Polyline(
          polylineId: const PolylineId('route'),
          points: [pickup, drop],
          color: Colors.blue,
          width: 5,
        ),
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    LatLng? pickup = widget.order.pickupLatitude != null && widget.order.pickupLongitude != null
        ? LatLng(widget.order.pickupLatitude!, widget.order.pickupLongitude!)
        : null;

    String paymentLabel;
    Color paymentColor;
    String? method = widget.order.paymentMethod?.toLowerCase();
    if (method == 'stripe' || method == 'paypal') {
      paymentLabel = "Paid";
      paymentColor = Colors.green;
    } else {
      paymentLabel = "Cash on Delivery";
      paymentColor = Colors.orange;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 180,
                child: pickup != null
                    ? GoogleMap(
                  initialCameraPosition: CameraPosition(target: pickup, zoom: 12),
                  onMapCreated: (controller) => _mapController = controller,
                  markers: _markers,
                  polylines: _polylines,
                  myLocationEnabled: false,
                  compassEnabled: false,
                  mapToolbarEnabled: false,
                  rotateGesturesEnabled: false,
                  scrollGesturesEnabled: false,
                  zoomGesturesEnabled: false,
                )
                    : const Center(child: Text("Location data missing")),
              ),
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  onPressed: () {
                    widget.onFullScreenMap(
                      pickupLat: widget.order.pickupLatitude!,
                      pickupLng: widget.order.pickupLongitude!,
                      dropLat: widget.order.dropLatitude!,
                      dropLng: widget.order.dropLongitude!,
                      pickupAddress: widget.order.pickupAddress,
                      dropAddress: widget.order.dropAddress,
                    );
                  },
                  icon: const Icon(Icons.fullscreen, color: Colors.white, size: 20),
                  style: ButtonStyle(
                    backgroundColor: MaterialStateProperty.all(Colors.black54),
                    shape: MaterialStateProperty.all(CircleBorder()),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("To: ${widget.order.dropAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                Text("From: ${widget.order.pickupAddress.split(',').first}", style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 8),
                Text("Price: \$${widget.order.finalPrice.toStringAsFixed(2)}", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                // ✅ SHOW SENDER MOBILE NUMBER IN ACTIVE CARD
                if (widget.order.senderMobileNumber != null && widget.order.senderMobileNumber!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      children: [
                        const Icon(Icons.phone, size: 16, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          widget.order.senderMobileNumber!,
                          style: const TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: paymentColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    paymentLabel,
                    style: TextStyle(
                      color: paymentColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      String status = widget.order.status;
                      if (status == 'accepted' || status == 'payment_confirmed') {
                        Navigator.pushNamed(
                          context,
                          '/pickup-code',
                          arguments: widget.order.orderId,
                        );
                      } else if (status == 'picked') {
                        Navigator.pushNamed(
                          context,
                          '/verification-code',
                          arguments: {'mode': 'delivery', 'orderId': widget.order.orderId},
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (widget.order.status == 'accepted' || widget.order.status == 'payment_confirmed')
                          ? Colors.teal
                          : Colors.blueAccent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      (widget.order.status == 'accepted' || widget.order.status == 'payment_confirmed')
                          ? "Go to Pickup"
                          : "Mark as Delivered",
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FullScreenMapWidget extends StatefulWidget {
  final double pickupLat;
  final double pickupLng;
  final double dropLat;
  final double dropLng;
  final String pickupAddress;
  final String dropAddress;

  const FullScreenMapWidget({
    super.key,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropLat,
    required this.dropLng,
    required this.pickupAddress,
    required this.dropAddress,
  });

  @override
  State<FullScreenMapWidget> createState() => _FullScreenMapWidgetState();
}

class _FullScreenMapWidgetState extends State<FullScreenMapWidget> {
  late GoogleMapController _mapController;
  Set<Polyline> _polylines = {};
  Set<Marker> _markers = {};
  bool _isLoadingRoute = false;

  @override
  void initState() {
    super.initState();
    _markers = {
      Marker(
        markerId: const MarkerId('pickup'),
        position: LatLng(widget.pickupLat, widget.pickupLng),
        infoWindow: InfoWindow(title: 'Pickup', snippet: widget.pickupAddress),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
      Marker(
        markerId: const MarkerId('drop'),
        position: LatLng(widget.dropLat, widget.dropLng),
        infoWindow: InfoWindow(title: 'Drop-off', snippet: widget.dropAddress),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
    };
    _fetchRoute();
  }

  Future<void> _fetchRoute() async {
    setState(() => _isLoadingRoute = true);
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
            'origin=${widget.pickupLat},${widget.pickupLng}&'
            'destination=${widget.dropLat},${widget.dropLng}&'
            'mode=driving&'
            'key=$_googleApiKey',
      );
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK') {
          final route = data['routes'][0];
          final polylinePoints = route['overview_polyline']['points'] as String;
          final points = _decodePolyline(polylinePoints);
          setState(() {
            _polylines = {
              Polyline(
                polylineId: const PolylineId('route'),
                points: points,
                color: Colors.blue,
                width: 6,
              ),
            };
          });
          if (points.isNotEmpty) {
            _mapController.animateCamera(
              CameraUpdate.newLatLngBounds(
                _getLatLngBounds(points),
                50.0,
              ),
            );
          }
        }
      }
    } catch (e) {
      print("Route fetch error: $e");
    } finally {
      setState(() => _isLoadingRoute = false);
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
    if (encoded.isEmpty) return [];
    List<LatLng> poly = [];
    int index = 0, len = encoded.length;
    int lat = 0, lng = 0;
    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;
      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;
      poly.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return poly;
  }

  LatLngBounds _getLatLngBounds(List<LatLng> points) {
    double minLat = points[0].latitude;
    double maxLat = points[0].latitude;
    double minLng = points[0].longitude;
    double maxLng = points[0].longitude;
    for (var point in points) {
      minLat = Math.min(minLat, point.latitude);
      maxLat = Math.max(maxLat, point.latitude);
      minLng = Math.min(minLng, point.longitude);
      maxLng = Math.max(maxLng, point.longitude);
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      child: Scaffold(
        body: Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: LatLng(widget.pickupLat, widget.pickupLng),
                zoom: 12,
              ),
              onMapCreated: (controller) => _mapController = controller,
              markers: _markers,
              polylines: _polylines,
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              zoomGesturesEnabled: true,
              scrollGesturesEnabled: true,
              tiltGesturesEnabled: false,
              rotateGesturesEnabled: false,
            ),
            if (_isLoadingRoute)
              const Positioned(
                top: 20,
                right: 20,
                child: CircularProgressIndicator(color: Colors.white),
              ),
            Positioned(
              top: 50,
              left: 20,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}