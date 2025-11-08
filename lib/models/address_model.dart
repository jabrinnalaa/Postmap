// lib/models/address_model.dart
import 'package:google_maps_flutter/google_maps_flutter.dart';

class AddressModel {
  final String id;
  final String userId;
  final String label;
  final String addressLine;
  final double latitude;
  final double longitude;
  final String shareCode;
  final List<Map<String, double>> polygonPoints; // Plain data — no LatLng

  AddressModel({
    required this.id,
    required this.userId,
    required this.label,
    required this.addressLine,
    required this.latitude,
    required this.longitude,
    required this.shareCode,
    this.polygonPoints = const [],
  });

  factory AddressModel.fromFirestore(String id, Map<String, dynamic> json) {
    final rawPoints = json['polygonPoints'] as List?;
    final points = <Map<String, double>>[];
    if (rawPoints != null) {
      for (var item in rawPoints) {
        if (item is Map<String, dynamic>) {
          final lat = (item['lat'] as num?)?.toDouble();
          final lng = (item['lng'] as num?)?.toDouble();
          if (lat != null && lng != null) {
            points.add({'lat': lat, 'lng': lng});
          }
        }
      }
    }

    return AddressModel(
      id: id,
      userId: json['userId'] as String? ?? '',
      label: json['label'] as String? ?? 'Unnamed',
      addressLine: json['addressLine'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      shareCode: json['shareCode'] as String? ?? '',
      polygonPoints: points,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'label': label,
      'addressLine': addressLine,
      'latitude': latitude,
      'longitude': longitude,
      'shareCode': shareCode,
      'polygonPoints': polygonPoints,
    };
  }

  // Helper to convert to LatLng list when needed in UI
  List<LatLng> get polygonLatLngs {
    return polygonPoints
        .map((p) => LatLng(p['lat']!, p['lng']!))
        .toList();
  }
}