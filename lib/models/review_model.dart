// lib/models/review_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class ReviewModel {
  final String reviewId;
  final String orderId;
  final String reviewerId; // sender
  final String reviewedId; // delivery man
  final int rating;
  final String? comment;
  final DateTime createdAt;

  ReviewModel({
    required this.reviewId,
    required this.orderId,
    required this.reviewerId,
    required this.reviewedId,
    required this.rating,
    this.comment,
    required this.createdAt,
  });

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    return ReviewModel(
      reviewId: json['reviewId'] as String,
      orderId: json['orderId'] as String,
      reviewerId: json['reviewerId'] as String,
      reviewedId: json['reviewedId'] as String,
      rating: json['rating'] as int,
      comment: json['comment'] as String?,
      createdAt: (json['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'reviewId': reviewId,
      'orderId': orderId,
      'reviewerId': reviewerId,
      'reviewedId': reviewedId,
      'rating': rating,
      'comment': comment,
      'createdAt': createdAt,
    };
  }
}