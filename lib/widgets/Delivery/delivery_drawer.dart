// lib/widgets/delivery/delivery_drawer.dart
import 'package:flutter/material.dart';
import '../../screens/share_location_screen.dart'; // 👈 Import your screen

class DeliveryDrawer extends StatelessWidget {
  final String? userName;
  final String? userEmail;
  final VoidCallback onLogout;
  final VoidCallback onSwitchToSenderMode;

  const DeliveryDrawer({
    super.key,
    this.userName,
    this.userEmail,
    required this.onLogout,
    required this.onSwitchToSenderMode,

  });

  void _navigateAndCloseDrawer(BuildContext context, String route) {
    Navigator.pop(context);
    Navigator.pushNamed(context, route);
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          UserAccountsDrawerHeader(
            accountName: Text(
              userName ?? "Delivery Partner",
              style: const TextStyle(color: Colors.black),
            ),
            accountEmail: Text(
              userEmail ?? "",
              style: const TextStyle(color: Colors.black54),
            ),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Icon(Icons.person, color: Colors.black),
            ),
            decoration: const BoxDecoration(color: Colors.white),
          ),
          ListTile(
            leading: const Icon(Icons.home, color: Colors.black),
            title: const Text("Home", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/delivery-home'),
          ),
          ListTile(
            leading: const Icon(Icons.assignment, color: Colors.black),
            title: const Text("Delivery Requests", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/delivery-request'),
          ),
          ListTile(
            leading: const Icon(Icons.payment, color: Colors.black),
            title: const Text("Payments & Earnings", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/earnings'),
          ),
          ListTile(
            leading: const Icon(Icons.location_on, color: Colors.black),
            title: const Text("Saved Addresses", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/saved-addresses'),
          ),
          ListTile(
            leading: const Icon(Icons.add_location, color: Colors.black),
            title: const Text("Create Address", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/create-address'),
          ),
          // ✅ Navigate directly to ShareLocationScreen
          ListTile(
            leading: const Icon(Icons.share_location, color: Colors.black),
            title: const Text("Share Your Location", style: TextStyle(color: Colors.black)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ShareLocationScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.group, color: Colors.black),
            title: const Text("Friends", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/friends'),
          ),
          ListTile(
            leading: const Icon(Icons.person_add, color: Colors.black),
            title: const Text("Friend Requests", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/friend-requests'),
          ),
          ListTile(
            leading: const Icon(Icons.notifications, color: Colors.black),
            title: const Text("Notifications", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/notifications'),
          ),
          ListTile(
            leading: const Icon(Icons.history, color: Colors.black),
            title: const Text("Delivery History", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/delivery-history'),
          ),
          ListTile(
            leading: const Icon(Icons.security, color: Colors.black),
            title: const Text("Safety", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/safety'),
          ),
          ListTile(
            leading: const Icon(Icons.settings, color: Colors.black),
            title: const Text("Settings", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/settings'),
          ),
          ListTile(
            leading: const Icon(Icons.help, color: Colors.black),
            title: const Text("Help & Support", style: TextStyle(color: Colors.black)),
            onTap: () => _navigateAndCloseDrawer(context, '/help-support'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text("Logout", style: TextStyle(color: Colors.red)),
            onTap: onLogout,
          ),
          // ✅ Reduced space: from 80 → 24 (much tighter)
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: OutlinedButton.icon(
              onPressed: onSwitchToSenderMode,
              icon: const Icon(Icons.send, color: Colors.blue),
              label: const Text(
                "I'm Sending",
                style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.blue),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          // Optional: Add small bottom padding for visual balance
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}