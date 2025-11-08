// lib/screens/sender_home_screen.dart
import 'package:delivery/screens/payments_screen.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:uuid/uuid.dart';
import '../models/address_model.dart';
import '../models/order_model.dart';
import '../models/offer_model.dart';
import '../widgets/sender/order_creation_form.dart';
import '../widgets/sender/sender_drawer.dart';
import '../widgets/sender/update_offer_widget.dart';
import '../widgets/sender/offer_popup.dart';

const String _googleApiKey = "AIzaSyBjnKHkpFrQkE5t_dOgamETgb2Y-Z5oass";

enum SenderHomeState { creatingOrder, updatingOffer, offerReceived }

class SenderHomeScreen extends StatefulWidget {
  const SenderHomeScreen({super.key});

  @override
  State<SenderHomeScreen> createState() => _SenderHomeScreenState();
}

class _SenderHomeScreenState extends State<SenderHomeScreen> with WidgetsBindingObserver {
  String? _userName;
  String? _userEmail;
  String? _userPhoneNumber; // ✅ NEW: user's phone
  bool _locationPermissionGranted = false;
  late GoogleMapController _mapController;

  // Form Controllers
  final TextEditingController _pickupController = TextEditingController();
  final TextEditingController _dropoffController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _specialRequestController = TextEditingController();

  // Pricing & Map
  double _estimatedPrice = 0.0;
  double _estimatedDistance = 0.0;
  double _estimatedDuration = 0.0;
  Set<Polyline> _polylines = {};
  LatLng? _pickupLocation;
  LatLng? _dropoffLocation;

  // State Management
  SenderHomeState _currentState = SenderHomeState.creatingOrder;
  OrderModel? _currentOrder;
  OfferModel? _currentOffer;
  int _countdownSeconds = 120;
  Timer? _offerTimer;
  Timer? _expiryTimer;
  bool _isLoading = false;
  int _selectedExpiryMinutes = 15;
  StreamSubscription? _offersSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserData();
    _checkLocationPermission();
    _checkForActiveOrder();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _offerTimer?.cancel();
    _expiryTimer?.cancel();
    _offersSubscription?.cancel();
    _pickupController.dispose();
    _dropoffController.dispose();
    _priceController.dispose();
    _notesController.dispose();
    _specialRequestController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForActiveOrder();
    }
  }

  // ============== Order Validation ==============
  Future<bool> _hasActiveOrder() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final snapshot = await FirebaseFirestore.instance
        .collection('orders')
        .where('senderId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'posted')
        .get();
    for (var doc in snapshot.docs) {
      final order = OrderModel.fromJson(doc.data() as Map<String, dynamic>);
      if (order.isPostedAndNotExpired) {
        _resumeOrder(order);
        return true;
      }
    }
    return false;
  }

  Future<void> _checkForActiveOrder() async {
    await _hasActiveOrder();
  }

  void _resumeOrder(OrderModel order) {
    setState(() {
      _currentOrder = order;
      _currentState = SenderHomeState.updatingOffer;
    });
    _startExpiryTimer(order.expiresAt!);
    _listenForOffers(order.orderId);
  }

  // ============== User & Helpers ==============
  Future<void> _loadUserData() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final data = doc.data() as Map<String, dynamic>?;
      setState(() {
        _userName = data?['name'] ?? "Sender";
        _userEmail = data?['email'] ?? "";
        _userPhoneNumber = data?['phoneNumber'] as String?; // ✅ Load phone
      });
    } catch (e) {
      setState(() {
        _userName = "Sender";
        _userEmail = "";
        _userPhoneNumber = null;
      });
    }
  }

  Future<void> _checkLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    setState(() {
      _locationPermissionGranted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    });
  }

  Future<void> _shareCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Fluttertoast.showToast(msg: "Location service is disabled.");
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      Fluttertoast.showToast(msg: "Location permission denied.");
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final googleMapsUrl = 'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      if (await canLaunchUrl(Uri.parse(googleMapsUrl))) {
        await launchUrl(Uri.parse(googleMapsUrl), mode: LaunchMode.externalApplication);
      } else {
        Fluttertoast.showToast(msg: "Could not open Google Maps");
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to get location.");
    }
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
  }

  Future<void> _switchToDeliveryMode() async {
    Navigator.pop(context);
    Navigator.pushNamed(context, '/role-selection');
  }

  // ✅ NEW: Update user's phone number in Firestore
  Future<void> _updateUserPhoneNumber(String newPhone) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'phoneNumber': newPhone});
      setState(() {
        _userPhoneNumber = newPhone;
      });
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to save phone number.");
    }
  }

  // ============== Map & Address ==============
  // ... [all existing map/address methods unchanged] ...

  Future<void> _handleMapTap(LatLng position) async {
    if (_currentState != SenderHomeState.creatingOrder) return;

    await _mapController.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: position, zoom: 15),
      ),
    );

    try {
      final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      String address = "Unnamed Location";
      if (placemarks.isNotEmpty) {
        final p = placemarks[0];
        address = "${p.street ?? ''}, ${p.locality ?? ''}, ${p.country ?? ''}"
            .replaceAll(', ,', ', ')
            .trim();
        if (address.isEmpty || address == ',') address = "Unnamed Location";
      }

      if (_pickupController.text.isEmpty) {
        _pickupController.text = address;
        _pickupLocation = position;
      } else if (_dropoffController.text.isEmpty) {
        _dropoffController.text = address;
        _dropoffLocation = position;
      } else {
        Fluttertoast.showToast(msg: "Both addresses are already set.");
        return;
      }

      _calculateEstimateAndRoute();
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to get address");
    }
  }

  Future<void> _pickFromSavedAddresses(TextEditingController controller) async {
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
      if (controller == _pickupController) {
        _pickupLocation = LatLng(selected.latitude, selected.longitude);
        _mapController.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: _pickupLocation!, zoom: 15),
          ),
        );
      } else {
        _dropoffLocation = LatLng(selected.latitude, selected.longitude);
      }
      _calculateEstimateAndRoute();
    }
  }

  Future<void> _useCurrentLocation() async {
    try {
      setState(() => _isLoading = true);
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final latLng = LatLng(position.latitude, position.longitude);

      await _mapController.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: latLng, zoom: 15),
        ),
      );

      final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        final placemark = placemarks[0];
        String address = "${placemark.street ?? ''}, ${placemark.locality ?? ''}, ${placemark.country ?? ''}"
            .replaceAll(', ,', ', ')
            .trim();
        if (address.isEmpty || address == ',') address = "Current Location";
        _pickupController.text = address;
      } else {
        _pickupController.text = "Current Location";
      }
      _pickupLocation = latLng;
      _calculateEstimateAndRoute();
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
                child: Text("Tap on the map to select a location", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: GoogleMap(
                  initialCameraPosition: const CameraPosition(target: LatLng(36.7783, -119.4179), zoom: 10),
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
          String address = "${p.street ?? ''}, ${p.locality ?? ''}, ${p.country ?? ''}"
              .replaceAll(', ,', ', ')
              .trim();
          if (address.isEmpty || address == ',') {
            address = "${selectedPosition!.latitude}, ${selectedPosition!.longitude}";
          }
          if (mounted) {
            controller.text = address;
            if (controller == _pickupController) {
              _pickupLocation = selectedPosition;
              _mapController.animateCamera(
                CameraUpdate.newCameraPosition(
                  CameraPosition(target: _pickupLocation!, zoom: 15),
                ),
              );
            } else {
              _dropoffLocation = selectedPosition;
            }
            _calculateEstimateAndRoute();
          }
        }
      } catch (e) {
        Fluttertoast.showToast(msg: "Failed to get address from map");
      }
    }
  }

  Future<LatLng?> _geocodeAddress(String address) async {
    try {
      final locations = await locationFromAddress(address);
      if (locations.isNotEmpty) {
        return LatLng(locations[0].latitude, locations[0].longitude);
      }
    } catch (e) {
      print("Geocoding failed for '$address': $e");
    }
    return null;
  }

  // ============== Route & Pricing ==============
  Future<Map<String, dynamic>> _getRouteDetails(LatLng pickup, LatLng dropoff) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
            'origin=${pickup.latitude},${pickup.longitude}&'
            'destination=${dropoff.latitude},${dropoff.longitude}&'
            'mode=driving&'
            'key=$_googleApiKey',
      );
      final response = await http.get(url);
      if (response.statusCode != 200) throw Exception("HTTP ${response.statusCode}");
      final data = json.decode(response.body);
      if (data['status'] != 'OK') throw Exception("Directions API: ${data['status']}");
      final route = data['routes'][0];
      final leg = route['legs'][0];
      final distanceMeters = leg['distance']['value'] as int;
      final durationSeconds = leg['duration']['value'] as int;
      final distanceKm = distanceMeters / 1000;
      final durationMins = durationSeconds / 60;
      final baseFare = 2.0;
      final perKm = 1.2;
      final perMin = 0.1;
      final price = baseFare + (perKm * distanceKm) + (perMin * durationMins);
      final polyline = route['overview_polyline']['points'] as String;
      return {
        'price': price,
        'distance': distanceKm,
        'duration': durationMins,
        'polyline': polyline,
      };
    } catch (e) {
      print("gMaps Directions error: $e");
      double distanceMeters = Geolocator.distanceBetween(
        pickup.latitude,
        pickup.longitude,
        dropoff.latitude,
        dropoff.longitude,
      );
      double distanceKm = distanceMeters / 1000;
      double durationMins = distanceKm / 0.5;
      double price = 2.0 + (1.2 * distanceKm);
      return {
        'price': price,
        'distance': distanceKm,
        'duration': durationMins,
        'polyline': '',
      };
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

  Future<void> _calculateEstimateAndRoute() async {
    if (_pickupLocation == null && _pickupController.text.isNotEmpty) {
      _pickupLocation = await _geocodeAddress(_pickupController.text);
    }
    if (_dropoffLocation == null && _dropoffController.text.isNotEmpty) {
      _dropoffLocation = await _geocodeAddress(_dropoffController.text);
    }
    if (_pickupLocation == null || _dropoffLocation == null) {
      setState(() {
        _polylines = {};
        _estimatedPrice = 0;
        _estimatedDistance = 0;
        _estimatedDuration = 0;
      });
      _priceController.text = "";
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await _getRouteDetails(_pickupLocation!, _dropoffLocation!);
      final basePrice = (result['price'] as double).clamp(1.0, 500.0);
      final polylinePoints = result['polyline'] as String;
      Set<Polyline> newPolylines = {};
      if (polylinePoints.isNotEmpty) {
        final points = _decodePolyline(polylinePoints);
        if (points.isNotEmpty) {
          newPolylines.add(
            Polyline(
              polylineId: const PolylineId('route'),
              points: points,
              color: Colors.blue,
              width: 5,
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _estimatedPrice = basePrice;
          _estimatedDistance = result['distance'] as double;
          _estimatedDuration = result['duration'] as double;
          _polylines = newPolylines;
        });
        _priceController.text = basePrice.toStringAsFixed(2);
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to calculate route");
      print("Route calculation error: $e");
      if (mounted) {
        _priceController.text = "";
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ============== Order Management ==============
  Future<void> _postOrder(String phone) async { // ✅ Accept phone
    if (await _hasActiveOrder()) {
      Fluttertoast.showToast(msg: "You already have an active order. Please wait or cancel it.");
      return;
    }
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
      double distanceKm = _estimatedDistance;
      if (distanceKm == 0 && _pickupLocation != null && _dropoffLocation != null) {
        distanceKm = Geolocator.distanceBetween(
          _pickupLocation!.latitude,
          _pickupLocation!.longitude,
          _dropoffLocation!.latitude,
          _dropoffLocation!.longitude,
        ) / 1000;
      }
      String orderId = const Uuid().v4();
      String pickupCode = _generatePickupCode(orderId);
      OrderModel order = OrderModel.newOrder(
        orderId: orderId,
        senderId: user.uid,
        senderMobileNumber: phone, // ✅ Include phone
        pickupAddress: pickup,
        dropAddress: dropoff,
        estimatedDistanceKm: distanceKm,
        estimatedPrice: priceInput,
        notes: _notesController.text.trim(),
        pickupCode: pickupCode,
        expiryMinutes: _selectedExpiryMinutes,
        pickupLatitude: _pickupLocation?.latitude,
        pickupLongitude: _pickupLocation?.longitude,
        dropLatitude: _dropoffLocation?.latitude,
        dropLongitude: _dropoffLocation?.longitude,
      );
      await FirebaseFirestore.instance.collection('orders').doc(orderId).set(order.toJson());
      _startExpiryTimer(order.expiresAt!);
      _listenForOffers(orderId);
      setState(() {
        _currentOrder = order;
        _currentState = SenderHomeState.updatingOffer;
      });
      Fluttertoast.showToast(msg: "Order posted! Looking for couriers...");
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to post order. Please try again.");
      print("Error posting order: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startExpiryTimer(DateTime expiresAt) {
    _expiryTimer?.cancel();
    Duration duration = expiresAt.difference(DateTime.now());
    if (duration.isNegative) return;
    _expiryTimer = Timer(duration, () {
      if (mounted) {
        _resetToForm();
        Fluttertoast.showToast(msg: "Your order has expired.");
      }
    });
  }

  void _listenForOffers(String orderId) {
    _offersSubscription?.cancel();
    _offersSubscription = FirebaseFirestore.instance
        .collection('orders')
        .doc(orderId)
        .collection('offers')
        .where('isDeclined', isEqualTo: false)
        .where('isAccepted', isEqualTo: false)
        .where('lockedBy', isNull: true)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      final activeOffers = snapshot.docs
          .map((doc) => OfferModel.fromJson(doc.data() as Map<String, dynamic>))
          .where((offer) => offer.isActive)
          .toList();
      if (activeOffers.isNotEmpty && _currentState == SenderHomeState.updatingOffer) {
        _showOfferPopup(activeOffers.first);
      } else if (activeOffers.isEmpty &&
          _currentState == SenderHomeState.offerReceived &&
          _currentOffer != null &&
          !_currentOffer!.isActive) {
        setState(() {
          _currentState = SenderHomeState.updatingOffer;
        });
      }
    }, onError: (error) {
      print("Offer listener error: $error");
    });
  }

  void _showOfferPopup(OfferModel offer) {
    if (!mounted) return;
    _offerTimer?.cancel();
    setState(() {
      _currentOffer = offer;
      _currentState = SenderHomeState.offerReceived;
      _countdownSeconds = 120;
    });
    _offerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdownSeconds <= 0) {
        timer.cancel();
        _autoDeclineOffer(offer);
      } else {
        setState(() {
          _countdownSeconds--;
        });
      }
    });
  }

  Future<void> _autoDeclineOffer(OfferModel offer) async {
    try {
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(_currentOrder!.orderId)
          .collection('offers')
          .doc(offer.offerId)
          .update({'isDeclined': true});
    } catch (e) {
      print("Auto-decline error: $e");
    }
    if (mounted) {
      setState(() {
        _currentState = SenderHomeState.updatingOffer;
      });
    }
  }

  Future<void> _declineOffer() async {
    _offerTimer?.cancel();
    if (_currentOffer == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(_currentOrder!.orderId)
          .collection('offers')
          .doc(_currentOffer!.offerId)
          .update({'isDeclined': true});
      if (mounted) {
        setState(() {
          _currentState = SenderHomeState.updatingOffer;
        });
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to decline offer.");
    }
  }

  Future<void> _acceptOffer() async {
    _offerTimer?.cancel();
    if (_currentOrder == null || _currentOffer == null) return;
    final user = FirebaseAuth.instance.currentUser!;
    final newExpiry = DateTime.now().add(const Duration(minutes: 10));
    try {
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(_currentOrder!.orderId)
          .collection('offers')
          .doc(_currentOffer!.offerId)
          .update({
        'lockedBy': user.uid,
        'expiresAt': Timestamp.fromDate(newExpiry),
      });
      final result = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          builder: (context) => PaymentsScreen(
            orderId: _currentOrder!.orderId,
            amount: _currentOffer!.price,
          ),
        ),
      );
      if (result == null) {
        await FirebaseFirestore.instance
            .collection('orders')
            .doc(_currentOrder!.orderId)
            .collection('offers')
            .doc(_currentOffer!.offerId)
            .update({
          'lockedBy': FieldValue.delete(),
        });
        return;
      }
      final String paymentMethod = result['paymentMethod'] as String;
      final String pickupCode = result['pickupCode'] as String;
      final double deliveryManEarnings = (paymentMethod == 'cash') ? 0.0 : _currentOffer!.price;
      final batch = FirebaseFirestore.instance.batch();
      final orderRef = FirebaseFirestore.instance.collection('orders').doc(_currentOrder!.orderId);
      final offerRef = orderRef.collection('offers').doc(_currentOffer!.offerId);
      batch.update(offerRef, {
        'isAccepted': true,
        'lockedBy': FieldValue.delete(),
      });
      batch.update(orderRef, {
        'status': 'accepted',
        'delivererId': _currentOffer!.deliveryManId,
        'finalPrice': _currentOffer!.price,
        'deliveryManEarnings': deliveryManEarnings,
        'acceptedAt': Timestamp.now(),
        'paymentMethod': paymentMethod,
        'paymentStatus': 'confirmed',
        'pickupCode': pickupCode,
        'senderMobileNumber': _userPhoneNumber,
      });
      await batch.commit();
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/order-confirmed',
            (route) => false,
        arguments: {
          'orderId': _currentOrder!.orderId,
          'pickupCode': pickupCode,
          'paymentMethod': paymentMethod,
        },
      );
    } catch (e) {
      try {
        await FirebaseFirestore.instance
            .collection('orders')
            .doc(_currentOrder!.orderId)
            .collection('offers')
            .doc(_currentOffer!.offerId)
            .update({
          'lockedBy': FieldValue.delete(),
        });
      } catch (_) {}
      Fluttertoast.showToast(msg: "Failed to accept offer.");
      print("Accept offer error: $e");
    }
  }

  Future<void> _updateOffer(double adjustment) async {
    if (_currentOrder == null || _isLoading) return;
    setState(() => _isLoading = true);
    final newPrice = (_currentOrder!.estimatedPrice! + adjustment).clamp(1.0, 500.0) as double;
    try {
      await FirebaseFirestore.instance.collection('orders').doc(_currentOrder!.orderId).delete();
      final user = FirebaseAuth.instance.currentUser!;
      String newOrderId = const Uuid().v4();
      String newPickupCode = _generatePickupCode(newOrderId);
      OrderModel newOrder = OrderModel.newOrder(
        orderId: newOrderId,
        senderId: user.uid,
        senderMobileNumber: _userPhoneNumber, // ✅ Preserve phone
        pickupAddress: _currentOrder!.pickupAddress,
        dropAddress: _currentOrder!.dropAddress,
        estimatedDistanceKm: _currentOrder!.estimatedDistanceKm,
        estimatedPrice: newPrice,
        notes: _currentOrder!.notes ?? "",
        pickupCode: newPickupCode,
        expiryMinutes: _selectedExpiryMinutes,
        pickupLatitude: _pickupLocation?.latitude,
        pickupLongitude: _pickupLocation?.longitude,
        dropLatitude: _dropoffLocation?.latitude,
        dropLongitude: _dropoffLocation?.longitude,
      );
      await FirebaseFirestore.instance.collection('orders').doc(newOrderId).set(newOrder.toJson());
      _expiryTimer?.cancel();
      _offerTimer?.cancel();
      _startExpiryTimer(newOrder.expiresAt!);
      _listenForOffers(newOrderId);
      setState(() {
        _currentOrder = newOrder;
        _currentState = SenderHomeState.updatingOffer;
      });
      Fluttertoast.showToast(msg: "Offer updated!");
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to update offer");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetToForm() {
    _offerTimer?.cancel();
    _expiryTimer?.cancel();
    _currentOrder = null;
    _currentOffer = null;
    _polylines = {};
    _pickupLocation = null;
    _dropoffLocation = null;
    _pickupController.clear();
    _dropoffController.clear();
    _priceController.clear();
    _notesController.clear();
    _specialRequestController.clear();
    _estimatedPrice = 0;
    _estimatedDistance = 0;
    _estimatedDuration = 0;
    setState(() {
      _currentState = SenderHomeState.creatingOrder;
    });
  }

  String _generatePickupCode(String orderId) {
    int hash = orderId.hashCode;
    if (hash < 0) hash = -hash;
    return (hash % 1000000).toString().padLeft(6, '0');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Fast & Fair"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        actions: [
          IconButton(
            icon: const Icon(Icons.security),
            onPressed: () => Navigator.pushNamed(context, '/safety'),
          ),
        ],
      ),
      drawer: SenderDrawer(
        userName: _userName,
        userEmail: _userEmail,
        onLogout: _logout,
        onSwitchToDeliveryMode: _switchToDeliveryMode,
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 250,
              child: GoogleMap(
                initialCameraPosition: const CameraPosition(target: LatLng(36.7783, -119.4179), zoom: 10),
                onMapCreated: (controller) => _mapController = controller,
                myLocationEnabled: _locationPermissionGranted,
                myLocationButtonEnabled: false,
                compassEnabled: true,
                onTap: _handleMapTap,
                polylines: _polylines,
                markers: {
                  if (_pickupLocation != null)
                    Marker(
                      markerId: const MarkerId('pickup'),
                      position: _pickupLocation!,
                      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
                    ),
                  if (_dropoffLocation != null)
                    Marker(
                      markerId: const MarkerId('dropoff'),
                      position: _dropoffLocation!,
                      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                    ),
                },
              ),
            ),
            Expanded(
              child: _currentState == SenderHomeState.creatingOrder
                  ? OrderCreationForm(
                pickupController: _pickupController,
                dropoffController: _dropoffController,
                priceController: _priceController,
                notesController: _notesController,
                specialRequestController: _specialRequestController,
                estimatedPrice: _estimatedPrice,
                estimatedDistance: _estimatedDistance,
                estimatedDuration: _estimatedDuration,
                isLoading: _isLoading,
                onUseCurrentLocation: _useCurrentLocation,
                onPickFromSaved: _pickFromSavedAddresses,
                onOpenMapPicker: _openMapPicker,
                onCalculateEstimate: _calculateEstimateAndRoute,
                onPostOrder: _postOrder, // ✅ Now accepts phone
                selectedExpiryMinutes: _selectedExpiryMinutes,
                onExpiryChanged: (int? value) {
                  if (value != null) {
                    setState(() {
                      _selectedExpiryMinutes = value;
                    });
                  }
                },
                initialUserPhone: _userPhoneNumber, // ✅ Pass current phone
                onUpdateUserPhone: _updateUserPhoneNumber, // ✅ Allow update
              )
                  : _currentState == SenderHomeState.updatingOffer
                  ? UpdateOfferWidget(
                currentOrder: _currentOrder!,
                onUpdateOffer: (newPrice) async {
                  final currentPrice = _currentOrder?.estimatedPrice ?? 0.0;
                  final adjustment = newPrice - currentPrice;
                  await _updateOffer(adjustment);
                },
                expiresAt: _currentOrder!.expiresAt!,
              )
                  : OfferPopup(
                offer: _currentOffer!,
                currentOrder: _currentOrder!,
                countdownSeconds: _countdownSeconds,
                onAccept: _acceptOffer,
                onDecline: _declineOffer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}