// lib/screens/friend_requests_screen.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';

import '../models/friend_request_model.dart';

class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> {
  void _handleLogout(BuildContext context) {
    FirebaseAuth.instance.signOut().then((_) {
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }).catchError((error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $error')),
      );
    });
  }

  void _handleSwitchToDeliveryMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/role-selection',
          (route) => false,
    );
  }
  void _handleSwitchToSenderMode(BuildContext context) {
    Navigator.pop(context);
    Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
  }

  Future<void> _handleShareLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Location service is disabled.")),
      );
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Location permission denied.")),
      );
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open Google Maps")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Failed to get location.")),
      );
    }
  }

  Future<void> _acceptRequest(FriendRequestModel request) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('friendRequests')
          .doc(request.requestId)
          .update({'status': 'accepted'});

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'friends': FieldValue.arrayUnion([request.senderId])});

      await FirebaseFirestore.instance
          .collection('users')
          .doc(request.senderId)
          .update({'friends': FieldValue.arrayUnion([user.uid])});

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Friend added!")));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to accept request")));
    }
  }

  Future<void> _declineRequest(String requestId) async {
    try {
      await FirebaseFirestore.instance.collection('friendRequests').doc(requestId).delete();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Request declined")));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to decline request")));
    }
  }

  Widget _buildRequestCard(FriendRequestModel request) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(request.senderId).get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _RequestSkeleton();
        }

        if (!snapshot.hasData || !snapshot.data!.exists) {
          return Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            child: ListTile(
              title: const Text("User not found", style: TextStyle(color: Colors.black)),
              subtitle: const Text("This user may have deleted their account", style: TextStyle(color: Colors.grey)),
              trailing: TextButton(
                onPressed: () => _declineRequest(request.requestId),
                child: const Text("Remove", style: TextStyle(color: Colors.red)),
              ),
            ),
          );
        }

        final senderData = snapshot.data!.data() as Map<String, dynamic>;
        String name = senderData['name'] ?? 'No name';
        String email = senderData['email'] ?? '';

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.deepPurple,
              child: Icon(Icons.person, color: Colors.white),
            ),
            title: Text(name, style: const TextStyle(color: Colors.black)),
            subtitle: Text(email, style: const TextStyle(color: Colors.grey)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => _declineRequest(request.requestId),
                  child: const Text("Decline", style: TextStyle(color: Colors.red)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _acceptRequest(request),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("Accept"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          title: const Text("Friend Requests", style: TextStyle(color: Colors.black)),
        ),
        body: const Center(child: Text("Not logged in")),
      );
    }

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
          backgroundColor: Colors.white,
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
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
            title: const Text("Friend Requests", style: TextStyle(color: Colors.black)),
            leading: Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.menu, color: Colors.black),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
            elevation: 0,
          ),
          body: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('friendRequests')
                .where('receiverId', isEqualTo: user.uid)
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.people_outline, size: 60, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text("No friend requests", style: TextStyle(fontSize: 18, color: Colors.grey)),
                      const SizedBox(height: 8),
                      const Text(
                        "You'll see requests here when people add you",
                        style: TextStyle(color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }

              final requests = snapshot.data!.docs
                  .map((doc) => FriendRequestModel.fromJson(doc.id, doc.data() as Map<String, dynamic>))
                  .toList();

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: requests.length,
                itemBuilder: (context, index) {
                  return _buildRequestCard(requests[index]);
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _RequestSkeleton extends StatelessWidget {
  const _RequestSkeleton();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.grey[300],
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        title: Container(
          height: 16,
          width: 120,
          color: Colors.grey[300],
        ),
        subtitle: Container(
          height: 12,
          width: 100,
          color: Colors.grey[300],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 60, height: 32, color: Colors.grey[300]),
            const SizedBox(width: 8),
            Container(width: 60, height: 32, color: Colors.grey[300]),
          ],
        ),
      ),
    );
  }
}