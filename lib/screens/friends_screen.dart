// lib/screens/friends_screen.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/sender/sender_drawer.dart';
import '../widgets/delivery/delivery_drawer.dart';

import '../models/user_model.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  Set<String> _friendIds = {};
  bool _friendsLoaded = false;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  List<UserModel> _searchResults = [];
  bool _isSearching = false;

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

  @override
  void initState() {
    super.initState();
    _loadFriendIds();

    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 1) {
        _searchController.clear();
        setState(() {
          _searchQuery = '';
          _searchResults = [];
        });
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadFriendIds() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        final userData = UserModel.fromJson(userDoc.data() as Map<String, dynamic>);
        if (mounted) {
          setState(() {
            _friendIds = userData.friends?.toSet() ?? {};
            _friendsLoaded = true;
          });
        }
      }
    } catch (e) {
      print("Failed to load friend IDs: $e");
      if (mounted) {
        setState(() => _friendsLoaded = true);
      }
    }
  }

  void _searchUsers(String query) async {
    if (query.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _searchResults = [];
          _isSearching = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() => _isSearching = true);
    }

    try {
      QuerySnapshot snapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('uid', isNotEqualTo: FirebaseAuth.instance.currentUser?.uid)
          .get();

      List<UserModel> results = [];
      for (var doc in snapshot.docs) {
        UserModel user = UserModel.fromJson(doc.data() as Map<String, dynamic>);
        if (_friendIds.contains(user.uid)) continue;

        bool nameMatches = user.name != null &&
            user.name!.toLowerCase().contains(query.toLowerCase());
        bool emailMatches = user.email != null &&
            user.email!.toLowerCase().contains(query.toLowerCase());

        if (nameMatches || emailMatches) {
          results.add(user);
        }
      }

      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSearching = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Search failed")));
      }
    }
  }

  Future<void> _sendFriendRequest(String receiverId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      if (_friendIds.contains(receiverId)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Already friends!")));
        return;
      }

      QuerySnapshot existing = await FirebaseFirestore.instance
          .collection('friendRequests')
          .where('senderId', isEqualTo: user.uid)
          .where('receiverId', isEqualTo: receiverId)
          .where('status', isEqualTo: 'pending')
          .get();

      if (existing.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Request already sent")));
        return;
      }

      DocumentReference docRef = await FirebaseFirestore.instance.collection('friendRequests').add({
        'senderId': user.uid,
        'receiverId': receiverId,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await docRef.update({'requestId': docRef.id});

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Friend request sent!")));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to send request")));
    }
  }

  void _sendMessage(String friendId) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Opening chat with $friendId")));
  }

  Widget _buildFriendCard(String friendId) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(friendId).get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _FriendSkeleton();
        }

        if (!snapshot.hasData || !snapshot.data!.exists) {
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Text("?")),
              title: const Text("User deleted", style: TextStyle(color: Colors.black)),
              subtitle: const Text("This friend is no longer available", style: TextStyle(color: Colors.grey)),
            ),
          );
        }

        final friendData = snapshot.data!.data() as Map<String, dynamic>;
        String name = friendData['name'] ?? 'No name';
        String email = friendData['email'] ?? '';
        String role = friendData['role'] ?? 'user';

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.blue,
              child: Icon(Icons.person, color: Colors.white),
            ),
            title: Text(name, style: const TextStyle(color: Colors.black)),
            subtitle: Text('$email • $role', style: const TextStyle(color: Colors.grey)),
            trailing: ElevatedButton.icon(
              onPressed: () => _sendMessage(friendId),
              icon: const Icon(Icons.message_outlined, color: Colors.black),
              label: const Text("Message", style: TextStyle(color: Colors.black)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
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
          title: const Text("Friends", style: TextStyle(color: Colors.black)),
        ),
        body: const Center(child: Text("Not logged in")),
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
            title: const Text(
              "Friends",
              style: TextStyle(color: Colors.black),
            ),
            leading: Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.menu, color: Colors.black),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
            elevation: 0,
            bottom: TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: "Friends"),
                Tab(text: "Find profile"),
              ],
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.grey[700],
              labelStyle: const TextStyle(fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal),
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                color: Colors.blue,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          body: Column(
            children: [
              if (_tabController.index == 1)
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      setState(() => _searchQuery = value);
                      _searchUsers(value);
                    },
                    decoration: InputDecoration(
                      hintText: "Search profile",
                      hintStyle: const TextStyle(color: Colors.grey),
                      prefixIcon: const Icon(Icons.search, color: Colors.grey),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.grey),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.blue, width: 2),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _searchResults = [];
                          });
                        },
                      )
                          : null,
                    ),
                  ),
                ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _friendsLoaded
                        ? _friendIds.isEmpty
                        ? const Center(
                      child: Text(
                        "You have no friends yet.",
                        style: TextStyle(color: Colors.black),
                      ),
                    )
                        : ListView.builder(
                      itemCount: _friendIds.length,
                      itemBuilder: (context, index) {
                        String friendId = _friendIds.elementAt(index);
                        return _buildFriendCard(friendId);
                      },
                    )
                        : const Center(child: CircularProgressIndicator()),

                    _friendsLoaded
                        ? _searchQuery.isEmpty
                        ? const Center(
                      child: Text(
                        "Enter a name or email to find friends",
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                        : _isSearching
                        ? const Center(child: CircularProgressIndicator())
                        : _searchResults.isEmpty
                        ? const Center(
                      child: Text(
                        "No users found",
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                        : ListView.builder(
                      itemCount: _searchResults.length,
                      itemBuilder: (context, index) {
                        UserModel user = _searchResults[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Colors.blue,
                              child: Icon(Icons.person, color: Colors.white),
                            ),
                            title: Text(user.name ?? 'No name'),
                            subtitle: Text(user.email ?? ''),
                            trailing: ElevatedButton.icon(
                              onPressed: () => _sendFriendRequest(user.uid),
                              icon: const Icon(Icons.person_add, color: Colors.black),
                              label: const Text("Add", style: TextStyle(color: Colors.black)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    )
                        : const Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FriendSkeleton extends StatelessWidget {
  const _FriendSkeleton();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.grey[300],
            borderRadius: BorderRadius.circular(20),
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
        trailing: Container(
          height: 36,
          width: 80,
          color: Colors.grey[300],
        ),
      ),
    );
  }
}