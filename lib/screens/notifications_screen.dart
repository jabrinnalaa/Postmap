// lib/screens/notifications_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';
import '../models/friend_request_model.dart';
import '../models/app_notification.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // Drawer callbacks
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
    Navigator.pushNamed(context, '/delivery-mode');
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

  String _formatTimeAgo(DateTime time) {
    final now = DateTime.now();
    final difference = now.difference(time);
    if (difference.inSeconds < 60) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes} min${difference.inMinutes > 1 ? 's' : ''} ago';
    if (difference.inHours < 24) return '${difference.inHours} hour${difference.inHours > 1 ? 's' : ''} ago';
    if (difference.inDays < 7) return '${difference.inDays} day${difference.inDays > 1 ? 's' : ''} ago';
    return '${time.day}/${time.month}';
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
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Friend added!")));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to accept")));
    }
  }

  Future<void> _declineRequest(String requestId) async {
    try {
      await FirebaseFirestore.instance.collection('friendRequests').doc(requestId).delete();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Request declined")));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to decline")));
    }
  }

  Widget _buildFriendRequestCard(FriendRequestModel request) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(request.senderId).get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _NotificationSkeleton();
        }
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              leading: const CircleAvatar(
                radius: 20,
                backgroundColor: Colors.grey,
                child: Icon(Icons.person, size: 18, color: Colors.white70),
              ),
              title: const Text("User not found", style: TextStyle(fontWeight: FontWeight.w600)),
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
        String timeAgo = _formatTimeAgo(request.createdAt);
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.blueAccent,
                  child: Icon(Icons.person_add, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(
                        'Wants to add you as a friend',
                        style: const TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                      Text(
                        timeAgo,
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onPressed: () => _declineRequest(request.requestId),
                      child: const Text("Decline", style: TextStyle(color: Colors.red, fontSize: 13)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onPressed: () => _acceptRequest(request),
                      child: const Text("Accept", style: TextStyle(color: Colors.white, fontSize: 13)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppNotificationCard(AppNotification notif) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 1,
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: Colors.blue.withOpacity(0.15),
          child: Icon(
            Icons.notifications,
            color: Theme.of(context).colorScheme.primary,
            size: 18,
          ),
        ),
        title: Text(
          notif.title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              notif.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _formatTimeAgo(notif.timestamp),
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 11,
              ),
            ),
          ],
        ),
        onTap: () {
          final orderId = notif.data['orderId'] as String?;
          if (orderId != null) {
            Navigator.pushNamed(context, '/order-tracking', arguments: orderId);
          }
        },
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  List<Widget> _mergeNotifications(
      List<FriendRequestModel> friendRequests,
      List<AppNotification> appNotifications,
      ) {
    List<MergedItem> items = [];

    for (var req in friendRequests) {
      items.add(MergedItem(
        timestamp: req.createdAt,
        widget: _buildFriendRequestCard(req),
        type: 'friend_request',
      ));
    }

    for (var notif in appNotifications) {
      items.add(MergedItem(
        timestamp: notif.timestamp,
        widget: _buildAppNotificationCard(notif),
        type: 'app_notification',
      ));
    }

    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items.map((item) => item.widget).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Notifications")),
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
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
            title: const Text(
              "Notifications",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.black),
              onPressed: () => Navigator.pop(context),
            ),
            elevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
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
          body: FutureBuilder<List<Widget>>(
            future: _loadAllNotifications(user.uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const _LoadingNotificationList();
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    "Error: ${snapshot.error}",
                    style: const TextStyle(color: Colors.red),
                  ),
                );
              }
              final widgets = snapshot.data ?? [];
              if (widgets.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_none, size: 72, color: Colors.grey),
                      SizedBox(height: 16),
                      Text(
                        "No notifications yet",
                        style: TextStyle(color: Colors.grey, fontSize: 18),
                      ),
                      SizedBox(height: 8),
                      Text(
                        "You’ll see updates here when they arrive",
                        style: TextStyle(color: Colors.grey, fontSize: 14),
                      ),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 24),
                children: widgets,
              );
            },
          ),
        );
      },
    );
  }

  Future<List<Widget>> _loadAllNotifications(String userId) async {
    // Load friend requests
    final friendSnapshot = await FirebaseFirestore.instance
        .collection('friendRequests')
        .where('receiverId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .get();

    final friendRequests = friendSnapshot.docs
        .map((doc) => FriendRequestModel.fromJson(doc.id, doc.data() as Map<String, dynamic>))
        .toList();

    // Load app notifications
    final notifSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .get();

    final appNotifications = notifSnapshot.docs
        .map((doc) => AppNotification.fromJson(doc.id, doc.data()))
        .toList();

    return _mergeNotifications(friendRequests, appNotifications);
  }
}

class MergedItem {
  final DateTime timestamp;
  final Widget widget;
  final String type;

  MergedItem({required this.timestamp, required this.widget, required this.type});
}

class _NotificationSkeleton extends StatelessWidget {
  const _NotificationSkeleton();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 14, width: 100, color: Colors.grey[300]),
                  const SizedBox(height: 6),
                  Container(height: 12, width: 140, color: Colors.grey[300]),
                  const SizedBox(height: 4),
                  Container(height: 10, width: 80, color: Colors.grey[300]),
                ],
              ),
            ),
            const SizedBox(width: 60), // Space for buttons
          ],
        ),
      ),
    );
  }
}

class _LoadingNotificationList extends StatelessWidget {
  const _LoadingNotificationList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: 5,
      itemBuilder: (context, index) => const _NotificationSkeleton(),
    );
  }
}