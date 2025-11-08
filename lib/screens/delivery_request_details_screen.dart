// lib/screens/delivery_request_details_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/order_model.dart';
import '../models/user_model.dart';
import '../models/offer_model.dart';
import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';

const String _googleApiKey = "AIzaSyBjnKHkpFrQkE5t_dOgamETgb2Y-Z5oass";

class DeliveryRequestDetailsScreen extends StatefulWidget {
  final String orderId;
  const DeliveryRequestDetailsScreen({
    super.key,
    required this.orderId,
  });

  @override
  State<DeliveryRequestDetailsScreen> createState() => _DeliveryRequestDetailsScreenState();
}

class _DeliveryRequestDetailsScreenState extends State<DeliveryRequestDetailsScreen> {
  late GoogleMapController _mapController;
  Set<Polyline> _polylines = {};
  Set<Polygon> _polygons = {};
  Set<Marker> _markers = {}; // 👈 Always show markers
  LatLng? _pickupLatLng;
  LatLng? _dropLatLng;
  bool _mapLoading = true;
  String? _realDistance;
  String? _realDuration;
  OrderModel? _order;
  UserModel? _sender;
  bool _isLoading = false;
  final TextEditingController _offerPriceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadOrderAndSender();
  }

  Future<void> _loadOrderAndSender() async {
    try {
      DocumentSnapshot orderDoc = await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .get();
      if (!orderDoc.exists) return;
      final orderData = orderDoc.data() as Map<String, dynamic>;
      setState(() {
        _order = OrderModel.fromJson(orderData);
      });
      if (_order?.senderId != null) {
        DocumentSnapshot senderDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(_order!.senderId)
            .get();
        if (senderDoc.exists) {
          setState(() {
            _sender = UserModel.fromJson(senderDoc.data() as Map<String, dynamic>);
          });
        }
      }
      if (_order?.pickupLatitude != null && _order?.pickupLongitude != null) {
        _pickupLatLng = LatLng(_order!.pickupLatitude!, _order!.pickupLongitude!);
      }
      if (_order?.dropLatitude != null && _order?.dropLongitude != null) {
        _dropLatLng = LatLng(_order!.dropLatitude!, _order!.dropLongitude!);
      }

      _setupMapElements(); // 👈 Setup markers + polygons

      if (_pickupLatLng != null && _dropLatLng != null) {
        _drawRoute();
      }
    } catch (e) {
      print("Error loading order or sender: $e");
    } finally {
      setState(() => _mapLoading = false);
    }
  }

  void _setupMapElements() {
    final polygons = <Polygon>{};
    final markers = <Marker>{};

    // Pickup
    if (_pickupLatLng != null) {
      // Always add marker
      markers.add(
        Marker(
          markerId: const MarkerId('pickup'),
          position: _pickupLatLng!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: const InfoWindow(title: 'Pickup'),
        ),
      );

      // Add polygon if exists
      if (_order?.pickupPolygonPoints != null && _order!.pickupPolygonPoints!.isNotEmpty) {
        final points = _order!.pickupPolygonPoints!
            .map((p) => LatLng(p['lat']!, p['lng']!))
            .toList();
        polygons.add(
          Polygon(
            polygonId: const PolygonId('pickup_area'),
            points: points,
            fillColor: Colors.transparent,
            strokeColor: Colors.red,
            strokeWidth: 3,
          ),
        );
      }
    }

    // Drop-off
    if (_dropLatLng != null) {
      // Always add marker
      markers.add(
        Marker(
          markerId: const MarkerId('drop'),
          position: _dropLatLng!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: const InfoWindow(title: 'Drop-off'),
        ),
      );

      // Add polygon if exists
      if (_order?.dropPolygonPoints != null && _order!.dropPolygonPoints!.isNotEmpty) {
        final points = _order!.dropPolygonPoints!
            .map((p) => LatLng(p['lat']!, p['lng']!))
            .toList();
        polygons.add(
          Polygon(
            polygonId: const PolygonId('drop_area'),
            points: points,
            fillColor: Colors.transparent,
            strokeColor: Colors.blue,
            strokeWidth: 3,
          ),
        );
      }
    }

    setState(() {
      _polygons = polygons;
      _markers = markers;
    });
  }

  Future<void> _drawRoute() async {
    if (_pickupLatLng == null || _dropLatLng == null) return;
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
            'origin=${_pickupLatLng!.latitude},${_pickupLatLng!.longitude}&'
            'destination=${_dropLatLng!.latitude},${_dropLatLng!.longitude}&'
            'mode=driving&key=$_googleApiKey',
      );
      final response = await http.get(url);
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final data = json.decode(response.body);
      if (data['status'] != 'OK') throw Exception(data['error_message'] ?? data['status']);
      final route = data['routes'][0];
      final leg = route['legs'][0];
      setState(() {
        _realDistance = leg['distance']['text'];
        _realDuration = leg['duration']['text'];
      });
      final points = _decodePolyline(route['overview_polyline']['points'] as String);
      setState(() {
        _polylines = {
          Polyline(
            polylineId: const PolylineId('route'),
            color: Colors.green,
            width: 5,
            points: points,
          ),
        };
      });
    } catch (e) {
      print("Route error: $e");
      setState(() {
        _polylines = {
          Polyline(
            polylineId: const PolylineId('route'),
            color: Colors.green.withOpacity(0.5),
            width: 3,
            points: [_pickupLatLng!, _dropLatLng!],
            patterns: [PatternItem.dash(10), PatternItem.gap(10)],
          ),
        };
        _realDistance = null;
        _realDuration = null;
      });
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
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

  Future<void> _submitOffer() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _order == null) {
      return;
    }
    String priceText = _offerPriceController.text.trim();
    if (priceText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter an offer price")),
      );
      return;
    }
    double? offerPrice = double.tryParse(priceText);
    if (offerPrice == null || offerPrice <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter a valid price")),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      final now = DateTime.now();
      final expiresAt = now.add(const Duration(minutes: 2));
      String offerId = FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .collection('offers')
          .doc()
          .id;
      final newOffer = OfferModel(
        offerId: offerId,
        orderId: widget.orderId,
        deliveryManId: user.uid,
        price: offerPrice,
        message: '',
        createdAt: now,
        expiresAt: expiresAt,
        isAccepted: false,
        isDeclined: false,
        lockedBy: null,
      );
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .collection('offers')
          .doc(offerId)
          .set(newOffer.toJson());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Offer sent! Expires in 2 minutes.")),
      );
      Navigator.pop(context);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to send offer: ${e.toString()}")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleLogout(BuildContext context) {
    FirebaseAuth.instance.signOut().then((_) {
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }).catchError((error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Logout failed: $error')));
    });
  }

  void _handleSwitchToSenderMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/role-selection',
          (route) => false,
    );
  }

  void _handleSwitchToDeliveryMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamed(context, '/delivery-mode');
  }

  Future<void> _handleShareLocation() async {
    final Uri uri = Uri(scheme: 'tel', path: '911');
    if (!await launchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not launch phone app")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("Delivery Request", style: TextStyle(color: Colors.black)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
        ),
        body: const Center(child: Text("Not logged in", style: TextStyle(color: Colors.black))),
      );
    }
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, userSnapshot) {
        String userRole = 'sender';
        String? displayName = user.displayName ?? "User";
        String? email = user.email ?? "";
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final data = userSnapshot.data!.data() as Map<String, dynamic>?;
          userRole = (data?['role'] as String?) ?? 'sender';
          displayName = data?['name'] ?? displayName;
          email = data?['email'] ?? email;
        }
        final bool isDelivery = userRole == 'delivery';
        return Scaffold(
          backgroundColor: Colors.white,
          drawer: isDelivery
              ? DeliveryDrawer(
            userName: displayName,
            userEmail: email,
            onLogout: () => _handleLogout(context),
            onSwitchToSenderMode: () => _handleSwitchToSenderMode(context),
          )
              : SenderDrawer(
            userName: displayName,
            userEmail: email,
            onLogout: () => _handleLogout(context),
            onSwitchToDeliveryMode: () => _handleSwitchToDeliveryMode(context),
          ),
          appBar: AppBar(
            title: const Text("Delivery Request", style: TextStyle(color: Colors.black)),
            leading: Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.menu, color: Colors.black),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
            elevation: 0,
          ),
          body: SafeArea(
            child: DefaultTextStyle(
              style: const TextStyle(color: Colors.black),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(
                      height: 250,
                      child: _mapLoading
                          ? const Center(child: CircularProgressIndicator())
                          : GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: _pickupLatLng ?? const LatLng(37.7749, -122.4194),
                          zoom: 12,
                        ),
                        onMapCreated: (controller) => _mapController = controller,
                        polylines: _polylines,
                        polygons: _polygons,
                        markers: _markers, // 👈 Always show markers
                        // 👇 ENABLE ALL GESTURES
                        myLocationEnabled: false,
                        compassEnabled: true,
                        mapToolbarEnabled: true,
                        rotateGesturesEnabled: true,
                        scrollGesturesEnabled: true,
                        zoomGesturesEnabled: true,
                        tiltGesturesEnabled: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border(top: BorderSide(color: Colors.grey[300]!)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Request Details",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Text("Suggested Price:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Text(
                                "\$${_order?.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Requested by:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Text(
                                _sender?.name ?? "Unknown Sender",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Pickup:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _order?.pickupAddress ?? "",
                                  style: const TextStyle(color: Colors.black),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Drop off:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _order?.dropAddress ?? "",
                                  style: const TextStyle(color: Colors.black),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Parcel Description:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _order?.notes ?? "No description",
                                  style: const TextStyle(color: Colors.black),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Time:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              Text(
                                _order?.createdAt.toLocal().toString().split(' ')[0] ?? "",
                                style: const TextStyle(color: Colors.black),
                              ),
                            ],
                          ),
                          const Divider(),
                          Row(
                            children: [
                              const Text("Distance:", style: TextStyle(color: Colors.grey)),
                              const SizedBox(width: 8),
                              if (_realDistance != null)
                                Text(_realDistance!, style: const TextStyle(color: Colors.black))
                              else
                                Text(
                                  "${_order?.estimatedDistanceKm?.toStringAsFixed(1) ?? '0.0'} km",
                                  style: const TextStyle(color: Colors.black),
                                ),
                            ],
                          ),
                          if (_realDuration != null) ...[
                            const Divider(),
                            Row(
                              children: [
                                const Text("Est. Time:", style: TextStyle(color: Colors.grey)),
                                const SizedBox(width: 8),
                                Text(_realDuration!, style: const TextStyle(color: Colors.black)),
                              ],
                            ),
                          ],
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              const Text("Your Offer:", style: TextStyle(fontSize: 18, color: Colors.black)),
                              const Spacer(),
                              SizedBox(
                                width: 100,
                                child: TextField(
                                  controller: _offerPriceController,
                                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                                  style: const TextStyle(color: Colors.black),
                                  decoration: InputDecoration(
                                    prefixText: "\$",
                                    prefixStyle: const TextStyle(color: Colors.black),
                                    border: OutlineInputBorder(
                                      borderSide: const BorderSide(color: Colors.grey),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderSide: const BorderSide(color: Colors.black),
                                    ),
                                    hintText: "Enter price",
                                    hintStyle: const TextStyle(color: Colors.grey),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(context),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    side: const BorderSide(color: Colors.black),
                                    foregroundColor: Colors.black,
                                  ),
                                  child: const Text("Back"),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isLoading ? null : _submitOffer,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.teal,
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                  ),
                                  child: _isLoading
                                      ? const CircularProgressIndicator(color: Colors.white)
                                      : const Text("Send Offer", style: TextStyle(color: Colors.white)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}