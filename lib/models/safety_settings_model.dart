// lib/models/safety_settings_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class SafetySettings {
  final String emergencyNumber;
  final String supportEmail;
  final String supportSubject;

  SafetySettings({
    required this.emergencyNumber,
    required this.supportEmail,
    required this.supportSubject,
  });

  factory SafetySettings.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return SafetySettings(
      emergencyNumber: data['emergencyNumber'] ?? '911',
      supportEmail: data['supportEmail'] ?? 'support@yourdomain.com',
      supportSubject: data['supportSubject'] ?? 'Safety Concern',
    );
  }

  factory SafetySettings.defaultSettings() {
    return SafetySettings(
      emergencyNumber: '911',
      supportEmail: 'support@yourdomain.com',
      supportSubject: 'Safety Concern',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'emergencyNumber': emergencyNumber,
      'supportEmail': supportEmail,
      'supportSubject': supportSubject,
    };
  }
}