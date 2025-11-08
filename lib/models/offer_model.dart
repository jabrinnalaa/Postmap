import 'package:cloud_firestore/cloud_firestore.dart';

class OfferModel {
  final String offerId;
  final String orderId;
  final String deliveryManId;
  final double price;
  final String message;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool isAccepted;
  final bool isDeclined;
  final String? lockedBy;

  OfferModel({
    required this.offerId,
    required this.orderId,
    required this.deliveryManId,
    required this.price,
    required this.message,
    required this.createdAt,
    this.expiresAt,
    required this.isAccepted,
    this.isDeclined = false,
    this.lockedBy,
  });

  factory OfferModel.fromJson(Map<String, dynamic> json) {
    return OfferModel(
      offerId: json['offerId'] as String,
      orderId: json['orderId'] as String,
      deliveryManId: json['deliveryManId'] as String,
      price: (json['price'] as num).toDouble(),
      message: json['message'] as String? ?? '',
      createdAt: (json['createdAt'] as Timestamp).toDate(),
      expiresAt: json['expiresAt'] != null
          ? (json['expiresAt'] as Timestamp).toDate()
          : null,
      isAccepted: json['isAccepted'] as bool? ?? false,
      isDeclined: json['isDeclined'] as bool? ?? false,
      lockedBy: json['lockedBy'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'offerId': offerId,
      'orderId': orderId,
      'deliveryManId': deliveryManId,
      'price': price,
      'message': message,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt!) : null,
      'isAccepted': isAccepted,
      'isDeclined': isDeclined,
      'lockedBy': lockedBy,
    };
  }

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);
  bool get isActive => !isAccepted && !isDeclined && !isExpired;
}