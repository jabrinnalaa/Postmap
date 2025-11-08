// lib/screens/create_address_screen.dart
import 'dart:math' as math;
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:share_plus/share_plus.dart';

class CreateAddressScreen extends StatefulWidget {
  const CreateAddressScreen({super.key});

  @override
  State<CreateAddressScreen> createState() => _CreateAddressScreenState();
}

enum ScreenState { search, marking }

class _CreateAddressScreenState extends State<CreateAddressScreen> {
  ScreenState _screenState = ScreenState.search;
  final TextEditingController _searchController = TextEditingController();

  // === Marking State ===
  late GoogleMapController _mapController;
  List<LatLng> _polygonPoints = [];
  String _label = "";
  bool _isLoading = false;
  String? _shareCode;
  CameraPosition? _currentCameraPosition;
  final LatLng _initialPosition = const LatLng(36.7783, -119.4179); // California default
  static const int _maxPoints = 50;

  final user = FirebaseAuth.instance.currentUser!;

  // === Search Result State ===
  List<LatLng> _searchResultPoints = [];
  String? _searchResultLabel;
  bool _isSearching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ===== MARKING MODE METHODS =====
  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};
    for (int i = 0; i < _polygonPoints.length; i++) {
      markers.add(
        Marker(
          markerId: MarkerId('point_$i'),
          position: _polygonPoints[i],
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        ),
      );
    }
    return markers;
  }

  String _generateShareCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(8, (index) => chars[Random().nextInt(chars.length)]).join();
  }

  Future<String> _generateUniqueShareCode() async {
    String code;
    QuerySnapshot querySnapshot;
    do {
      code = _generateShareCode();
      querySnapshot = await FirebaseFirestore.instance
          .collection('globalAddresses')
          .where('shareCode', isEqualTo: code)
          .limit(1)
          .get();
    } while (querySnapshot.docs.isNotEmpty);
    return code;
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

  void _onMapTap(LatLng position) {
    if (_polygonPoints.length >= _maxPoints) return;
    setState(() {
      _polygonPoints.add(position);
    });
    if (_polygonPoints.length == 3) {
      _fitPolygonToBounds();
    }
  }

  void _fitPolygonToBounds() {
    if (_polygonPoints.length < 2) return;
    try {
      double minLat = _polygonPoints.map((p) => p.latitude).reduce(math.min);
      double maxLat = _polygonPoints.map((p) => p.latitude).reduce(math.max);
      double minLng = _polygonPoints.map((p) => p.longitude).reduce(math.min);
      double maxLng = _polygonPoints.map((p) => p.longitude).reduce(math.max);

      final southWest = LatLng(minLat, minLng);
      final northEast = LatLng(maxLat, maxLng);
      final bounds = LatLngBounds(southwest: southWest, northeast: northEast);

      _mapController.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 50.0),
      );
    } catch (e) {
      // Ignore
    }
  }

  void _clearPolygon() {
    setState(() {
      _polygonPoints.clear();
      _label = "";
    });
  }

  void _undoLastPoint() {
    if (_polygonPoints.isNotEmpty) {
      setState(() {
        _polygonPoints.removeLast();
      });
    }
  }

  Future<void> _saveNewAddress() async {
    if (_polygonPoints.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Mark at least 3 points")),
      );
      return;
    }
    if (_label.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Enter area name")),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final centroid = _computeCentroid(_polygonPoints);
      String addressLine = "Unnamed Area";

      try {
        final placemarks = await placemarkFromCoordinates(centroid.latitude, centroid.longitude);
        if (placemarks.isNotEmpty) {
          final p = placemarks[0];
          addressLine = [
            p.street,
            p.locality,
            p.administrativeArea,
            p.postalCode,
            p.country ?? "USA"
          ].where((e) => e != null && e!.isNotEmpty).join(", ");
        }
      } catch (e) {}

      final shareCode = await _generateUniqueShareCode();
      final List<Map<String, double>> polygonData = _polygonPoints
          .map((p) => {'lat': p.latitude, 'lng': p.longitude})
          .toList();

      // Private save
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedAddresses')
          .add({
        'userId': user.uid,
        'label': _label.trim(),
        'addressLine': addressLine,
        'latitude': centroid.latitude,
        'longitude': centroid.longitude,
        'shareCode': shareCode,
        'polygonPoints': polygonData,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Public save
      await FirebaseFirestore.instance
          .collection('globalAddresses')
          .doc(shareCode)
          .set({
        'shareCode': shareCode,
        'latitude': centroid.latitude,
        'longitude': centroid.longitude,
        'polygonPoints': polygonData,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        setState(() {
          _shareCode = shareCode;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to save")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _closeSuccess() {
    setState(() {
      _screenState = ScreenState.search;
      _polygonPoints = [];
      _label = "";
      _shareCode = null;
      _searchResultPoints = [];
      _searchResultLabel = null;
    });
  }

  void _shareLocationCode() {
    if (_shareCode != null) {
      Share.share('Global Code: $_shareCode\nUse this in MyApp to find the exact marked area!');
    }
  }

  // ===== SEARCH MODE METHODS =====
  bool _isValidGlobalCode(String input) {
    final trimmed = input.trim();
    if (trimmed.length != 8) return false;
    final pattern = RegExp(r'^[A-Z0-9]{8}$');
    return pattern.hasMatch(trimmed);
  }

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      _showError("Enter code, name, or place");
      return;
    }

    setState(() {
      _isSearching = true;
      _searchResultPoints = [];
      _searchResultLabel = null;
    });

    try {
      // 1. Global Code
      if (_isValidGlobalCode(query)) {
        await _searchByGlobalCode(query);
        return;
      }

      // 2. Your Area Name (private)
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        try {
          await _searchByName(query, currentUser.uid);
          return;
        } catch (e) {
          // Not found → try general place
        }
      }

      // 3. General Place Name (e.g., "Tanta, Egypt")
      await _searchByPlaceName(query);

    } catch (e) {
      _showError("Location not found");
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  Future<void> _searchByGlobalCode(String code) async {
    final doc = await FirebaseFirestore.instance
        .collection('globalAddresses')
        .doc(code)
        .get();

    if (!doc.exists) throw Exception("Code not found");

    final data = doc.data()!;
    final rawPoints = data['polygonPoints'] as List?;
    if (rawPoints == null || rawPoints.isEmpty) throw Exception("Invalid area");

    final points = <LatLng>[];
    for (var item in rawPoints) {
      if (item is Map<String, dynamic>) {
        final lat = (item['lat'] as num?)?.toDouble();
        final lng = (item['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }
    }

    double latSum = 0, lngSum = 0;
    for (var p in points) {
      latSum += p.latitude;
      lngSum += p.longitude;
    }
    final centroid = LatLng(latSum / points.length, lngSum / points.length);

    if (mounted) {
      _mapController.animateCamera(
        CameraUpdate.newLatLngZoom(centroid, 20), // 🔍 Zoom 16 for areas
      );
      setState(() {
        _searchResultPoints = points;
        _searchResultLabel = null;
      });
    }
  }

  Future<void> _searchByName(String name, String userId) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('savedAddresses')
        .where('label', isGreaterThanOrEqualTo: name.toLowerCase())
        .where('label', isLessThanOrEqualTo: '${name.toLowerCase()}\uf8ff')
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) {
      final exact = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('savedAddresses')
          .where('label', isEqualTo: name)
          .limit(1)
          .get();
      if (exact.docs.isEmpty) throw Exception("Name not found");
      _processSearchResult(exact.docs[0].data());
    } else {
      _processSearchResult(snapshot.docs[0].data());
    }
  }

  void _processSearchResult(Map<String, dynamic> data) {
    final rawPoints = data['polygonPoints'] as List?;
    if (rawPoints == null || rawPoints.isEmpty) throw Exception("Invalid area");

    final points = <LatLng>[];
    for (var item in rawPoints) {
      if (item is Map<String, dynamic>) {
        final lat = (item['lat'] as num?)?.toDouble();
        final lng = (item['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }
    }

    final centroid = LatLng(
      (data['latitude'] as num?)?.toDouble() ?? 0.0,
      (data['longitude'] as num?)?.toDouble() ?? 0.0,
    );

    if (mounted) {
      _mapController.animateCamera(
        CameraUpdate.newLatLngZoom(centroid, 20),
      );
      setState(() {
        _searchResultPoints = points;
        _searchResultLabel = data['label'] as String? ?? 'Unnamed';
      });
    }
  }

  Future<void> _searchByPlaceName(String placeName) async {
    try {
      final locations = await locationFromAddress(placeName);
      if (locations.isEmpty) throw Exception("No location found");

      final location = locations[0];
      final position = LatLng(location.latitude, location.longitude);

      if (mounted) {
        _mapController.animateCamera(
          CameraUpdate.newLatLngZoom(position, 14),
        );
        // No polygon, no label — just move map
      }
    } catch (e) {
      throw Exception("Place not found");
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // ===== BUILD =====
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        title: const Text("Addresses", style: TextStyle(color: Colors.black)),
        elevation: 0,
      ),
      body: _screenState == ScreenState.search
          ? _buildSearchMode()
          : _buildMarkingMode(),
    );
  }

  Widget _buildSearchMode() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: "Global code, your area name, or any place (e.g. Tanta)",
              hintStyle: const TextStyle(color: Colors.grey),
              filled: true,
              fillColor: Colors.grey[100],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.search, color: Colors.grey),
                onPressed: _searchAddress,
              ),
            ),
            style: const TextStyle(color: Colors.black),
            onSubmitted: (_) => _searchAddress(),
          ),
        ),
        if (_isSearching) const LinearProgressIndicator(),
        Expanded(
          child: GoogleMap(
            initialCameraPosition:
            _currentCameraPosition ?? CameraPosition(target: _initialPosition, zoom: 6),
            onMapCreated: (controller) => _mapController = controller,
            onCameraMove: (position) => _currentCameraPosition = position,
            polygons: _searchResultPoints.isNotEmpty
                ? {
              Polygon(
                polygonId: const PolygonId('search_result'),
                points: _searchResultPoints,
                fillColor: Colors.transparent,
                strokeColor: Colors.red,
                strokeWidth: 3,
              ),
            }
                : {},
          ),
        ),
        if (_searchResultLabel != null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            color: Colors.black12,
            child: Text(
              _searchResultLabel!,
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => setState(() => _screenState = ScreenState.marking),
              icon: const Icon(Icons.edit_location),
              label: const Text("Mark New Area"),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMarkingMode() {
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition:
          _currentCameraPosition ?? CameraPosition(target: _initialPosition, zoom: 6),
          onMapCreated: (controller) => _mapController = controller,
          onCameraMove: (position) => _currentCameraPosition = position,
          onTap: _onMapTap,
          markers: _buildMarkers(),
          polygons: _polygonPoints.length >= 3
              ? {
            Polygon(
              polygonId: const PolygonId('user_area'),
              points: _polygonPoints,
              fillColor: Colors.transparent,
              strokeColor: Colors.red,
              strokeWidth: 3,
            ),
          }
              : {},
        ),
        if (_polygonPoints.isEmpty)
          Positioned(
            top: 100,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  "📍 Tap to mark area points",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    shadows: [
                      Shadow(blurRadius: 6, color: Colors.black54, offset: Offset(0, 2))
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_polygonPoints.isNotEmpty)
          Positioned(
            top: 60,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Points: ${_polygonPoints.length}/$_maxPoints",
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.undo, color: Colors.white, size: 20),
                        onPressed: _undoLastPoint,
                        splashRadius: 20,
                      ),
                      IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white, size: 20),
                        onPressed: _clearPolygon,
                        splashRadius: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_isLoading)
          Positioned.fill(
            child: Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator(color: Colors.white)),
            ),
          ),
        if (_polygonPoints.isNotEmpty)
          Positioned(
            bottom: 20,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black12)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      labelText: "Area Name",
                      labelStyle: const TextStyle(color: Colors.black87),
                      filled: true,
                      fillColor: Colors.grey[50],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Colors.blueAccent, width: 2),
                      ),
                    ),
                    style: const TextStyle(color: Colors.black),
                    onChanged: (value) => _label = value,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black,
                            side: const BorderSide(color: Colors.grey),
                          ),
                          onPressed: () => setState(() => _screenState = ScreenState.search),
                          child: const Text("Cancel"),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blueAccent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _saveNewAddress,
                          child: const Text("Save Area"),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_shareCode != null)
          Positioned.fill(
            child: Container(
              color: Colors.black54,
              child: Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "Area Saved!",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "Global Code: $_shareCode",
                        style: const TextStyle(
                          fontSize: 16,
                          fontFamily: 'Monospace',
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.black,
                                side: const BorderSide(color: Colors.grey),
                              ),
                              onPressed: _closeSuccess,
                              child: const Text("Close"),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blueAccent,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _shareLocationCode,
                              icon: const Icon(Icons.share, size: 18, color: Colors.white),
                              label: const Text("Share"),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}