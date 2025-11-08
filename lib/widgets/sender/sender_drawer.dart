// lib/widgets/sender/sender_drawer.dart
import 'package:flutter/material.dart';
import '../../screens/share_location_screen.dart'; // 👈 Import your new screen

class SenderDrawer extends StatelessWidget {
  final String? userName;
  final String? userEmail;
  final VoidCallback onLogout;
  final VoidCallback onSwitchToDeliveryMode;

  // ❌ Removed 'onShareLocation' from constructor
  const SenderDrawer({
    super.key,
    this.userName,
    this.userEmail,
    required this.onLogout,
    required this.onSwitchToDeliveryMode,
    // onShareLocation is no longer needed
  });

  void _navigateAndCloseDrawer(BuildContext context, String route) {
    Navigator.pop(context);
    Navigator.pushNamed(context, route);
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SingleChildScrollView(
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              accountName: Text(
                userName ?? "Sender",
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
              onTap: () => _navigateAndCloseDrawer(context, '/sender-home'),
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
            // ✅ NEW: Navigate directly to ShareLocationScreen
            ListTile(
              leading: const Icon(Icons.share_location, color: Colors.black),
              title: const Text("Share Your Location", style: TextStyle(color: Colors.black)),
              onTap: () {
                Navigator.pop(context); // Close drawer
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
              leading: const Icon(Icons.list, color: Colors.black),
              title: const Text("My Orders", style: TextStyle(color: Colors.black)),
              onTap: () => _navigateAndCloseDrawer(context, '/my-orders'),
            ),
            ListTile(
              leading: const Icon(Icons.notifications, color: Colors.black),
              title: const Text("Notifications", style: TextStyle(color: Colors.black)),
              onTap: () => _navigateAndCloseDrawer(context, '/notifications'),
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
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: OutlinedButton.icon(
                onPressed: onSwitchToDeliveryMode,
                icon: const Icon(Icons.delivery_dining, color: Colors.blueAccent),
                label: const Text(
                  "I'm Delivering",
                  style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.blueAccent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}