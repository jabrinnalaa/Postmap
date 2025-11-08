// lib/screens/login_method_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class LoginMethodScreen extends StatelessWidget {
  const LoginMethodScreen({super.key});

  static const String _privacyPolicyUrl = "https://yourdomain.com/privacy-policy";
  static const String _termsOfServiceUrl = "https://yourdomain.com/terms-of-service";

  Future<void> _launchUrl(BuildContext context, String url) async {
    try {
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Could not open $url")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error opening link: ${e.toString()}")),
      );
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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                width: 300,
                height: 300,
                child: Image.asset(
                  'assets/images/hand_shake.png',
                  fit: BoxFit.contain,
                ),
              ),

              Text(
                "Fast & Fair",
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.blue, // 🔵 Blue as requested
                ),
              ),
              const SizedBox(height: 8),

              Text(
                "Your Door to Their",
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey[600],
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 60),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, '/phone-login'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      side: const BorderSide(color: Colors.blue, width: 1), // 🔵 Blue border
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.phone_android, color: Colors.blue), // 🔵 Blue icon
                      const SizedBox(width: 12),
                      Text(
                        "Continue with Phone",
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.blue, // 🔵 Blue text
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, '/google-login'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      side: const BorderSide(color: Colors.grey, width: 1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.g_mobiledata, color: Colors.grey),
                      const SizedBox(width: 12),
                      Text(
                        "Continue with Google",
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.grey[800],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => _launchUrl(context, _privacyPolicyUrl),
                    child: const Text(
                      "Privacy Policy",
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                  const Text("•", style: TextStyle(color: Colors.grey)),
                  TextButton(
                    onPressed: () => _launchUrl(context, _termsOfServiceUrl),
                    child: const Text(
                      "Terms of Service",
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}