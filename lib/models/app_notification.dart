// models/app_notification.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class AppNotification {
  final String id;
  final String title;
  final String body;
  final DateTime timestamp;
  final bool read;
  final Map<String, dynamic> data;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.timestamp,
    required this.read,
    required this.data,
  });

  factory AppNotification.fromJson(String id, Map<String, dynamic> json) {
    return AppNotification(
      id: id,
      title: json['title'] ?? '',
      body: json['body'] ?? '',
      timestamp: (json['timestamp'] as Timestamp).toDate(),
      read: json['read'] ?? false,
      data: Map<String, dynamic>.from(json['data'] ?? {}),
    );
  }
}