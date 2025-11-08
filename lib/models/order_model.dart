// lib/models/order_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class OrderModel {
  final String orderId;
  final String senderId;
  final String? senderMobileNumber; // ✅ NEW FIELD
  final String? delivererId;
  final String pickupAddress;
  final String dropAddress;
  final double? estimatedDistanceKm;
  final double? estimatedPrice;
  final double finalPrice;
  final double deliveryManEarnings;
  final String status;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final String? qrCode;
  final String? pickedByDeviceId;
  final String? deliveredByDeviceId;
  final String? notes;
  final String pickupCode;
  final String? deliveryCode;

  // PAYMENT FIELDS
  final String? paymentMethod;
  final String? paymentStatus;
  final String? paymentIntentId;
  final String? paypalOrderId;

  // LOCATION COORDINATES (centroid)
  final double? pickupLatitude;
  final double? pickupLongitude;
  final double? dropLatitude;
  final double? dropLongitude;

  // MARKED AREA DATA
  final List<Map<String, double>>? pickupPolygonPoints;
  final List<Map<String, double>>? dropPolygonPoints;
  final String? pickupShareCode;
  final String? dropShareCode;

  // TIMESTAMPS
  final DateTime? acceptedAt;
  final DateTime? pickedAt;
  final DateTime? deliveredAt;

  OrderModel({
    required this.orderId,
    required this.senderId,
    this.senderMobileNumber, // ✅
    this.delivererId,
    required this.pickupAddress,
    required this.dropAddress,
    this.estimatedDistanceKm,
    this.estimatedPrice,
    required this.finalPrice,
    required this.deliveryManEarnings,
    required this.status,
    required this.createdAt,
    this.expiresAt,
    this.qrCode,
    this.pickedByDeviceId,
    this.deliveredByDeviceId,
    this.notes,
    required this.pickupCode,
    this.deliveryCode,
    this.paymentMethod,
    this.paymentStatus,
    this.paymentIntentId,
    this.paypalOrderId,
    this.pickupLatitude,
    this.pickupLongitude,
    this.dropLatitude,
    this.dropLongitude,
    this.pickupPolygonPoints,
    this.dropPolygonPoints,
    this.pickupShareCode,
    this.dropShareCode,
    this.acceptedAt,
    this.pickedAt,
    this.deliveredAt,
  });

  factory OrderModel.newOrder({
    required String orderId,
    required String senderId,
    String? senderMobileNumber, // ✅
    required String pickupAddress,
    required String dropAddress,
    double? estimatedDistanceKm,
    double? estimatedPrice,
    double? deliveryManEarnings,
    String? notes,
    required String pickupCode,
    String? deliveryCode,
    double? pickupLatitude,
    double? pickupLongitude,
    double? dropLatitude,
    double? dropLongitude,
    List<Map<String, double>>? pickupPolygonPoints,
    List<Map<String, double>>? dropPolygonPoints,
    String? pickupShareCode,
    String? dropShareCode,
    String? senderMobileNumberFromContext, // Optional helper
    required int expiryMinutes,
  }) {
    return OrderModel(
      orderId: orderId,
      senderId: senderId,
      senderMobileNumber: senderMobileNumber ?? senderMobileNumberFromContext, // ✅
      pickupAddress: pickupAddress,
      dropAddress: dropAddress,
      estimatedDistanceKm: estimatedDistanceKm,
      estimatedPrice: estimatedPrice,
      finalPrice: 0.0,
      deliveryManEarnings: deliveryManEarnings ?? 0.0,
      status: 'posted',
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(Duration(minutes: expiryMinutes)),
      qrCode: null,
      pickedByDeviceId: null,
      deliveredByDeviceId: null,
      notes: notes,
      pickupCode: pickupCode,
      deliveryCode: deliveryCode,
      paymentMethod: null,
      paymentStatus: null,
      paymentIntentId: null,
      paypalOrderId: null,
      pickupLatitude: pickupLatitude,
      pickupLongitude: pickupLongitude,
      dropLatitude: dropLatitude,
      dropLongitude: dropLongitude,
      pickupPolygonPoints: pickupPolygonPoints,
      dropPolygonPoints: dropPolygonPoints,
      pickupShareCode: pickupShareCode,
      dropShareCode: dropShareCode,
      acceptedAt: null,
      pickedAt: null,
      deliveredAt: null,
    );
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final finalPrice = (json['finalPrice'] as num?)?.toDouble() ?? 0.0;
    return OrderModel(
      orderId: json['orderId'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      senderMobileNumber: json['senderMobileNumber'] as String?, // ✅
      delivererId: json['delivererId'] as String?,
      pickupAddress: json['pickupAddress'] as String? ?? '',
      dropAddress: json['dropAddress'] as String? ?? '',
      estimatedDistanceKm: (json['estimatedDistanceKm'] as num?)?.toDouble(),
      estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble(),
      finalPrice: finalPrice,
      deliveryManEarnings: (json['deliveryManEarnings'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String? ?? 'posted',
      createdAt: (json['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      expiresAt: json['expiresAt'] != null ? (json['expiresAt'] as Timestamp).toDate() : null,
      qrCode: json['qrCode'] as String?,
      pickedByDeviceId: json['pickedByDeviceId'] as String?,
      deliveredByDeviceId: json['deliveredByDeviceId'] as String?,
      notes: json['notes'] as String?,
      pickupCode: json['pickupCode'] as String? ?? _generateFallbackCode(json['orderId'] as String? ?? ''),
      deliveryCode: json['deliveryCode'] as String?,
      paymentMethod: json['paymentMethod'] as String?,
      paymentStatus: json['paymentStatus'] as String?,
      paymentIntentId: json['paymentIntentId'] as String?,
      paypalOrderId: json['paypalOrderId'] as String?,
      pickupLatitude: (json['pickupLatitude'] as num?)?.toDouble(),
      pickupLongitude: (json['pickupLongitude'] as num?)?.toDouble(),
      dropLatitude: (json['dropLatitude'] as num?)?.toDouble(),
      dropLongitude: (json['dropLongitude'] as num?)?.toDouble(),
      pickupPolygonPoints: (json['pickupPolygonPoints'] as List?)
          ?.map((e) => Map<String, double>.from(e as Map))
          .toList(),
      dropPolygonPoints: (json['dropPolygonPoints'] as List?)
          ?.map((e) => Map<String, double>.from(e as Map))
          .toList(),
      pickupShareCode: json['pickupShareCode'] as String?,
      dropShareCode: json['dropShareCode'] as String?,
      acceptedAt: json['acceptedAt'] != null ? (json['acceptedAt'] as Timestamp).toDate() : null,
      pickedAt: json['pickedAt'] != null ? (json['pickedAt'] as Timestamp).toDate() : null,
      deliveredAt: json['deliveredAt'] != null ? (json['deliveredAt'] as Timestamp).toDate() : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'orderId': orderId,
      'senderId': senderId,
      'senderMobileNumber': senderMobileNumber, // ✅
      'delivererId': delivererId,
      'pickupAddress': pickupAddress,
      'dropAddress': dropAddress,
      'estimatedDistanceKm': estimatedDistanceKm,
      'estimatedPrice': estimatedPrice,
      'finalPrice': finalPrice,
      'deliveryManEarnings': deliveryManEarnings,
      'status': status,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt!) : null,
      'qrCode': qrCode,
      'pickedByDeviceId': pickedByDeviceId,
      'deliveredByDeviceId': deliveredByDeviceId,
      'notes': notes,
      'pickupCode': pickupCode,
      'deliveryCode': deliveryCode,
      'paymentMethod': paymentMethod,
      'paymentStatus': paymentStatus,
      'paymentIntentId': paymentIntentId,
      'paypalOrderId': paypalOrderId,
      'pickupLatitude': pickupLatitude,
      'pickupLongitude': pickupLongitude,
      'dropLatitude': dropLatitude,
      'dropLongitude': dropLongitude,
      'pickupPolygonPoints': pickupPolygonPoints,
      'dropPolygonPoints': dropPolygonPoints,
      'pickupShareCode': pickupShareCode,
      'dropShareCode': dropShareCode,
      'acceptedAt': acceptedAt != null ? Timestamp.fromDate(acceptedAt!) : null,
      'pickedAt': pickedAt != null ? Timestamp.fromDate(pickedAt!) : null,
      'deliveredAt': deliveredAt != null ? Timestamp.fromDate(deliveredAt!) : null,
    };
  }

  static String _generateFallbackCode(String orderId) {
    int hash = orderId.hashCode;
    if (hash < 0) hash = -hash;
    return (hash % 1000000).toString().padLeft(6, '0');
  }

  bool isValidPickupCode(String input) => input == pickupCode;

  bool get isPostedAndNotExpired {
    if (status != 'posted') return false;
    if (expiresAt == null) return true;
    return DateTime.now().isBefore(expiresAt!);
  }

  bool get isPrepaid => paymentMethod == 'stripe' || paymentMethod == 'paypal';

  Duration? get timeRemaining {
    if (expiresAt == null || status != 'posted') return null;
    final now = DateTime.now();
    if (now.isAfter(expiresAt!)) return Duration.zero;
    return expiresAt!.difference(now);
  }
}