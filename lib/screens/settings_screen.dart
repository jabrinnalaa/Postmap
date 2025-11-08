// lib/screens/settings_screen.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _email;
  String? _phoneNumber;
  bool _isLoading = false;

  void _handleLogout(BuildContext context) {
    FirebaseAuth.instance.signOut().then((_) {
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
    }).catchError((error) {
      if (!context.mounted) return;
      Fluttertoast.showToast(msg: "Logout failed: $error");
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
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Fluttertoast.showToast(msg: "Location service is disabled.");
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      Fluttertoast.showToast(msg: "Location permission denied.");
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final googleMapsUrl =
          'https://maps.google.com/?q=${position.latitude},${position.longitude}';
      if (await canLaunchUrl(Uri.parse(googleMapsUrl))) {
        await launchUrl(
          Uri.parse(googleMapsUrl),
          mode: LaunchMode.externalApplication,
        );
      } else {
        Fluttertoast.showToast(msg: "Could not open Google Maps");
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to get location.");
    }
  }

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() {
      _email = _maskEmail(user.email ?? "");
    });

    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      setState(() {
        _phoneNumber = _maskPhone(doc.get('phoneNumber') ?? "");
      });
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to load profile");
    }
  }

  String _maskEmail(String email) {
    if (email.isEmpty) return "";
    final parts = email.split('@');
    if (parts.length != 2) return email;
    final name = parts[0];
    if (name.length <= 2) return email;
    final masked = name[0] + "*" * (name.length - 2) + name[name.length - 1];
    return "$masked@${parts[1]}";
  }

  String _maskPhone(String phone) {
    if (phone.isEmpty) return "";
    String digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.length >= 10) {
      String last2 = digits.substring(digits.length - 2);
      return "(${digits.substring(0, 3)}) ***-**$last2";
    }
    return "***-***-$digits";
  }

  Future<void> _editEmail() async {
    TextEditingController newEmailController = TextEditingController(text: _email?.replaceAll("*", "") ?? "");

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Change Email"),
        content: TextField(
          controller: newEmailController,
          decoration: const InputDecoration(labelText: "New Email"),
          keyboardType: TextInputType.emailAddress,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              String newEmail = newEmailController.text.trim();
              if (newEmail.isEmpty || !newEmail.contains('@')) {
                Fluttertoast.showToast(msg: "Enter a valid email");
                return;
              }
              Navigator.pop(context);
              _updateEmail(newEmail);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  Future<void> _updateEmail(String newEmail) async {
    setState(() => _isLoading = true);

    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'email': newEmail,
      });

      Fluttertoast.showToast(msg: "Email updated!");
      setState(() {
        _email = _maskEmail(newEmail);
        _isLoading = false;
      });
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to update email");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _editPhone() async {
    TextEditingController newPhoneController = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Change Phone Number"),
        content: TextField(
          controller: newPhoneController,
          decoration: const InputDecoration(
            labelText: "New Phone (e.g., 5551234567)",
            hintText: "10-digit U.S. number",
          ),
          keyboardType: TextInputType.phone,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              String newPhone = newPhoneController.text.trim();
              String digits = newPhone.replaceAll(RegExp(r'[^\d]'), '');
              if (digits.length != 10) {
                Fluttertoast.showToast(msg: "Enter a 10-digit U.S. number");
                return;
              }
              Navigator.pop(context);
              _updatePhone(digits);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  Future<void> _updatePhone(String newPhone) async {
    setState(() => _isLoading = true);

    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'phoneNumber': newPhone,
      });

      Fluttertoast.showToast(msg: "Phone updated!");
      setState(() {
        _phoneNumber = _maskPhone(newPhone);
        _isLoading = false;
      });
    } catch (e) {
      Fluttertoast.showToast(msg: "Failed to update phone");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _launchEmergencyCall() async {
    final Uri uri = Uri(scheme: 'tel', path: '911');
    if (!await launchUrl(uri)) {
      Fluttertoast.showToast(msg: "Could not launch phone app");
    }
  }

  Future<void> _launchSupportEmail() async {
    final Uri uri = Uri(
      scheme: 'mailto',
      path: 'support@yourdomain.com',
      queryParameters: {'subject': 'Support Request'},
    );
    if (!await launchUrl(uri)) {
      Fluttertoast.showToast(msg: "Could not launch email app");
    }
  }

  Widget _buildSettingTile(String title, String subtitle, {VoidCallback? onTap, Widget? trailing}) {
    return ListTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      trailing: trailing ?? const Icon(Icons.edit, color: Colors.grey),
      onTap: onTap,
    );
  }

  Widget _buildSupportTile(String title, VoidCallback onTap) {
    return ListTile(
      title: Text(title),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: onTap,
    );
  }

  Widget _buildExpandableSection() {
    return ExpansionTile(
      title: const Text("Help & Support", style: TextStyle(fontWeight: FontWeight.bold)),
      children: [
        _buildSupportTile("Help Center", () {
        }),
        _buildSupportTile("Send Feedback", () {
          _launchSupportEmail();
        }),
        _buildSupportTile("Service Standards", () {
        }),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text(
            "Support Hours",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text("7am-10pm PT daily\n(Covers all California service areas)"),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text("24/7 emergency support available"),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text("Email: support@yourdomain.com"),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("Settings"),
          foregroundColor: Colors.black, // icon & title color
          backgroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            "Not logged in",
            style: TextStyle(color: Colors.black),
          ),
        ),
      );
    }

    // 🔍 Stream user data to get role and display info
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
      builder: (context, userSnapshot) {
        String userRole = 'sender';
        String? displayName = user.displayName ?? "User";
        String? email = user.email ?? "";

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final data = userSnapshot.data!.data() as Map<String, dynamic>?;
          userRole = (data?['role'] as String?) ?? 'sender';
          displayName = data?['name'] ?? displayName;
          email = data?['email'] ?? email;
        }

        final bool isDelivery = userRole == 'delivery';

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
            title: const Text("Settings"),
            foregroundColor: Colors.black, // icon & title color
            backgroundColor: Colors.white,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: ListView(
                children: [
                  _buildSettingTile(
                    "Phone Number",
                    _phoneNumber ?? "Not set",
                    onTap: _editPhone,
                  ),
                  const Divider(),
                  _buildSettingTile(
                    "Email",
                    _email ?? "Not set",
                    onTap: _editEmail,
                  ),
                  const Divider(),
                  _buildSettingTile(
                    "Language",
                    "English (U.S.)",
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  ),
                  const Divider(),
                  _buildExpandableSection(),
                  const Divider(),
                  ListTile(
                    title: const Text("Emergency", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                    subtitle: const Text("Call 911 for immediate assistance"),
                    trailing: const Icon(Icons.call, color: Colors.red),
                    onTap: _launchEmergencyCall,
                  ),
                  const Divider(),
                  ListTile(
                    title: const Text(
                      "Logout",
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    onTap: () => _handleLogout(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}