// lib/services/service_area_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class ServiceAreaService {
  static Stream<List<String>> getServiceAreas() {
    return FirebaseFirestore.instance
        .collection('serviceAreas')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) =>
        snapshot.docs.map((doc) => doc['name'] as String).toList());
  }

  static Future<bool> isInServiceArea(String addressLine) async {
    final areas = await FirebaseFirestore.instance
        .collection('serviceAreas')
        .where('isActive', isEqualTo: true)
        .get();

    final lowerAddress = addressLine.toLowerCase();
    return areas.docs.any((doc) {
      final areaName = (doc['name'] as String).toLowerCase();
      return lowerAddress.contains(areaName);
    });
  }
}