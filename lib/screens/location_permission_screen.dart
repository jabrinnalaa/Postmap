// lib/screens/location_permission_screen.dart
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key});

  @override
  State<LocationPermissionScreen> createState() => _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> {
  bool _isLoading = false;
  String? _statusMessage;
  bool _showRetryButton = false;

  @override
  void initState() {
    super.initState();
    _checkLocationServices();
  }

  Future<void> _checkLocationServices() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() {
        _statusMessage = "Location services are disabled on your device";
        _showRetryButton = true;
      });
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    _handlePermissionState(permission);
  }

  Future<void> _requestLocationPermission() async {
    setState(() => _isLoading = true);

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showLocationServicesDialog();
      setState(() => _isLoading = false);
      return;
    }

    LocationPermission permission = await Geolocator.requestPermission();
    _handlePermissionState(permission);
  }

  void _handlePermissionState(LocationPermission permission) {
    setState(() {
      _isLoading = false;
      _showRetryButton = false;
    });

    switch (permission) {
      case LocationPermission.denied:
        setState(() {
          _statusMessage =
          "Location access denied. Enable it to find nearby couriers.";
          _showRetryButton = true;
        });
        break;
      case LocationPermission.deniedForever:
        _showAppSettingsDialog();
        break;
      case LocationPermission.whileInUse:
      case LocationPermission.always:
      // ✅ Get current location and save to user profile
        _captureAndSaveLocation();
        break;
      default:
        setState(() {
          _statusMessage = null;
          _showRetryButton = false;
        });
    }
  }

  Future<void> _captureAndSaveLocation() async {
    setState(() => _isLoading = true);

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'lastKnownLatitude': position.latitude,
          'lastKnownLongitude': position.longitude,
          'lastLocationUpdate': FieldValue.serverTimestamp(),
        });
      }

      _navigateToNextScreen();
    } catch (e) {
      print("Location capture error: $e");
      _navigateToNextScreen();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showLocationServicesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Location Services Disabled"),
        content: const Text(
          "Please enable Location Services in your device settings to use delivery features.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await openAppSettings();
              Future.delayed(const Duration(seconds: 1), _checkLocationServices);
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  void _showAppSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Location Access Required"),
        content: const Text(
          "This app needs location access to show nearby couriers and track deliveries. Please enable it in app settings.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await openAppSettings();
              Future.delayed(const Duration(seconds: 1), _checkLocationServices);
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  void _navigateToNextScreen() {
    Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
  }

  void _skipLocation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Limited Functionality"),
        content: const Text(
          "Without location access, you won't be able to:\n\n"
              "• Find nearby delivery requests\n"
              "• Track your deliveries in real-time\n"
              "• Show your location to couriers\n\n"
              "Are you sure you want to continue?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Go Back"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                FirebaseFirestore.instance.collection('users').doc(user.uid).update({
                  'lastKnownLatitude': null,
                  'lastKnownLongitude': null,
                  'lastLocationUpdate': FieldValue.serverTimestamp(),
                });
              }
              _navigateToNextScreen();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text("Continue Anyway"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.location_on, size: 80, color: Colors.deepPurple),
              const SizedBox(height: 20),
              const Text(
                "Enable Location Services",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              const Text(
                "Location access is required to find nearby couriers, track deliveries, and show your pickup location accurately.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              if (_statusMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    _statusMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ElevatedButton(
                  onPressed: _requestLocationPermission,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    "Enable Location",
                    style: TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_showRetryButton)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _requestLocationPermission,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: Colors.deepPurple),
                    ),
                    child: const Text(
                      "Try Again",
                      style: TextStyle(fontSize: 16, color: Colors.deepPurple),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _skipLocation,
                child: const Text(
                  "Skip for now",
                  style: TextStyle(fontSize: 16, color: Colors.grey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}