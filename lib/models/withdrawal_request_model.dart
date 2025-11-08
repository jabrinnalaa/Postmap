// lib/models/withdrawal_request_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class WithdrawalRequestModel {
  final String requestId;
  final String userId;
  final double grossAmount;
  final double platformFeeAmount;
  final double netAmount;
  final double platformFeePercent;
  final String payoutMethod;
  final Map<String, dynamic> details;
  final String status;
  final String? rejectionReason;
  final DateTime requestedAt;
  final DateTime? processedAt;

  WithdrawalRequestModel({
    required this.requestId,
    required this.userId,
    required this.grossAmount,
    required this.platformFeeAmount,
    required this.netAmount,
    required this.platformFeePercent,
    required this.payoutMethod,
    required this.details,
    required this.status,
    this.rejectionReason,
    required this.requestedAt,
    this.processedAt,
  });

  factory WithdrawalRequestModel.fromJson(Map<String, dynamic> json) {
    return WithdrawalRequestModel(
      requestId: json['requestId'] as String,
      userId: json['userId'] as String,
      grossAmount: (json['grossAmount'] as num?)?.toDouble() ?? 0.0,
      platformFeeAmount: (json['platformFeeAmount'] as num?)?.toDouble() ?? 0.0,
      netAmount: (json['netAmount'] as num?)?.toDouble() ?? 0.0,
      platformFeePercent: (json['platformFeePercent'] as num?)?.toDouble() ?? 10.0,
      payoutMethod: json['payoutMethod'] as String,
      details: Map<String, dynamic>.from(json['details'] ?? {}),
      status: json['status'] as String,
      rejectionReason: json['rejectionReason'] as String?,
      requestedAt: (json['requestedAt'] as Timestamp).toDate(),
      processedAt: json['processedAt'] != null ? (json['processedAt'] as Timestamp).toDate() : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'requestId': requestId,
      'userId': userId,
      'grossAmount': grossAmount,
      'platformFeeAmount': platformFeeAmount,
      'netAmount': netAmount,
      'platformFeePercent': platformFeePercent,
      'payoutMethod': payoutMethod,
      'details': details,
      'status': status,
      'rejectionReason': rejectionReason,
      'requestedAt': Timestamp.fromDate(requestedAt),
      'processedAt': processedAt,
    };
  }
}