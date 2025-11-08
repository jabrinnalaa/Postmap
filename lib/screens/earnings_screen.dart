// lib/screens/earnings_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/order_model.dart';
import '../models/withdrawal_request_model.dart';
import '../widgets/delivery/delivery_drawer.dart';

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  double _availableBalance = 0.0;
  double _totalEarned = 0.0;
  List<OrderModel> _completedOrders = [];
  List<WithdrawalRequestModel> _withdrawalHistory = [];
  bool _isLoading = true;

  String? _userName;
  String? _userEmail;
  StreamSubscription? _userSub;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _setupUserListener();
  }

  Future<void> _loadUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>;
        setState(() {
          _userName = data['name'] ?? "Delivery Partner";
          _userEmail = data['email'] ?? user.email;
        });
      }
    } catch (e) {
      debugPrint("Profile load error: $e");
    }
  }

  void _setupUserListener() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _userSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists) {
        final data = snapshot.data()!;
        final total = (data['totalEarnings'] as num?)?.toDouble() ?? 0.0;
        final available = (data['availableForWithdrawal'] as num?)?.toDouble() ?? 0.0;

        setState(() {
          _totalEarned = total;
          _availableBalance = available;
          _isLoading = false;
        });
      }
    });

    _loadHistory(user.uid);
  }

  Future<void> _loadHistory(String userId) async {
    // Load completed orders
    final ordersSnap = await FirebaseFirestore.instance
        .collection('orders')
        .where('delivererId', isEqualTo: userId)
        .where('status', isEqualTo: 'delivered')
        .get();
    final orders = ordersSnap.docs
        .map((doc) => OrderModel.fromJson(doc.data() as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => (b.deliveredAt ?? b.createdAt).compareTo(a.deliveredAt ?? a.createdAt));

    // Load withdrawal history
    final withdrawalsSnap = await FirebaseFirestore.instance
        .collection('withdrawalRequests')
        .where('userId', isEqualTo: userId)
        .get();
    final withdrawals = withdrawalsSnap.docs
        .map((doc) => WithdrawalRequestModel.fromJson(doc.data() as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));

    if (mounted) {
      setState(() {
        _completedOrders = orders;
        _withdrawalHistory = withdrawals;
      });
    }
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text("Not logged in")));
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Payments & Earnings", style: TextStyle(fontWeight: FontWeight.w600)),
          leading: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu, color: Colors.black),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
        drawer: DeliveryDrawer(
          userName: _userName,
          userEmail: _userEmail,
          onLogout: () {
            FirebaseAuth.instance.signOut();
            Navigator.of(context).pushReplacementNamed('/login');
          },
          onSwitchToSenderMode: () {
            Navigator.of(context).pushReplacementNamed('/sender-home');
          },
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator.adaptive())
            : const TabBarView(
          children: [
            EarningsTab(),
            PayoutTab(),
          ],
        ),
        bottomNavigationBar: TabBar(
          indicatorColor: Theme.of(context).colorScheme.primary,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Colors.grey[600],
          tabs: const [
            Tab(text: "Earnings"),
            Tab(text: "Payment Requests"),
          ],
        ),
      ),
    );
  }
}

class EarningsTab extends StatelessWidget {
  const EarningsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_EarningsScreenState>()!;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBalanceCard(
              title: "Total Earned",
              amount: state._totalEarned,
              color: Colors.grey[700]!,
            ),
            const SizedBox(height: 16),
            _buildBalanceCard(
              title: "Available to Request",
              amount: state._availableBalance,
              color: Colors.green,
              large: true,
            ),
            const SizedBox(height: 32),
            const Text(
              "Delivery Earnings History",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: state._completedOrders.isEmpty
                  ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.history, size: 60, color: Colors.grey),
                    SizedBox(height: 16),
                    Text("No completed deliveries yet", style: TextStyle(color: Colors.grey)),
                  ],
                ),
              )
                  : ListView.builder(
                itemCount: state._completedOrders.length,
                itemBuilder: (context, index) {
                  OrderModel order = state._completedOrders[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      title: Text(
                        "Order #${order.orderId.substring(0, 6)}",
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("To: ${order.dropAddress.split(',').first}"),
                          Text(
                            "Date: ${(order.deliveredAt ?? order.createdAt).toString().substring(0, 10)}",
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                      trailing: Text(
                        "\$${order.deliveryManEarnings.toStringAsFixed(2)}",
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard({required String title, required double amount, required Color color, bool large = false}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Text(
            "\$${amount.toStringAsFixed(2)}",
            style: TextStyle(
              color: color,
              fontSize: large ? 28 : 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class PayoutTab extends StatelessWidget {
  const PayoutTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_EarningsScreenState>()!;
    final bool canWithdraw = state._availableBalance >= 10.0;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Payment Request History",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: state._withdrawalHistory.isEmpty
                  ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.receipt_long, size: 60, color: Colors.grey),
                    SizedBox(height: 16),
                    Text("No payment requests yet", style: TextStyle(color: Colors.grey)),
                  ],
                ),
              )
                  : ListView.builder(
                itemCount: state._withdrawalHistory.length,
                itemBuilder: (context, index) {
                  var w = state._withdrawalHistory[index];
                  String methodTitle;
                  String detailsText;

                  if (w.payoutMethod == 'paypal') {
                    methodTitle = 'PayPal';
                    final email = w.details['email'] as String? ?? 'N/A';
                    final name = w.details['name'] as String? ?? 'N/A';
                    detailsText = '$email • $name';
                  } else if (w.payoutMethod == 'stripe') {
                    methodTitle = 'Stripe';
                    final accountId = w.details['accountId'] as String? ?? 'N/A';
                    final name = w.details['name'] as String? ?? 'N/A';
                    detailsText = '$accountId • $name';
                  } else if (w.payoutMethod == 'bank') {
                    methodTitle = 'Bank Transfer';
                    final bank = w.details['bankName'] as String? ?? 'N/A';
                    final holder = w.details['accountHolder'] as String? ?? 'N/A';
                    detailsText = '$bank • $holder';
                  } else {
                    methodTitle = w.payoutMethod.toUpperCase();
                    detailsText = 'Details saved';
                  }

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  "Requested: \$${w.grossAmount.toStringAsFixed(2)}",
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _getStatusColor(w.status),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  w.status.toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            methodTitle,
                            style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.blueAccent),
                          ),
                          Text(
                            detailsText,
                            style: const TextStyle(color: Colors.grey, fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(text: "You'll receive: "),
                                TextSpan(
                                  text: "\$${w.netAmount.toStringAsFixed(2)}",
                                  style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            "Date: ${w.requestedAt.toIso8601String().substring(0, 10)}",
                            style: const TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canWithdraw
                    ? () => Navigator.pushNamed(context, '/withdrawal')
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: canWithdraw ? Colors.blueAccent : Colors.grey[400],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: canWithdraw
                    ? const Text("Request Payment")
                    : const Text("Minimum \$10 to request"),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Payments are processed manually within 3–5 business days.",
              style: TextStyle(color: Colors.blue, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  static Color _getStatusColor(String status) {
    switch (status) {
      case 'approved': return Colors.green;
      case 'pending': return Colors.orange;
      case 'rejected': return Colors.red;
      default: return Colors.grey;
    }
  }
}