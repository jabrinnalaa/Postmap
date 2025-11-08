// lib/screens/looking_for_courier_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:async';
import '../models/order_model.dart';
import '../models/offer_model.dart';

class LookingForCourierScreen extends StatefulWidget {
  final String orderId;
  final String pickupAddress;
  final String dropAddress;
  final LatLng? pickupLocation;
  final LatLng? dropoffLocation;
  final String notes;
  final String specialRequest;
  final int expiryMinutes;
  final double initialPrice;

  const LookingForCourierScreen({
    super.key,
    required this.orderId,
    required this.pickupAddress,
    required this.dropAddress,
    this.pickupLocation,
    this.dropoffLocation,
    required this.notes,
    required this.specialRequest,
    required this.expiryMinutes,
    required this.initialPrice,
  });

  @override
  State<LookingForCourierScreen> createState() => _LookingForCourierScreenState();
}

class _LookingForCourierScreenState extends State<LookingForCourierScreen> {
  late Stream<DocumentSnapshot> _orderStream;
  late Stream<QuerySnapshot> _offersStream;
  OfferModel? _currentPopupOffer;
  Timer? _offerExpiryTimer;
  int _countdownSeconds = 20;

  @override
  void initState() {
    super.initState();
    _orderStream = FirebaseFirestore.instance.collection('orders').doc(widget.orderId).snapshots();
    _offersStream = FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .collection('offers')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  @override
  void dispose() {
    _offerExpiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _acceptOffer(OfferModel offer) async {
    _offerExpiryTimer?.cancel();
    _currentPopupOffer = null;
    if (!mounted) return;

    try {
      Navigator.pushNamed(
        context,
        '/confirm-order',
        arguments: {
          'orderId': widget.orderId,
          'offer': offer,
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to proceed: $e")));
    }
  }

  Future<void> _declineOffer(OfferModel offer) async {
    _offerExpiryTimer?.cancel();
    setState(() => _currentPopupOffer = null);
    try {
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .collection('offers')
          .doc(offer.offerId)
          .delete();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to decline offer")));
    }
  }

  Future<void> _autoRejectOffer(OfferModel offer) async {
    final doc = await FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .collection('offers')
        .doc(offer.offerId)
        .get();

    if (doc.exists && !(doc.data()?['isAccepted'] ?? false)) {
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .collection('offers')
          .doc(offer.offerId)
          .delete();
    }
    if (mounted) setState(() => _currentPopupOffer = null);
  }

  void _showOfferPopup(OfferModel offer) {
    _offerExpiryTimer?.cancel();
    setState(() {
      _currentPopupOffer = offer;
      _countdownSeconds = 20;
    });

    // Start countdown
    _offerExpiryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdownSeconds <= 0) {
        timer.cancel();
        _autoRejectOffer(offer);
      } else {
        if (mounted) {
          setState(() {
            _countdownSeconds--;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Looking for Couriers"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _currentPopupOffer != null
          ? _buildOfferPopup(_currentPopupOffer!)
          : _buildMainContent(),
    );
  }

  Widget _buildMainContent() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Waiting for couriers...", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),

          StreamBuilder<DocumentSnapshot>(
            stream: _orderStream,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) return const CircularProgressIndicator();
              if (!snap.hasData || !snap.data!.exists) {
                return _buildErrorMessage("Order not found");
              }
              OrderModel order = OrderModel.fromJson(snap.data!.data() as Map<String, dynamic>);
              if (order.status != 'posted') {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _handleOrderStatusChange(order.status);
                });
                return const SizedBox();
              }
              String timeRemaining = _getTimeRemaining(order.expiresAt);
              return Text("Expires in: $timeRemaining", style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold));
            },
          ),
          const SizedBox(height: 16),

          const Text("Offers received:", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),

          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _offersStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.hourglass_empty, size: 60, color: Colors.orange),
                        const SizedBox(height: 16),
                        Text("No offers yet. Couriers will see your request soon!"),
                      ],
                    ),
                  );
                }

                List<OfferModel> offers = snapshot.data!.docs
                    .map((doc) => OfferModel.fromJson(doc.data() as Map<String, dynamic>))
                    .toList();

                if (_currentPopupOffer == null && offers.isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _currentPopupOffer == null) {
                      _showOfferPopup(offers.first);
                    }
                  });
                }

                return ListView.builder(
                  itemCount: offers.length,
                  itemBuilder: (context, index) {
                    return _buildOfferCard(offers[index]);
                  },
                );
              },
            ),
          ),

          StreamBuilder<DocumentSnapshot>(
            stream: _orderStream,
            builder: (context, snap) {
              if (!snap.hasData || !snap.data!.exists) return const SizedBox();
              OrderModel order = OrderModel.fromJson(snap.data!.data() as Map<String, dynamic>);
              return Card(
                margin: const EdgeInsets.only(top: 16),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("From: ${order.pickupAddress.split(',').first}"),
                      Text("To: ${order.dropAddress.split(',').first}"),
                      Text("Your price: \$${order.estimatedPrice?.toStringAsFixed(2) ?? '0.00'}"),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOfferPopup(OfferModel offer) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(offer.deliveryManId).get(),
      builder: (context, userSnapshot) {
        String courierName = "Courier";
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          courierName = (userSnapshot.data!.data() as Map<String, dynamic>)['name'] ?? 'Courier';
        }

        double priceDiff = offer.price - widget.initialPrice;
        String diffText = priceDiff >= 0
            ? "+\$${priceDiff.toStringAsFixed(2)}"
            : "−\$${(-priceDiff).toStringAsFixed(2)}";

        return Stack(
          children: [
            Container(color: Colors.black54),
            Center(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("New Offer!", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Text("From: ${widget.pickupAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text("To: ${widget.dropAddress.split(',').first}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Row(
                      children: [const Icon(Icons.person, color: Colors.grey), const SizedBox(width: 8), Text(courierName)],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Your price:", style: TextStyle(color: Colors.grey)),
                        Text("\$${widget.initialPrice.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Offer (${diffText}):", style: const TextStyle(color: Colors.grey)),
                        Text("\$${offer.price.toStringAsFixed(2)}", style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: priceDiff < 0 ? Colors.green : Colors.orange,
                        )),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (offer.message.isNotEmpty) ...[
                      const Text("Message:", style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(offer.message),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      "Auto-decline in: $_countdownSeconds s",
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _declineOffer(offer),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.grey),
                            child: const Text("Decline", style: TextStyle(color: Colors.white)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _acceptOffer(offer),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                            child: const Text("Accept", style: TextStyle(color: Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOfferCard(OfferModel offer) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(offer.deliveryManId).get(),
      builder: (context, userSnapshot) {
        String courierName = "Courier";
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          courierName = (userSnapshot.data!.data() as Map<String, dynamic>)['name'] ?? 'Courier';
        }
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text("\$${offer.price.toStringAsFixed(2)} • $courierName"),
            subtitle: Text(offer.message),
            trailing: ElevatedButton(
              onPressed: () => _acceptOffer(offer),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
              child: const Text("Accept", style: TextStyle(color: Colors.white, fontSize: 12)),
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorMessage(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cancel, size: 60, color: Colors.grey),
          const SizedBox(height: 16),
          Text(message),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Back to Home"),
          ),
        ],
      ),
    );
  }

  void _handleOrderStatusChange(String status) {
    String msg = status == 'accepted' ? "Courier accepted!" : "Order expired.";
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    Future.delayed(const Duration(seconds: 2), () => Navigator.pop(context));
  }

  String _getTimeRemaining(DateTime? expiresAt) {
    if (expiresAt == null) return "Unknown";
    Duration rem = expiresAt.difference(DateTime.now());
    if (rem.isNegative) return "Expired";
    return "${rem.inMinutes}m ${rem.inSeconds % 60}s";
  }
}