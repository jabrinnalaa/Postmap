// 🔌 Imports (v2 style)
const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { onRequest } = require("firebase-functions/v2/https");
const { logger } = require("firebase-functions/v2");
const admin = require("firebase-admin");
const Stripe = require("stripe");
const geofire = require("geofire-common");

// 🔐 Initialize Firebase Admin SDK
admin.initializeApp();

const db = admin.firestore();
const messaging = admin.messaging();

// 💳 Stripe (optional — included for completeness)
const stripe = new Stripe(
  "sk_test_51QxqPqJkt6kLFIzL3ASoSHF5V7g3E3w6uJVZw4cbZcpatfyhgnuYBqEq4QNlidmlEzRa1mUTyuo9L4WcO1ujcfgg00JELIS7Xn"
);

// ✅ Stripe PaymentIntent (optional)
exports.createPaymentIntent = onRequest(async (req, res) => {
  try {
    const { amount, currency, orderId } = req.body;
    const paymentIntent = await stripe.paymentIntents.create({
      amount: Math.round(amount * 100),
      currency,
      description: `Order #${orderId}`,
      automatic_payment_methods: { enabled: true },
    });
    res.status(200).send({ clientSecret: paymentIntent.client_secret });
  } catch (error) {
    logger.error("Stripe error:", error);
    res.status(500).send({ error: error.message });
  }
});

// 🔔 Helper: Notify nearby delivery agents for a given order
async function notifyNearbyDeliveryAgents(orderId, order, eventType = 'created') {
  const pickupLat = order.pickupLatitude;
  const pickupLng = order.pickupLongitude;
  if (pickupLat == null || pickupLng == null) {
    logger.warn(`Order ${orderId} missing pickup coordinates`);
    return;
  }

  const center = [pickupLat, pickupLng];
  const radiusInM = 10000; // 10 km
  const bounds = geofire.geohashQueryBounds(center, radiusInM);

  const promises = [];
  for (const b of bounds) {
    const q = db
      .collection('users')
      .where('role', '==', 'delivery')
      .where('isApproved', '==', true)
      .where('lastKnownLatitude', '>=', b[0][0])
      .where('lastKnownLatitude', '<=', b[1][0])
      .where('lastKnownLongitude', '>=', b[0][1])
      .where('lastKnownLongitude', '<=', b[1][1]);
    promises.push(q.get());
  }

  const snapshots = await Promise.all(promises);
  const tokens = new Set();
  const userIds = new Set();

  for (const snap of snapshots) {
    for (const doc of snap.docs) {
      const user = doc.data();
      const lat = user.lastKnownLatitude;
      const lng = user.lastKnownLongitude;
      if (lat != null && lng != null) {
        const distanceInKm = geofire.distanceBetween([lat, lng], center);
        if (distanceInKm <= 10 && user.fcmToken) {
          tokens.add(user.fcmToken);
          userIds.add(doc.id);
        }
      }
    }
  }

  if (tokens.size === 0) {
    logger.info(`No nearby delivery agents for order ${orderId}`);
    return;
  }

  let title, body;
  if (eventType === 'price_update') {
    const beforePrice = order._beforePrice ?? 0;
    const afterPrice = order.finalPrice ?? order.estimatedPrice ?? 0;
    const diff = afterPrice - beforePrice;
    const diffText = diff >= 0 ? `(+${diff.toFixed(2)})` : `(${diff.toFixed(2)})`;
    title = "💰 Order Price Increased!";
    body = `New offer: $${afterPrice.toFixed(2)} ${diffText}. Check it out!`;
  } else {
    title = "🆕 New Delivery Request!";
    body = "A new order is available near you.";
  }

  const message = {
    notification: { title, body },
    data: {
      orderId,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
      eventType,
    },
    tokens: Array.from(tokens),
  };

  await messaging.sendMulticast(message);
  logger.info(`Notified ${tokens.size} delivery agents for order ${orderId} (event: ${eventType})`);

  // ✅ Save in-app notifications
  const savePromises = [];
  for (const userId of userIds) {
    savePromises.push(
      db.collection('users').doc(userId).collection('notifications').add({
        title,
        body,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        read: false,
        data: { orderId, type: eventType }
      })
    );
  }
  await Promise.all(savePromises);
}

// 🔔 TRIGGER: New order created → Notify nearby delivery agents
exports.onOrderCreated = onDocumentCreated("orders/{orderId}", async (event) => {
  const order = event.data?.data();
  if (!order || order.status !== 'posted') return;
  await notifyNearbyDeliveryAgents(event.params.orderId, order, 'created');
});

// 🔔 TRIGGER: Order updated → Check for price change (while status = 'posted')
exports.onOrderPriceUpdated = onDocumentUpdated("orders/{orderId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  const orderId = event.params.orderId;

  // Only consider orders still in "posted" state
  if (!after || after.status !== 'posted') return;

  // Skip unless price changed
  const beforePrice = before?.finalPrice ?? before?.estimatedPrice ?? 0;
  const afterPrice = after.finalPrice ?? after.estimatedPrice ?? 0;
  if (beforePrice === afterPrice) return;

  // Inject _beforePrice for notification helper (not saved to DB)
  const orderWithBefore = { ...after, _beforePrice: beforePrice };
  await notifyNearbyDeliveryAgents(orderId, orderWithBefore, 'price_update');
});

// 🔔 TRIGGER: Order status changes → Notify involved parties (sender/deliverer)
exports.onOrderStatusChanged = onDocumentUpdated("orders/{orderId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();

  if (!before || !after || before.status === after.status) return;
  const orderId = event.params.orderId;

  // 🟢 Confirmed → notify delivery person
  if (before.status === 'accepted' && after.status === 'payment_confirmed') {
    const delivererId = after.delivererId;
    if (delivererId) {
      const userDoc = await db.collection('users').doc(delivererId).get();
      const fcmToken = userDoc.get('fcmToken');
      const paymentLabel = after.paymentMethod === 'cash' ? 'Cash on Delivery' : 'Paid Online';

      if (fcmToken) {
        await messaging.send({
          token: fcmToken,
          notification: { title: "Order Confirmed!", body: `Payment: ${paymentLabel}` },
          data: { orderId, click_action: "FLUTTER_NOTIFICATION_CLICK" },
        });
      }

      await db.collection('users').doc(delivererId).collection('notifications').add({
        title: "Order Confirmed!",
        body: `Payment: ${paymentLabel}`,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        read: false,
        data: { orderId, type: 'order_confirmed' }
      });
    }
  }

  // 📦 Picked up → notify sender
  if (before.status === 'payment_confirmed' && after.status === 'picked') {
    const senderId = after.senderId;
    const userDoc = await db.collection('users').doc(senderId).get();
    const fcmToken = userDoc.get('fcmToken');

    if (fcmToken) {
      await messaging.send({
        token: fcmToken,
        notification: { title: "Order Picked Up", body: "Your delivery is on the way!" },
        data: { orderId, click_action: "FLUTTER_NOTIFICATION_CLICK" },
      });
    }

    await db.collection('users').doc(senderId).collection('notifications').add({
      title: "Order Picked Up",
      body: "Your delivery is on the way!",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      read: false,
      data: { orderId, type: 'order_picked_up' }
    });
  }

  // ✅ Delivered → notify sender
  if (before.status === 'picked' && after.status === 'delivered') {
    const senderId = after.senderId;
    const userDoc = await db.collection('users').doc(senderId).get();
    const fcmToken = userDoc.get('fcmToken');

    if (fcmToken) {
      await messaging.send({
        token: fcmToken,
        notification: { title: "Order Delivered!", body: "Thank you for using our service!" },
        data: { orderId, click_action: "FLUTTER_NOTIFICATION_CLICK" },
      });
    }

    await db.collection('users').doc(senderId).collection('notifications').add({
      title: "Order Delivered!",
      body: "Thank you for using our service!",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      read: false,
      data: { orderId, type: 'order_delivered' }
    });
  }
});