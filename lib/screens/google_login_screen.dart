// lib/screens/google_login_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class GoogleLoginScreen extends StatefulWidget {
  final AuthService authService;

  const GoogleLoginScreen({super.key, required this.authService});

  @override
  State<GoogleLoginScreen> createState() => _GoogleLoginScreenState();
}

class _GoogleLoginScreenState extends State<GoogleLoginScreen> {
  bool _isLoading = false;

  Future<void> _signInWithGoogle() async {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for the account...'),
          duration: Duration(seconds: 4),
        ),
      );
    }

    if (mounted) setState(() => _isLoading = true);

    try {
      final User? user = await widget.authService.signInWithGoogle();

      if (user == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No Google account selected.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      if (kDebugMode) {
        print('Logged in user: ${user.displayName ?? user.email}');
      }

      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

      if (!doc.exists) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'name': user.displayName,
          'email': user.email,
          'phoneNumber': null, // Will be collected later if needed
          'createdAt': FieldValue.serverTimestamp(),
          'savedAddresses': [],
          'friends': [],
          'fcmToken': null,
          'earningsBalance': 0.0,
          'totalEarned': 0.0,
          'stripeAccountId': null,
          'paypalEmail': null,
          'payoutMethod': null,
        });

        // ✅ Go to role selection
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
        }
        return;
      }

      // ✅ EXISTING USER: Navigate based on role & approval
      final data = doc.data() as Map<String, dynamic>;
      final role = data['role'] ?? 'sender';
      final isApproved = data['isApproved'] ?? false;

      if (mounted) {
        if (role == 'delivery' && isApproved) {
          Navigator.pushNamedAndRemoveUntil(context, '/delivery-home', (route) => false);
        } else if (role == 'delivery' && !isApproved) {
          Navigator.pushNamedAndRemoveUntil(context, '/pending-approval', (route) => false);
        } else {
          Navigator.pushNamedAndRemoveUntil(context, '/sender-home', (route) => false);
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        print('Google sign-in error: $e\n$st');
      }
      if (mounted) {
        String message;
        final errorString = e.toString().toLowerCase();
        if (errorString.contains('network') || errorString.contains('internet')) {
          message = 'No internet connection. Please check your network and try again.';
        } else if (errorString.contains('cancelled')) {
          message = 'Sign-in was cancelled. Please select a Google account to continue.';
        } else {
          message = 'Unable to sign in with Google. Please try again.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '',
          style: TextStyle(color: Colors.black),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/images/google.png', width: 80, height: 80, fit: BoxFit.contain),
              const SizedBox(height: 30),
              const Text('Continue with Google', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text(
                "We'll use your Google account to set up your profile securely.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 40),
              if (_isLoading)
                const CircularProgressIndicator()
              else
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _signInWithGoogle,
                    icon: const Icon(Icons.g_mobiledata, color: Colors.white),
                    label: const Text('Sign in with Google', style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}