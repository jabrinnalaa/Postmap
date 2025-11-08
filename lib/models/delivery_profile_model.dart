// lib/models/delivery_profile_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class DeliveryProfileModel {
  final String userId;
  final String vehicleType;
  final String licenseNumber;
  final String? vehicleRegistration;
  final bool hasInsurance;
  final String? idCardFrontUrl;
  final String? idCardBackUrl;
  final String? profilePhotoUrl;
  final String? status;
  final String? rejectionReason;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  DeliveryProfileModel({
    required this.userId,
    required this.vehicleType,
    required this.licenseNumber,
    this.vehicleRegistration,
    required this.hasInsurance,
    this.idCardFrontUrl,
    this.idCardBackUrl,
    this.profilePhotoUrl,
    this.status,
    this.rejectionReason,
    required this.submittedAt,
    this.reviewedAt,
  });

  factory DeliveryProfileModel.fromJson(Map<String, dynamic> json) {
    return DeliveryProfileModel(
      userId: json['userId'] as String,
      vehicleType: json['vehicleType'] as String,
      licenseNumber: json['licenseNumber'] as String,
      vehicleRegistration: json['vehicleRegistration'] as String?,
      hasInsurance: json['hasInsurance'] as bool? ?? false,
      idCardFrontUrl: json['idCardFrontUrl'] as String?,
      idCardBackUrl: json['idCardBackUrl'] as String?,
      profilePhotoUrl: json['profilePhotoUrl'] as String?,
      status: json['status'] as String?,
      rejectionReason: json['rejectionReason'] as String?,
      submittedAt: (json['submittedAt'] as Timestamp).toDate(),
      reviewedAt: json['reviewedAt'] != null ? (json['reviewedAt'] as Timestamp).toDate() : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'vehicleType': vehicleType,
      'licenseNumber': licenseNumber,
      'vehicleRegistration': vehicleRegistration,
      'hasInsurance': hasInsurance,
      'idCardFrontUrl': idCardFrontUrl,
      'idCardBackUrl': idCardBackUrl,
      'profilePhotoUrl': profilePhotoUrl,
      'status': status,
      'rejectionReason': rejectionReason,
      'submittedAt': submittedAt,
      'reviewedAt': reviewedAt,
    };
  }
}