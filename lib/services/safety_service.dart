// lib/services/safety_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/safety_settings_model.dart';
import '../models/safety_topic_model.dart';


class SafetyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<SafetyTopic>> getSafetyTopics() {
    return _firestore
        .collection('safety_content')
        .where('isActive', isEqualTo: true)
        .orderBy('order', descending: false)
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => SafetyTopic.fromFirestore(doc))
        .toList());
  }

  Stream<SafetySettings> getSafetySettings() {
    return _firestore
        .collection('app_config')
        .doc('safety_settings')
        .snapshots()
        .map((snapshot) =>
    snapshot.exists
        ? SafetySettings.fromFirestore(snapshot)
        : SafetySettings.defaultSettings());
  }

  Future<void> updateSafetyTopic(String docId, SafetyTopic topic) async {
    await _firestore.collection('safety_content').doc(docId).set(topic.toFirestore());
  }

  Future<void> createSafetyTopic(SafetyTopic topic) async {
    await _firestore.collection('safety_content').add(topic.toFirestore());
  }

  Future<void> updateSafetySettings(SafetySettings settings) async {
    await _firestore
        .collection('app_config')
        .doc('safety_settings')
        .set(settings.toFirestore());
  }
}