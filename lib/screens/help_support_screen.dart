// lib/screens/help_support_screen.dart

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  Future<void> _launchEmail(BuildContext context, String email, String subject) async {
    final Uri uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': subject},
    );
    if (!await launchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not launch email app")),
      );
    }
  }

  Future<void> _launchPhone(BuildContext context, String number) async {
    final Uri uri = Uri(scheme: 'tel', path: number);
    if (!await launchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not launch phone app")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const supportEmail = 'support@deliveryapp.com';
    const supportSubject = 'Help Request';
    const emergencyNumber = '911';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black, // 👈 controls title + leading icon color
        title: const Text("Help & Support"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "How can we help?",
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),

              Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: ListTile(
                  leading: const Icon(Icons.email, color: Colors.blue),
                  title: const Text("Contact Support"),
                  subtitle: Text(supportEmail),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _launchEmail(context, supportEmail, supportSubject),
                ),
              ),

              Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: ListTile(
                  leading: const Icon(Icons.emergency, color: Colors.red),
                  title: const Text("Emergency Assistance"),
                  subtitle: Text("Call $emergencyNumber immediately"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _launchPhone(context, emergencyNumber),
                ),
              ),

              Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: ListTile(
                  leading: const Icon(Icons.question_answer, color: Colors.green),
                  title: const Text("Frequently Asked Questions"),
                  subtitle: const Text("Find answers to common questions"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text("FAQ"),
                        content: const SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("Q: How do I report an issue?\nA: Use the 'Contact Support' option above.\n\n"),
                              Text("Q: Is my data secure?\nA: Yes, we use end-to-end encryption.\n\n"),
                              Text("Q: How do I update my address?\nA: Go to Home > Saved Addresses."),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text("Close"),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              const Spacer(),
              const Divider(),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  "App Version: 1.0.0",
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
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