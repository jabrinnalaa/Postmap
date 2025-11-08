// lib/utils/order_helpers.dart
import '../models/order_model.dart';

bool isOrderExpired(OrderModel order) {
  if (order.status != 'posted') return false;
  if (order.expiresAt == null) return false;
  return DateTime.now().isAfter(order.expiresAt!);
}

bool isOrderLocked(OrderModel order) {
  return order.delivererId != null && order.status == 'accepted';
}