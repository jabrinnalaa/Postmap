// lib/screens/order_tracking_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/order_model.dart';
import '../services/order_service.dart';
import 'invoice_screen.dart';

const String _googleApiKey = "AIzaSyBjnKHkpFrQkE5t_dOgamETgb2Y-Z5oass";

class OrderTrackingScreen extends StatefulWidget {
  final String orderId;

  const OrderTrackingScreen({super.key, required this.orderId});

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  GoogleMapController? _mapController;
  OrderModel? _order;
  StreamSubscription<DocumentSnapshot>? _locationSubscription;
  LatLng? _pickupLocation;
  LatLng? _dropLocation;
  LatLng? _delivererLocation;
  Set<Polyline> _polylines = {};
  bool _isRouteLoading = false;
  String? _distanceText;
  String? _durationText;

  @override
  void initState() {
    super.initState();
    _loadOrderData();
  }

  @override
  void dispose() {
    _locationSubscription?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _loadOrderData() async {
    try {
      OrderModel? order = await OrderService().getOrderById(widget.orderId);
      if (order == null) {
        _showError("Order not found");
        return;
      }

      setState(() {
        _order = order;
      });

      _pickupLocation = (order.pickupLatitude != null && order.pickupLongitude != null)
          ? LatLng(order.pickupLatitude!, order.pickupLongitude!)
          : null;

      _dropLocation = (order.dropLatitude != null && order.dropLongitude != null)
          ? LatLng(order.dropLatitude!, order.dropLongitude!)
          : null;

      _delivererLocation = _pickupLocation;

      if (order.delivererId != null) {
        _listenToDelivererLocation(order.delivererId!);
      }
    } catch (e) {
      _showError("Failed to load order data");
      print("Load order error: $e");
    }
  }

  void _listenToDelivererLocation(String delivererId) {
    _locationSubscription = FirebaseFirestore.instance
        .collection('delivery_locations')
        .doc(delivererId)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
          final lat = data['latitude'] as double?;
          final lng = data['longitude'] as double?;
          if (lat != null && lng != null) {
            setState(() {
              _delivererLocation = LatLng(lat, lng);
            });
            _fetchRoute();
          }
        }
      }
    }, onError: (error) {
      print("Location stream error: $error");
    });
  }

  Future<void> _fetchRoute() async {
    if (_delivererLocation == null || _dropLocation == null) return;

    setState(() => _isRouteLoading = true);

    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
            'origin=${_delivererLocation!.latitude},${_delivererLocation!.longitude}&'
            'destination=${_dropLocation!.latitude},${_dropLocation!.longitude}&'
            'mode=driving&key=$_googleApiKey',
      );

      final response = await http.get(url);
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');

      final data = json.decode(response.body);
      if (data['status'] != 'OK') throw Exception(data['error_message'] ?? data['status']);

      final route = data['routes'][0];
      final leg = route['legs'][0];

      final distance = leg['distance']['text'] as String;
      final duration = leg['duration']['text'] as String;

      final points = _decodePolyline(route['overview_polyline']['points'] as String);

      setState(() {
        _distanceText = distance;
        _durationText = duration;
        _polylines = {
          Polyline(
            polylineId: const PolylineId('route'),
            points: points,
            color: Colors.blue,
            width: 5,
          ),
        };
        _isRouteLoading = false;
      });

    } catch (e) {
      print("Route fetch error: $e");
      setState(() {
        _distanceText = null;
        _durationText = null;
        _polylines = {};
        _isRouteLoading = false;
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

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Set<Marker> _buildMarkers() {
    Set<Marker> markers = {};

    if (_pickupLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('pickup'),
          position: _pickupLocation!,
          infoWindow: const InfoWindow(title: "Pickup Location"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ),
      );
    }

    if (_dropLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('dropoff'),
          position: _dropLocation!,
          infoWindow: const InfoWindow(title: "Drop-off Location"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );
    }

    if (_delivererLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('deliverer'),
          position: _delivererLocation!,
          infoWindow: const InfoWindow(title: "Delivery Person"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        ),
      );
    }

    return markers;
  }

  LatLng _getMapCenter() {
    if (_delivererLocation != null) return _delivererLocation!;
    if (_pickupLocation != null) return _pickupLocation!;
    return const LatLng(0, 0);
  }

  String _getStatusMessage() {
    if (_order == null) return "Loading...";

    switch (_order!.status) {
      case 'accepted':
        return "Courier assigned • Preparing for pickup";
      case 'picked':
        return "Package picked up • On the way";
      case 'delivered':
        return "Package delivered successfully";
      case 'posted':
        return "Looking for courier";
      case 'cancelled':
        return "Order cancelled";
      case 'expired':
        return "Order expired";
      default:
        return "Order in progress";
    }
  }

  Color _getStatusColor() {
    if (_order == null) return Colors.grey;

    switch (_order!.status) {
      case 'delivered':
        return Colors.green;
      case 'picked':
        return Colors.blue;
      case 'accepted':
        return Colors.blueAccent;
      case 'cancelled':
      case 'expired':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Order Tracking"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _order == null
                ? const Center(child: CircularProgressIndicator())
                : GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _getMapCenter(),
                zoom: 14,
              ),
              markers: _buildMarkers(),
              polylines: _polylines,
              onMapCreated: (controller) => _mapController = controller,
              myLocationEnabled: false,
              compassEnabled: true,
              zoomControlsEnabled: true,
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.grey, width: 1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_order?.pickupAddress != null)
                  Text(
                    "From: ${_order!.pickupAddress.split(',').first}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 8),
                if (_order?.dropAddress != null)
                  Text(
                    "To: ${_order!.dropAddress.split(',').first}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 12),
                if (_order?.status != 'delivered')
                  Row(
                    children: [
                      const Icon(Icons.access_time, size: 16, color: Colors.grey),
                      const SizedBox(width: 6),
                      Text(
                        _isRouteLoading
                            ? "Calculating route..."
                            : (_distanceText != null && _durationText != null)
                            ? "$_durationText • $_distanceText"
                            : "Real-time tracking",
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  _getStatusMessage(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _getStatusColor(),
                  ),
                ),
                if (_order?.status == 'delivered')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => InvoiceScreen(order: _order!),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text(
                          "View Invoice",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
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
  }
}