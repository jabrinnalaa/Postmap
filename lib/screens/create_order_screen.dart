// lib/screens/create_order_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import '../models/order_model.dart';
import '../models/address_model.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

const String _googleApiKey = "AIzaSyBjnKHkpFrQkE5t_dOgamETgb2Y-Z5oass";

class CreateOrderScreen extends StatefulWidget {
  const CreateOrderScreen({super.key});

  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  final TextEditingController _pickupController = TextEditingController();
  final TextEditingController _dropoffController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  double _estimatedPrice = 0.0;
  double _estimatedDistance = 0.0;
  double _estimatedDuration = 0.0;
  int _selectedExpiryMinutes = 15;
  bool _isLoading = false;

  AddressModel? _selectedPickupAddress;
  AddressModel? _selectedDropAddress;

  @override
  void dispose() {
    _pickupController.dispose();
    _dropoffController.dispose();
    _notesController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  // ===== MAP PREVIEW WIDGET (IMPROVED FOR SAFETY) =====
  Widget _buildMapPreview(AddressModel? address, {double height = 150}) {
    if (address == null) return const SizedBox.shrink();

    // Safely extract valid LatLng points from polygon data
    final points = <LatLng>[];
    if (address.polygonPoints != null) {
      for (var p in address.polygonPoints) {
        final lat = p['lat'];
        final lng = p['lng'];
        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }
    }

    final center = LatLng(address.latitude, address.longitude);

    if (points.isNotEmpty) {
      return SizedBox(
        height: height,
        child: GoogleMap(
          initialCameraPosition: CameraPosition(target: center, zoom: 16),
          polygons: {
            Polygon(
              polygonId: const PolygonId('preview_area'),
              points: points,
              fillColor: Colors.transparent,
              strokeColor: Colors.red,
              strokeWidth: 3,
            ),
          },
          myLocationEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          rotateGesturesEnabled: false,
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
        ),
      );
    } else {
      return SizedBox(
        height: height,
        child: GoogleMap(
          initialCameraPosition: CameraPosition(target: center, zoom: 16),
          markers: {
            Marker(
              markerId: const MarkerId('preview_marker'),
              position: center,
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            ),
          },
          myLocationEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          rotateGesturesEnabled: false,
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
        ),
      );
    }
  }

  Future<void> _pickFromSavedAddresses(TextEditingController controller, {bool isPickup = true}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('savedAddresses')
        .get();

    if (snapshot.docs.isEmpty) {
      Fluttertoast.showToast(msg: "No saved addresses");
      return;
    }

    final addresses = snapshot.docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      return AddressModel.fromFirestore(doc.id, data);
    }).toList();

    final selected = await showModalBottomSheet<AddressModel>(
      context: context,
      builder: (context) {
        return Container(
          height: 300,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Text("Select a saved address", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: addresses.length,
                  itemBuilder: (context, index) {
                    final addr = addresses[index];
                    return ListTile(
                      title: Text(addr.label),
                      subtitle: Text(addr.addressLine),
                      onTap: () => Navigator.pop(context, addr),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected != null) {
      controller.text = selected.addressLine;
      if (isPickup) {
        _selectedPickupAddress = selected;
      } else {
        _selectedDropAddress = selected;
      }
      _calculateEstimate();
    }
  }

  Future<void> _useCurrentLocation() async {
    try {
      setState(() => _isLoading = true);
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        final placemark = placemarks[0];
        String address = "${placemark.street}, ${placemark.locality}, ${placemark.country}";
        if (address.trim() == ", ,") {
          address = "Current Location";
        }
        _pickupController.text = address;
        _selectedPickupAddress = null; // Not a saved address → no polygon
      } else {
        _pickupController.text = "Current Location";
        _selectedPickupAddress = null;
      }
      _calculateEstimate();
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to get location");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openMapPicker(TextEditingController controller) async {
    LatLng? selectedPosition;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return FractionallySizedBox(
          heightFactor: 0.8,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12.0),
                child: Text(
                  "Tap on the map to select a location",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: GoogleMap(
                  initialCameraPosition: const CameraPosition(
                    target: LatLng(36.7783, -119.4179),
                    zoom: 10,
                  ),
                  onTap: (position) {
                    selectedPosition = position;
                    Navigator.pop(context);
                  },
                  markers: selectedPosition != null
                      ? {
                    Marker(
                      markerId: const MarkerId('selected'),
                      position: selectedPosition!,
                      infoWindow: const InfoWindow(title: "Selected Location"),
                    ),
                  }
                      : const {},
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Cancel"),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selectedPosition != null) {
      try {
        final placemarks = await placemarkFromCoordinates(
          selectedPosition!.latitude,
          selectedPosition!.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks[0];
          String address = "${p.street}, ${p.locality}, ${p.country}";
          if (address.trim() == ", ,") {
            address = "${selectedPosition!.latitude}, ${selectedPosition!.longitude}";
          }
          if (mounted) {
            controller.text = address;
            // Manually picked → no polygon
            if (_pickupController == controller) {
              _selectedPickupAddress = null;
            } else {
              _selectedDropAddress = null;
            }
            _calculateEstimate();
          }
        }
      } catch (e) {
        Fluttertoast.showToast(msg: "Failed to get address from map");
      }
    }
  }

  Future<Map<String, dynamic>> _getRealDistanceAndPrice(String pickup, String dropoff) async {
    if (pickup.isEmpty || dropoff.isEmpty) {
      return {'price': 5.0, 'distance': 3.2, 'duration': 10.0};
    }
    try {
      final encodedPickup = Uri.encodeComponent(pickup);
      final encodedDropoff = Uri.encodeComponent(dropoff);
      final url = Uri.parse(
          'https://maps.googleapis.com/maps/api/distancematrix/json?'
              'origins=$encodedPickup&'
              'destinations=$encodedDropoff&'
              'mode=driving&'
              'key=$_googleApiKey');
      final response = await http.get(url);
      if (response.statusCode != 200) {
        throw Exception("HTTP ${response.statusCode}");
      }
      final data = json.decode(response.body);
      if (data['status'] != 'OK') {
        throw Exception("Google Maps API error: ${data['status']}");
      }
      final rows = data['rows'] as List;
      final elements = rows[0]['elements'] as List;
      final element = elements[0];
      if (element['status'] != 'OK') {
        throw Exception("Element status: ${element['status']}");
      }
      final distanceMeters = element['distance']['value'] as int;
      final durationSeconds = element['duration']['value'] as int;
      final distanceKm = distanceMeters / 1000;
      final durationMins = durationSeconds / 60;
      final baseFare = 2.0;
      final perKm = 1.2;
      final perMin = 0.1;
      final price = baseFare + (perKm * distanceKm) + (perMin * durationMins);
      return {
        'price': price,
        'distance': distanceKm,
        'duration': durationMins,
      };
    } catch (e) {
      print("gMaps API error: $e");
      return {'price': 10.0, 'distance': 5.0, 'duration': 15.0};
    }
  }

  Future<void> _calculateEstimate() async {
    if (_pickupController.text.isEmpty || _dropoffController.text.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final result = await _getRealDistanceAndPrice(_pickupController.text, _dropoffController.text);
      final basePrice = (result['price'] as double).clamp(1.0, 500.0);
      if (mounted) {
        setState(() {
          _estimatedPrice = basePrice;
          _estimatedDistance = result['distance'] as double;
          _estimatedDuration = result['duration'] as double;
          final currentInput = double.tryParse(_priceController.text);
          if (_priceController.text.isEmpty || currentInput == null || currentInput == _estimatedPrice) {
            _priceController.text = basePrice.toStringAsFixed(2);
          }
        });
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to calculate price");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _generatePickupCode(String orderId) {
    int hash = orderId.hashCode;
    if (hash < 0) hash = -hash;
    return (hash % 1000000).toString().padLeft(6, '0');
  }

  LatLng _computeCentroid(List<LatLng> points) {
    if (points.isEmpty) return const LatLng(0, 0);
    double latSum = 0, lngSum = 0;
    for (var p in points) {
      latSum += p.latitude;
      lngSum += p.longitude;
    }
    return LatLng(latSum / points.length, lngSum / points.length);
  }

  Future<void> _postOrder() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      Fluttertoast.showToast(msg: "You must be logged in");
      return;
    }
    final pickup = _pickupController.text.trim();
    final dropoff = _dropoffController.text.trim();
    if (pickup.isEmpty || dropoff.isEmpty) {
      Fluttertoast.showToast(msg: "Please enter both pickup and drop-off addresses");
      return;
    }
    final priceInput = double.tryParse(_priceController.text);
    if (priceInput == null || priceInput <= 0) {
      Fluttertoast.showToast(msg: "Please enter a valid price (e.g. 10.00)");
      return;
    }
    if (priceInput > 500) {
      Fluttertoast.showToast(msg: "Price cannot exceed \$500");
      return;
    }
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      LatLng? pickupCentroid;
      List<Map<String, double>>? pickupPolygon;
      String? pickupCode;

      if (_selectedPickupAddress?.polygonPoints.isNotEmpty == true) {
        final points = _selectedPickupAddress!.polygonPoints
            .map((p) => LatLng(p['lat']!, p['lng']!))
            .toList();
        pickupCentroid = _computeCentroid(points);
        pickupPolygon = _selectedPickupAddress!.polygonPoints;
        pickupCode = _selectedPickupAddress!.shareCode;
      }

      LatLng? dropCentroid;
      List<Map<String, double>>? dropPolygon;
      String? dropCode;

      if (_selectedDropAddress?.polygonPoints.isNotEmpty == true) {
        final points = _selectedDropAddress!.polygonPoints
            .map((p) => LatLng(p['lat']!, p['lng']!))
            .toList();
        dropCentroid = _computeCentroid(points);
        dropPolygon = _selectedDropAddress!.polygonPoints;
        dropCode = _selectedDropAddress!.shareCode;
      }

      final calcResult = await _getRealDistanceAndPrice(pickup, dropoff);
      final distance = calcResult['distance'] as double;
      String orderId = const Uuid().v4();
      String pickupCodeFinal = _generatePickupCode(orderId);

      OrderModel order = OrderModel.newOrder(
        orderId: orderId,
        senderId: user.uid,
        pickupAddress: pickup,
        dropAddress: dropoff,
        estimatedDistanceKm: distance,
        estimatedPrice: priceInput,
        notes: _notesController.text.trim(),
        pickupCode: pickupCodeFinal,
        expiryMinutes: _selectedExpiryMinutes,
        pickupLatitude: pickupCentroid?.latitude ?? (await _getLatLngFromAddress(pickup))?.latitude,
        pickupLongitude: pickupCentroid?.longitude ?? (await _getLatLngFromAddress(pickup))?.longitude,
        dropLatitude: dropCentroid?.latitude ?? (await _getLatLngFromAddress(dropoff))?.latitude,
        dropLongitude: dropCentroid?.longitude ?? (await _getLatLngFromAddress(dropoff))?.longitude,
        pickupPolygonPoints: pickupPolygon,
        dropPolygonPoints: dropPolygon,
        pickupShareCode: pickupCode,
        dropShareCode: dropCode,
      );

      await FirebaseFirestore.instance.collection('orders').doc(orderId).set(order.toJson());
      Fluttertoast.showToast(msg: "Order posted! Looking for couriers...");
      if (mounted) {
        Navigator.pushNamed(context, '/looking-for-courier', arguments: orderId);
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to post order. Please try again.");
      print("Error posting order: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<LatLng?> _getLatLngFromAddress(String address) async {
    try {
      final locations = await locationFromAddress(address);
      if (locations.isNotEmpty) {
        return LatLng(locations[0].latitude, locations[0].longitude);
      }
    } catch (e) {
      print("Geocoding error: $e");
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Create Delivery Request"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Pickup Address
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Pickup Address", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _pickupController,
                            decoration: InputDecoration(
                              hintText: "Enter pickup location",
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.bookmark_border, size: 18),
                                    onPressed: () => _pickFromSavedAddresses(_pickupController, isPickup: true),
                                    tooltip: "Saved addresses",
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.map, size: 18),
                                    onPressed: () => _openMapPicker(_pickupController),
                                    tooltip: "Pick on map",
                                  ),
                                ],
                              ),
                            ),
                            onChanged: (_) => _calculateEstimate(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _useCurrentLocation,
                          icon: const Icon(Icons.gps_fixed, size: 18),
                          label: const Text("Use", style: TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                    if (_selectedPickupAddress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _buildMapPreview(_selectedPickupAddress!),
                      ),
                  ],
                ),

                const SizedBox(height: 20),

                // Drop-off Address
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Drop-off Address", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _dropoffController,
                      decoration: InputDecoration(
                        hintText: "Enter destination",
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.bookmark_border, size: 18),
                              onPressed: () => _pickFromSavedAddresses(_dropoffController, isPickup: false),
                              tooltip: "Saved addresses",
                            ),
                            IconButton(
                              icon: const Icon(Icons.map, size: 18),
                              onPressed: () => _openMapPicker(_dropoffController),
                              tooltip: "Pick on map",
                            ),
                          ],
                        ),
                      ),
                      onChanged: (_) => _calculateEstimate(),
                    ),
                    if (_selectedDropAddress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _buildMapPreview(_selectedDropAddress!),
                      ),
                  ],
                ),

                const SizedBox(height: 24),
                const Text("Order Expiry Time", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    _buildExpiryChip(10, "10 min"),
                    _buildExpiryChip(15, "15 min"),
                    _buildExpiryChip(30, "30 min"),
                  ],
                ),
                const SizedBox(height: 24),
                const Text("Delivery Price (USD)", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _priceController,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: "e.g. 12.50",
                    prefixIcon: const Icon(Icons.attach_money),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    helperText: "You can adjust the suggested price",
                  ),
                ),
                const SizedBox(height: 12),
                if (_estimatedPrice > 0)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Estimated Details", style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        "Distance: ${_estimatedDistance.toStringAsFixed(1)} km",
                        style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                      ),
                      Text(
                        "Duration: ${_estimatedDuration.toStringAsFixed(0)} mins",
                        style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                const SizedBox(height: 24),
                const Text("Parcel Details & Instructions", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _notesController,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: "E.g., Fragile, size: small box, handle with care...",
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _postOrder,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("Post Delivery Request", style: TextStyle(fontSize: 18, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpiryChip(int minutes, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _selectedExpiryMinutes == minutes,
      onSelected: (selected) {
        if (selected) {
          setState(() => _selectedExpiryMinutes = minutes);
          _calculateEstimate();
        }
      },
      selectedColor: Colors.deepPurple,
      backgroundColor: Colors.grey[200],
    );
  }
}