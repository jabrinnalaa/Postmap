// lib/services/order_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/order_model.dart';
import 'package:uuid/uuid.dart';

class OrderService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Uuid _uuid = const Uuid();

  Future<void> _sendNotification(String userId, String title, String body) async {
    try {
      DocumentSnapshot userDoc = await _firestore.collection('users').doc(userId).get();
      String? token = userDoc.get('fcmToken');

      if (token != null) {
        print("📱 NOTIFICATION: Sending to $userId: $title - $body");
      }
    } catch (e) {
      print("Failed to send notification: $e");
    }
  }

  Future<void> generateInvoice(String orderId) async {
    try {
      DocumentSnapshot orderDoc = await _firestore.collection('orders').doc(orderId).get();
      if (!orderDoc.exists) throw Exception("Order not found");

      final orderData = orderDoc.data() as Map<String, dynamic>;

      String senderName = "Sender";
      String delivererName = "Courier";

      if (orderData['senderId'] != null) {
        DocumentSnapshot senderDoc = await _firestore.collection('users').doc(orderData['senderId']).get();
        if (senderDoc.exists) {
          senderName = senderDoc.get('name') ?? 'Sender';
        }
      }

      if (orderData['delivererId'] != null) {
        DocumentSnapshot delivererDoc = await _firestore.collection('users').doc(orderData['delivererId']).get();
        if (delivererDoc.exists) {
          delivererName = delivererDoc.get('name') ?? 'Courier';
        }
      }

      Map<String, dynamic> invoiceData = {
        'invoiceId': 'inv_${DateTime.now().millisecondsSinceEpoch}',
        'orderId': orderId,
        'date': DateTime.now().toIso8601String(),
        'senderName': senderName,
        'delivererName': delivererName,
        'pickupAddress': orderData['pickupAddress'] ?? '',
        'dropAddress': orderData['dropAddress'] ?? '',
        'distanceKm': orderData['estimatedDistanceKm'] ?? 0.0,
        'basePrice': orderData['finalPrice'] ?? 0.0,
        'platformFee': 0.0,
        'totalPaid': orderData['finalPrice'] ?? 0.0,
        'paymentMethod': orderData['paymentMethod'] ?? 'stripe',
        'transactionId': orderData['transactionId'] ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      };

      await _firestore
          .collection('orders')
          .doc(orderId)
          .collection('invoice')
          .doc('main')
          .set(invoiceData);

    } catch (e) {
      print("Invoice generation error: $e");
      rethrow;
    }
  }

  // Create new order
  Future<void> createOrder(OrderModel order) async {
    try {
      await _firestore.collection('orders').doc(order.orderId).set(order.toJson());
      await _sendNotification(
        order.senderId,
        "Order Posted ",
        "Your order has been posted successfully!",
      );
    } catch (e) {
      rethrow;
    }
  }

  Stream<List<OrderModel>> getSenderOrders(String senderId) {
    return _firestore
        .collection('orders')
        .where('senderId', isEqualTo: senderId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => OrderModel.fromJson(doc.data())).toList());
  }

  Stream<List<OrderModel>> getDeliveryOrders(String delivererId) {
    return _firestore
        .collection('orders')
        .where('delivererId', isEqualTo: delivererId)
        .snapshots()
        .map((snapshot) {
      List<OrderModel> orders = snapshot.docs.map((doc) => OrderModel.fromJson(doc.data())).toList();

      return _firestore
          .collection('orders')
          .where('status', whereIn: ['posted', 'negotiating'])
          .snapshots()
          .map((allSnapshot) {
        for (var doc in allSnapshot.docs) {
          var data = doc.data();
          List<dynamic> requests = List.from(data['requests'] ?? []);
          bool hasPendingOffer = requests.any((r) =>
          (r['delivererId'] == delivererId || r['originalDelivererId'] == delivererId) &&
              r['status'] == 'pending');

          if (hasPendingOffer) {
            orders.add(OrderModel.fromJson(data));
          }
        }
        return orders;
      });
    }).asyncMap((stream) => stream.first);
  }

  Future<void> addOffer(String orderId, String delivererId, double proposedPrice, String message) async {
    try {
      DocumentReference docRef = _firestore.collection('orders').doc(orderId);
      DocumentSnapshot doc = await docRef.get();

      if (!doc.exists) throw Exception("Order not found");

      String requestId = _uuid.v4();

      await docRef.update({
        'requests': FieldValue.arrayUnion([
          {
            'id': requestId,
            'delivererId': delivererId,
            'proposedPrice': proposedPrice,
            'message': message,
            'timestamp': FieldValue.serverTimestamp(),
            'status': 'pending',
            'isCounter': false,
            'originalRequestId': null,
            'originalDelivererId': null,
          }
        ]),
        'status': 'negotiating',
      });

      final orderData = doc.data() as Map<String, dynamic>;
      await _sendNotification(
        orderData['senderId'],
        "NewProposal 💬",
        "You have a new delivery offer for your order!",
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<void> addCounterOffer({
    required String orderId,
    required String senderId,
    required String originalRequestId,
    required String originalDelivererId,
    required double counterPrice,
    required String counterMessage,
  }) async {
    try {
      DocumentReference docRef = _firestore.collection('orders').doc(orderId);
      DocumentSnapshot doc = await docRef.get();

      if (!doc.exists) throw Exception("Order not found");

      String counterId = _uuid.v4();

      await docRef.update({
        'requests': FieldValue.arrayUnion([
          {
            'id': counterId,
            'delivererId': senderId,
            'originalDelivererId': originalDelivererId,
            'proposedPrice': counterPrice,
            'message': counterMessage,
            'timestamp': FieldValue.serverTimestamp(),
            'status': 'pending',
            'isCounter': true,
            'originalRequestId': originalRequestId,
          }
        ]),
        'status': 'negotiating',
      });

      await _sendNotification(
        originalDelivererId,
        "Counter Offer",
        "Sender countered your offer. Check the app!",
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<void> acceptOffer(String orderId, String requestId) async {
    try {
      DocumentReference docRef = _firestore.collection('orders').doc(orderId);
      DocumentSnapshot doc = await docRef.get();

      if (!doc.exists) throw Exception("Order not found");

      Map<String, dynamic> orderData = doc.data() as Map<String, dynamic>;
      List<dynamic> requests = List.from(orderData['requests'] ?? []);

      Map<String, dynamic>? acceptedRequest;
      for (var req in requests) {
        if (req['id'] == requestId) {
          acceptedRequest = req;
          break;
        }
      }

      if (acceptedRequest == null) {
        throw Exception("Request not found");
      }

      String actualDelivererId;
      if (acceptedRequest['isCounter'] == true) {
        actualDelivererId = acceptedRequest['originalDelivererId'] as String;
      } else {
        actualDelivererId = acceptedRequest['delivererId'] as String;
      }

      for (int i = 0; i < requests.length; i++) {
        if (requests[i]['id'] == requestId) {
          requests[i]['status'] = 'accepted';
        } else if (requests[i]['status'] == 'pending') {
          requests[i]['status'] = 'rejected';
        }
      }

      await docRef.update({
        'delivererId': actualDelivererId,
        'status': 'accepted',
        'requests': requests,
        'finalPrice': acceptedRequest['proposedPrice'],
      });

      await _sendNotification(
        actualDelivererId,
        "Offer Accepted 🎉",
        "Great news! Your delivery offer has been accepted.",
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateOrderStatus(String orderId, String newStatus) async {
    try {
      DocumentReference docRef = _firestore.collection('orders').doc(orderId);
      DocumentSnapshot doc = await docRef.get();

      if (!doc.exists) throw Exception("Order not found");

      Map<String, dynamic> orderData = doc.data() as Map<String, dynamic>;
      String senderId = orderData['senderId'];

      await docRef.update({
        'status': newStatus,
      });

      if (newStatus == 'delivered') {
        await generateInvoice(orderId);

        await _sendNotification(
          senderId,
          "Parcel Delivered ",
          "Your parcel has been successfully delivered!",
        );
      } else if (newStatus == 'picked') {
        await _sendNotification(
          senderId,
          "Parcel Picked Up ",
          "Your parcel has been picked up and is on the way!",
        );
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<OrderModel?> getOrderById(String orderId) async {
    try {
      DocumentSnapshot doc = await _firestore.collection('orders').doc(orderId).get();
      if (doc.exists) {
        return OrderModel.fromJson(doc.data() as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }
}