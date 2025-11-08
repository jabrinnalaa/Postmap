// lib/screens/pending_approval_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';

class PendingApprovalScreen extends StatelessWidget {
  const PendingApprovalScreen({super.key});

  void _goToSenderHome(BuildContext context) {
    Navigator.pushNamedAndRemoveUntil(context, '/sender-home', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text("User not logged in"),
              ElevatedButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false),
                child: const Text("Go to Login"),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Pending Approval")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('deliveryProfiles')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          // Handle loading
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("No delivery profile found."),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.pushNamed(context, '/delivery-setup'),
                    child: const Text("Create Delivery Profile"),
                  ),
                  const SizedBox(height: 15),
                  ElevatedButton(
                    onPressed: () => _goToSenderHome(context),
                    child: const Text("Go Back to Sender Home"),
                  ),
                ],
              ),
            );
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          String status = (data['status'] as String?)?.toLowerCase() ?? 'pending';
          String? adminNotes = data['rejectionReason'] as String?;

          if (status == 'approved') {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final alreadyNavigated = ModalRoute.of(context)?.isCurrent != true;
              if (!alreadyNavigated) {
                Fluttertoast.showToast(msg: "🎉 Welcome, Delivery Partner!");
                Navigator.pushNamedAndRemoveUntil(context, '/delivery-home', (route) => false);
              }
            });
            // Show a "redirecting" UI during the brief moment before navigation
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 20),
                  Text("Approved! Redirecting to Delivery Dashboard..."),
                ],
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(20.0),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildStatusIcon(status),
                  const SizedBox(height: 20),
                  _buildStatusTitle(status),
                  const SizedBox(height: 10),
                  _buildStatusMessage(status, adminNotes),
                  const SizedBox(height: 30),
                  if (status == 'rejected')
                    ElevatedButton(
                      onPressed: () {
                        Fluttertoast.showToast(
                          msg: "You may reapply immediately for testing. In production, enforce 24h cooldown.",
                        );
                        Navigator.pushNamed(context, '/delivery-setup');
                      },
                      child: const Text("Reapply"),
                    ),
                  const SizedBox(height: 10),
                  if (status != 'approved')
                    ElevatedButton(
                      onPressed: () => _goToSenderHome(context),
                      child: const Text("Go Back to Sender Home"),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatusIcon(String status) {
    switch (status) {
      case 'approved':
        return const Icon(Icons.check_circle, size: 80, color: Colors.green);
      case 'rejected':
        return const Icon(Icons.cancel, size: 80, color: Colors.red);
      default:
        return const Icon(Icons.hourglass_empty, size: 80, color: Colors.orange);
    }
  }

  Widget _buildStatusTitle(String status) {
    switch (status) {
      case 'approved':
        return const Text(
          "Approved!",
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green),
        );
      case 'rejected':
        return const Text(
          "Rejected",
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.red),
        );
      default:
        return const Text(
          "Pending Approval",
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        );
    }
  }

  Widget _buildStatusMessage(String status, String? adminNotes) {
    switch (status) {
      case 'approved':
        return const Text(
          "Your documents have been approved. Redirecting to your Delivery Dashboard...",
          textAlign: TextAlign.center,
        );
      case 'rejected':
        return Column(
          children: [
            const Text(
              "Unfortunately, your application was rejected.",
              textAlign: TextAlign.center,
            ),
            if (adminNotes != null && adminNotes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  "Reason: $adminNotes",
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
          ],
        );
      default:
        return const Text(
          "Your application is under review.\nYou can still use the app as a Sender.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16),
        );
    }
  }
}