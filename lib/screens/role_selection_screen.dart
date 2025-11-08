// lib/screens/role_selection_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  bool _isLoading = false;

  Future<void> _selectRole(String role) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      Fluttertoast.showToast(msg: "User not logged in");
      return;
    }

    setState(() => _isLoading = true);

    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!userDoc.exists) {
        Fluttertoast.showToast(msg: "User profile not found.");
        return;
      }

      String? currentRole = userDoc['role'] as String?;

      if (currentRole == role) {
        if (role == 'sender') {
          Fluttertoast.showToast(msg: "You're already in sending mode.");
        } else if (role == 'delivery') {
          Fluttertoast.showToast(msg: "You're already in delivery mode.");
        }
        return;
      }

      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'role': role,
        if (role == 'delivery') 'isApproved': false,
      });

      if (role == 'sender') {
        Navigator.pushNamedAndRemoveUntil(context, '/sender-home', (route) => false);
      } else {
        DocumentSnapshot profileDoc = await FirebaseFirestore.instance
            .collection('deliveryProfiles')
            .doc(user.uid)
            .get();

        if (!profileDoc.exists) {
          Navigator.pushNamed(context, '/delivery-setup');
        } else {
          String status = profileDoc['status'] ?? 'pending';
          if (status == 'approved') {
            Navigator.pushNamedAndRemoveUntil(context, '/delivery-home', (route) => false);
          } else {
            Navigator.pushNamed(context, '/pending-approval');
          }
        }
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to update role. Try again.");
      print("Role selection error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.black),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(height: 40),

                  Text(
                    "Want to send something\nor earn delivering",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    "You can change the mode later",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),

              Image.asset(
                'assets/images/hand_shake2.png',
                width: 220,
                height: 220,
                fit: BoxFit.contain,
              ),

              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : ElevatedButton(
                      onPressed: () => _selectRole('sender'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        "I’m Sending",
                        style: TextStyle(fontSize: 18, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : OutlinedButton(
                      onPressed: () => _selectRole('delivery'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.grey[200],
                        side: BorderSide(color: Colors.grey[400]!),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        "I’m Delivering",
                        style: TextStyle(
                          fontSize: 18,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),
                  const Text(
                    "Delivery partners must complete profile verification.\nApproval takes 1–2 business days.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}