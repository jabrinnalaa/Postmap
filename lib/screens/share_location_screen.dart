import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class ShareLocationScreen extends StatefulWidget {
  const ShareLocationScreen({super.key});

  @override
  State<ShareLocationScreen> createState() => _ShareLocationScreenState();
}

class _ShareLocationScreenState extends State<ShareLocationScreen> {
  Position? _currentPosition;
  bool _isLoading = false;
  String? _error;
  bool _locationServiceEnabled = true; // Track if location service is ON

  // Ancient blue – deep, elegant, professional
  static const Color _ancientBlue = Color(0xFF0D1B2A);

  @override
  void initState() {
    super.initState();
    _checkAndLoadLocation();
  }

  Future<void> _checkAndLoadLocation() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _locationServiceEnabled = true;
    });

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _locationServiceEnabled = false; // Mark as disabled
        });
        // Optionally still show dialog, but UI will reflect state
        _showLocationDisabledDialog();
      }
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      setState(() {
        _isLoading = false;
        _error = "Location permission permanently denied. Please enable in settings.";
      });
      return;
    }

    if (permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always) {
      try {
        Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        if (mounted) {
          setState(() {
            _currentPosition = position;
            _isLoading = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _error = "Failed to get location: $e";
          });
        }
      }
    } else {
      setState(() {
        _isLoading = false;
        _error = "Location permission not granted.";
      });
    }
  }

  void _showLocationDisabledDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Location Disabled"),
        content: const Text("Location services are off. Please enable them to share your location."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.openLocationSettings();
              if (mounted) {
                _checkAndLoadLocation();
              }
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  String _getGoogleMapsUrl() {
    if (_currentPosition == null) return "";
    return "https://maps.google.com/?q=${_currentPosition!.latitude},${_currentPosition!.longitude}";
  }

  void _viewOnGoogleMaps() async {
    String url = _getGoogleMapsUrl();
    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url));
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open Google Maps")),
        );
      }
    }
  }

  void _shareLocation() {
    String url = _getGoogleMapsUrl();
    if (url.isNotEmpty) {
      Share.share("My current location:\n$url");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        title: const Text(
          "Share My Location",
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isLoading)
                Column(
                  children: [
                    const CircularProgressIndicator(color: _ancientBlue),
                    const SizedBox(height: 20),
                    const Text(
                      "Getting your location...",
                      style: TextStyle(color: Colors.black),
                    ),
                  ],
                )
              else if (!_locationServiceEnabled)
              //  Show "enable location" message with button
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.location_off, size: 60, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text(
                        "Please enable your location",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Location services are turned off. Turn them on to share your location.",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _ancientBlue,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          await Geolocator.openLocationSettings();
                          if (mounted) {
                            _checkAndLoadLocation();
                          }
                        },
                        child: const Text("Enable Location", style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                )
              else if (_error != null)
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.location_off, size: 60, color: Colors.red),
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _ancientBlue,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: _checkAndLoadLocation,
                          child: const Text("Retry", style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  )
                else if (_currentPosition != null)
                    Flexible(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.location_on, size: 60, color: Colors.green),
                          const SizedBox(height: 16),
                          const Text(
                            "Location found!",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "${_currentPosition!.latitude.toStringAsFixed(4)}, "
                                "${_currentPosition!.longitude.toStringAsFixed(4)}",
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.black54),
                          ),
                          const SizedBox(height: 32),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _ancientBlue,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: _viewOnGoogleMaps,
                            icon: const Icon(Icons.map, color: Colors.white),
                            label: const Text("View on Google Maps", style: TextStyle(color: Colors.white)),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _ancientBlue,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: _shareLocation,
                            icon: const Icon(Icons.share, color: Colors.white),
                            label: const Text("Share Location Link", style: TextStyle(color: Colors.white)),
                          ),
                        ],
                      ),
                    )
                  else
                    const Text("Unknown state", style: TextStyle(color: Colors.black)),
            ],
          ),
        ),
      ),
    );
  }
}

