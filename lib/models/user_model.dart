// lib/models/user_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String? name;
  final String? email;
  final String? phoneNumber;
  final String? profileImageUrl;
  final String role;
  final bool isApproved;
  final DateTime createdAt;
  final List<String>? savedAddresses;
  final List<String>? friends;
  final String? fcmToken;
  final double earningsBalance;
  final double totalEarned;

  final String? stripeAccountId;
  final String? paypalEmail;
  final String? payoutMethod;

  UserModel({
    required this.uid,
    this.name,
    this.email,
    this.phoneNumber,
    this.profileImageUrl,
    required this.role,
    required this.isApproved,
    required this.createdAt,
    this.savedAddresses,
    this.friends,
    this.fcmToken,
    this.earningsBalance = 0.0,
    this.totalEarned = 0.0,
    this.stripeAccountId,
    this.paypalEmail,
    this.payoutMethod,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      uid: json['uid'] as String,
      name: json['name'] as String?,
      email: json['email'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      profileImageUrl: json['profileImageUrl'] as String?,
      role: json['role'] as String,
      isApproved: json['isApproved'] as bool? ?? false,
      createdAt: (json['createdAt'] as Timestamp).toDate(),
      savedAddresses: List<String>.from(json['savedAddresses'] ?? []),
      friends: List<String>.from(json['friends'] ?? []),
      fcmToken: json['fcmToken'] as String?,
      earningsBalance: (json['earningsBalance'] as num?)?.toDouble() ?? 0.0,
      totalEarned: (json['totalEarned'] as num?)?.toDouble() ?? 0.0,
      stripeAccountId: json['stripeAccountId'] as String?,
      paypalEmail: json['paypalEmail'] as String?,
      payoutMethod: json['payoutMethod'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'name': name,
      'email': email,
      'phoneNumber': phoneNumber,
      'profileImageUrl': profileImageUrl,
      'role': role,
      'isApproved': isApproved,
      'createdAt': Timestamp.fromDate(createdAt),
      'savedAddresses': savedAddresses,
      'friends': friends,
      'fcmToken': fcmToken,
      'earningsBalance': earningsBalance,
      'totalEarned': totalEarned,
      'stripeAccountId': stripeAccountId,
      'paypalEmail': paypalEmail,
      'payoutMethod': payoutMethod,
    };
  }

  bool get isDeliveryAgent => role == 'delivery';
  bool get canDeliver => role == 'delivery' && isApproved;
  bool get isSender => role == 'sender';
  bool get hasPayoutAccount {
    if (payoutMethod == 'stripe') return stripeAccountId != null;
    if (payoutMethod == 'paypal') return paypalEmail != null;
    return false;
  }

  String? get payoutAccountIdentifier {
    if (payoutMethod == 'stripe') return stripeAccountId;
    if (payoutMethod == 'paypal') return paypalEmail;
    return null;
  }
}