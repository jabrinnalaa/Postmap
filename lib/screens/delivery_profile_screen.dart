// lib/screens/delivery_profile_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/delivery_profile_model.dart';

class DeliveryProfileScreen extends StatelessWidget {
  const DeliveryProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Profile")),
        body: const Center(child: Text("Not logged in")),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Delivery Profile"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('deliveryProfiles')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.info_outline, size: 60, color: Colors.orange),
                  SizedBox(height: 16),
                  Text(
                    "No delivery profile found.\nPlease complete setup first.",
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final profile = DeliveryProfileModel.fromJson(data);

          String displayStatus = profile.status?.toUpperCase() ?? "PENDING";
          Color statusColor = Colors.orange;
          if (profile.status == 'approved') statusColor = Colors.green;
          if (profile.status == 'rejected') statusColor = Colors.red;

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: ListView(
              children: [
                const Text(
                  "Your Delivery Profile",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                _buildRow("Vehicle Type", profile.vehicleType),
                _buildRow("License Number", profile.licenseNumber),
                if (profile.vehicleRegistration != null)
                  _buildRow("Vehicle Registration", profile.vehicleRegistration!),
                _buildRow("Has Insurance", profile.hasInsurance ? "Yes" : "No"),
                if (profile.idCardFrontUrl != null)
                  _buildRow("ID Card (Front)", "Uploaded"),
                if (profile.idCardBackUrl != null)
                  _buildRow("ID Card (Back)", "Uploaded"),
                if (profile.profilePhotoUrl != null)
                  _buildRow("Profile Photo", "Uploaded"),
                const SizedBox(height: 20),
                Card(
                  color: statusColor.withOpacity(0.1),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Review Status:", style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                          displayStatus,
                          style: TextStyle(color: statusColor, fontWeight: FontWeight.bold),
                        ),
                        if (profile.status == 'rejected' && profile.rejectionReason != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text("Reason: ${profile.rejectionReason}"),
                          ),
                        const SizedBox(height: 8),
                        Text("Submitted: ${_formatDate(profile.submittedAt)}"),
                        if (profile.reviewedAt != null)
                          Text("Reviewed: ${_formatDate(profile.reviewedAt!)}"),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 160,
            child: Text(
              "$label:",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }
}