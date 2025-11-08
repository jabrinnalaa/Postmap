// lib/screens/pick_courier_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class PickCourierScreen extends StatefulWidget {
  final String orderId;

  const PickCourierScreen({super.key, required this.orderId});

  @override
  State<PickCourierScreen> createState() => _PickCourierScreenState();
}

class _PickCourierScreenState extends State<PickCourierScreen> {
  final TextEditingController _counterPriceController = TextEditingController();
  final TextEditingController _counterMessageController = TextEditingController();
  String? _counteringRequestId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Pick Your Courier"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('orders').doc(widget.orderId).snapshots(),
            builder: (context, orderSnapshot) {
              if (orderSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!orderSnapshot.hasData || !orderSnapshot.data!.exists) {
                return const Center(child: Text("Order not found."));
              }

              final orderData = orderSnapshot.data!.data() as Map<String, dynamic>;
              final String senderId = orderData['senderId'] ?? '';
              final String status = orderData['status'] ?? '';

              final user = FirebaseAuth.instance.currentUser;
              if (user == null || user.uid != senderId || (status != 'posted' && status != 'negotiating')) {
                return const Center(child: Text("You can't accept offers for this order."));
              }

              List<dynamic> requests = List.from(orderData['requests'] ?? []);

              Map<String, List<dynamic>> requestsByDeliverer = {};
              for (var req in requests) {
                String key = req['isCounter'] == true ? user.uid : req['delivererId'];
                if (!requestsByDeliverer.containsKey(key)) {
                  requestsByDeliverer[key] = [];
                }
                requestsByDeliverer[key]!.add(req);
              }

              if (requests.isEmpty) {
                return const Center(child: Text("No offers yet. Check back soon!"));
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Select a courier",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: ListView.builder(
                      itemCount: requestsByDeliverer.length,
                      itemBuilder: (context, index) {
                        String delivererId = requestsByDeliverer.keys.elementAt(index);
                        List<dynamic> delivererRequests = requestsByDeliverer[delivererId]!;
                        return _buildDelivererSection(delivererId, delivererRequests, user.uid);
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDelivererSection(String delivererId, List<dynamic> requests, String senderId) {
    dynamic latestRequest = requests.reduce((a, b) =>
    (a['timestamp'] as Timestamp).seconds > (b['timestamp'] as Timestamp).seconds ? a : b
    );

    bool isCounter = latestRequest['isCounter'] == true;
    bool isSender = delivererId == senderId;

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(isSender ? latestRequest['originalDelivererId'] : delivererId).get(),
      builder: (context, userSnapshot) {
        String courierName = isSender ? "You" : "Courier";
        if (!isSender && userSnapshot.hasData && userSnapshot.data!.exists) {
          final userData = userSnapshot.data!.data() as Map<String, dynamic>;
          courierName = userData['name'] ?? 'Courier';
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    isSender
                        ? const CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.blue,
                      child: Icon(Icons.person, color: Colors.white),
                    )
                        : const CircleAvatar(
                      radius: 20,
                      child: Icon(Icons.person, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      courierName,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    if (isCounter) const SizedBox(width: 8),
                    if (isCounter) Chip(
                      label: Text("Counter Offer", style: TextStyle(color: Colors.blue)),
                      backgroundColor: Colors.blue.withOpacity(0.1),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildNegotiationHistory(requests, senderId),
                const SizedBox(height: 16),
                _buildActionButtons(latestRequest, delivererId, senderId),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNegotiationHistory(List<dynamic> requests, String senderId) {
    List<Widget> historyItems = [];

    requests.sort((a, b) =>
        (a['timestamp'] as Timestamp).seconds.compareTo((b['timestamp'] as Timestamp).seconds)
    );

    for (int i = 0; i < requests.length; i++) {
      dynamic req = requests[i];
      bool isCounter = req['isCounter'] == true;
      String from = isCounter ? "You" : "Courier";
      String price = "\$${req['proposedPrice'].toStringAsFixed(2)}";

      historyItems.add(
        Row(
          children: [
            Text(from, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Text("offered $price"),
          ],
        ),
      );

      if (req['message'] != null && req['message'].isNotEmpty) {
        historyItems.add(
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 4, bottom: 8),
            child: Text(
              '"${req['message']}"',
              style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: historyItems,
    );
  }

  Widget _buildActionButtons(dynamic latestRequest, String delivererId, String senderId) {
    String status = latestRequest['status'];
    bool isCounter = latestRequest['isCounter'] == true;
    bool isSender = delivererId == senderId;

    if (status == 'accepted' || status == 'rejected') {
      return Text(
        status == 'accepted' ? "Accepted" : "Rejected",
        style: TextStyle(
          color: status == 'accepted' ? Colors.green : Colors.red,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    if (isCounter) {
      return const Text("Waiting for courier response...", style: TextStyle(color: Colors.orange));
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => _declineOffer(latestRequest['id']),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text("Decline"),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: OutlinedButton(
            onPressed: () => _showCounterOfferDialog(latestRequest),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text("Counter"),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton(
            onPressed: () => _acceptOffer(latestRequest),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text("Accept", style: TextStyle(color: Colors.white)),
          ),
        ),
      ],
    );
  }

  void _showCounterOfferDialog(dynamic originalRequest) {
    _counterPriceController.text = (originalRequest['proposedPrice'] as num).toDouble().toString();
    _counterMessageController.text = "";
    _counteringRequestId = originalRequest['id'];

    showModalBottomSheet(
      context: context,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Counter Offer", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextField(
                controller: _counterPriceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: "Price (\$)",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _counterMessageController,
                decoration: const InputDecoration(
                  labelText: "Message (optional)",
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _submitCounterOffer(originalRequest);
                      },
                      child: const Text("Send Counter"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _submitCounterOffer(dynamic originalRequest) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final priceText = _counterPriceController.text.trim();
    if (priceText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter a price")));
      return;
    }

    final price = double.tryParse(priceText);
    if (price == null || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid price")));
      return;
    }

    if (price >= originalRequest['proposedPrice']) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Counter must be lower than original offer")));
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).update({
        'requests': FieldValue.arrayUnion([
          {
            'id': DateTime.now().millisecondsSinceEpoch.toString(),
            'delivererId': user.uid,
            'originalDelivererId': originalRequest['delivererId'],
            'proposedPrice': price,
            'message': _counterMessageController.text.trim(),
            'timestamp': FieldValue.serverTimestamp(),
            'status': 'pending',
            'isCounter': true,
            'originalRequestId': originalRequest['id'],
          }
        ]),
        'status': 'negotiating',
      });

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Counter offer sent!")));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to send counter")));
    }
  }

  Future<void> _acceptOffer(dynamic offer) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFunctions.instance
          .httpsCallable('acceptOffer')
          .call({
        'orderId': widget.orderId,
        'requestId': offer['id'],
      });

      Navigator.pushNamed(context, '/payments', arguments: {
        'orderId': widget.orderId,
        'amount': offer['proposedPrice'],
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to accept offer: ${_extractErrorMessage(e)}"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _declineOffer(String offerId) async {
    try {
      DocumentSnapshot orderDoc = await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).get();
      List<dynamic> requests = List.from(orderDoc.get('requests') ?? []);

      for (int i = 0; i < requests.length; i++) {
        if (requests[i]['id'] == offerId) {
          requests[i]['status'] = 'rejected';
          break;
        }
      }

      await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).update({
        'requests': requests,
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to decline offer")));
    }
  }

  String _extractErrorMessage(Object e) {
    if (e is FirebaseFunctionsException) {
      return e.message ?? 'Unknown error';
    }
    return e.toString();
  }
}