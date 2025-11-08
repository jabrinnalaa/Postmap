// lib/models/safety_topic_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class SafetyTopic {
  final String id;
  final String title;
  final String description;
  final int order;
  final bool isActive;

  SafetyTopic({
    required this.id,
    required this.title,
    required this.description,
    required this.order,
    required this.isActive,
  });

  factory SafetyTopic.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return SafetyTopic(
      id: doc.id,
      title: data['title'] ?? 'Untitled',
      description: data['description'] ?? '',
      order: (data['order'] as num?)?.toInt() ?? 999,
      isActive: data['isActive'] ?? false,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'description': description,
      'order': order,
      'isActive': isActive,
    };
  }
}