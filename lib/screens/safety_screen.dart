// lib/screens/safety_screen.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/safety_settings_model.dart';
import '../models/safety_topic_model.dart';
import '../services/safety_service.dart';

import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';

class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key});

  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  final SafetyService _safetyService = SafetyService();
  final user = FirebaseAuth.instance.currentUser;

  void _handleLogout(BuildContext context) {
    FirebaseAuth.instance.signOut().then((_) {
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
    }).catchError((error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $error')),
      );
    });
  }

  void _handleSwitchToDeliveryMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamed(context, '/delivery-mode');
  }

  void _handleSwitchToSenderMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
  }

  Future<void> _handleShareLocation() async {
    final Uri uri = Uri(scheme: 'tel', path: '911');
    if (!await launchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not launch phone app")),
      );
    }
  }

  Future<void> _launchEmergencyCall(String number) async {
    final Uri uri = Uri(scheme: 'tel', path: number);
    if (!await launchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not launch phone app")),
      );
    }
  }

  Future<void> _launchSupportEmail(String email, String subject) async {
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

  List<SafetyTopic> _getDefaultSafetyTopics() {
    return [
      SafetyTopic(
        id: 'default_1',
        title: "Before You Go",
        description: "Always share your trip details with a trusted friend or family member. Let someone know where you're going and when you expect to arrive.",
        order: 1,
        isActive: true,
      ),
      SafetyTopic(
        id: 'default_2',
        title: "During Delivery",
        description: "Keep your phone charged and accessible. If you feel unsafe at any point, trust your instincts and leave the situation immediately.",
        order: 2,
        isActive: true,
      ),
      SafetyTopic(
        id: 'default_3',
        title: "In an Emergency",
        description: "Call local emergency services immediately (911 in the US). Your safety is the top priority — don't hesitate to seek help.",
        order: 3,
        isActive: true,
      ),
      SafetyTopic(
        id: 'default_4',
        title: "Report Concerns",
        description: "If you experience or witness inappropriate behavior, report it to our support team right away. We take all reports seriously.",
        order: 4,
        isActive: true,
      ),
    ];
  }

  Widget _buildSafetyTopic(BuildContext context, String title, String description) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: ListTile(
        title: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SafetyDetailScreen(
                title: title,
                description: description,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("Safety"),
          foregroundColor: Colors.black, // icon & title color
          backgroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            "Not logged in",
            style: TextStyle(color: Colors.black), // ✅ explicit black
          ),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(user?.uid).snapshots(),
      builder: (context, userSnapshot) {
        String userRole = 'sender';
        String? displayName = user?.displayName ?? "User";
        String? email = user?.email ?? "";

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final data = userSnapshot.data!.data() as Map<String, dynamic>?;
          userRole = (data?['role'] as String?) ?? 'sender';
          displayName = data?['name'] ?? displayName;
          email = data?['email'] ?? email;
        }

        final bool isDelivery = userRole == 'delivery';

        return StreamBuilder<SafetySettings>(
          stream: _safetyService.getSafetySettings(),
          builder: (context, settingsSnapshot) {
            final settings = settingsSnapshot.data ?? SafetySettings.defaultSettings();

            return Scaffold(
              drawer: isDelivery
                  ? DeliveryDrawer(
                userName: displayName,
                userEmail: email,
                onLogout: () => _handleLogout(context),
                onSwitchToSenderMode: () => _handleSwitchToSenderMode(context),
              )
                  : SenderDrawer(
                userName: displayName,
                userEmail: email,
                onLogout: () => _handleLogout(context),
                onSwitchToDeliveryMode: () => _handleSwitchToDeliveryMode(context),
              ),
              appBar: AppBar(
                title: const Text("Safety"),
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.pop(context),
                  color: Colors.black,
                ),
              ),
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "How you’re protected",
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          const Icon(Icons.emergency, color: Colors.red, size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Emergency: Call ${settings.emergencyNumber}",
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.red,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _launchEmergencyCall(settings.emergencyNumber),
                            child: const Text("Call Now", style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.support_agent, color: Colors.blue, size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Safety Support: ${settings.supportEmail}",
                              style: const TextStyle(fontSize: 16, color: Colors.blue),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _launchSupportEmail(
                              settings.supportEmail,
                              settings.supportSubject,
                            ),
                            child: const Text("Email Us", style: TextStyle(color: Colors.blue)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Expanded(
                        child: StreamBuilder<List<SafetyTopic>>(
                          stream: _safetyService.getSafetyTopics(),
                          builder: (context, snapshot) {
                            List<SafetyTopic> topics = [];

                            if (snapshot.connectionState == ConnectionState.waiting) {
                              return const Center(child: CircularProgressIndicator());
                            }

                            if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                              topics = snapshot.data!;
                            } else {
                              topics = _getDefaultSafetyTopics();
                            }

                            return ListView.builder(
                              itemCount: topics.length,
                              itemBuilder: (context, index) {
                                final topic = topics[index];
                                return _buildSafetyTopic(
                                  context,
                                  topic.title,
                                  topic.description,
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class SafetyDetailScreen extends StatelessWidget {
  final String title;
  final String description;

  const SafetyDetailScreen({
    super.key,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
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
              Text(
                description,
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
              const Spacer(),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final Uri uri = Uri(scheme: 'tel', path: '911');
                    launchUrl(uri);
                  },
                  icon: const Icon(Icons.emergency, color: Colors.red),
                  label: const Text("Emergency: Call 911", style: TextStyle(color: Colors.red)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    "Close",
                    style: TextStyle(fontSize: 18, color: Colors.black),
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