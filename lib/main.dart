// lib/main.dart

import 'dart:async';
import 'package:delivery/screens/help_support_screen.dart';
import 'package:delivery/screens/notifications_screen.dart';
import 'package:delivery/screens/order_confirmed_screen.dart';
import 'package:delivery/screens/splash_screen.dart';
import 'package:delivery/screens/delivery_profile_screen.dart';
import 'package:delivery/screens/saved_addresses_screen.dart';
import 'package:delivery/screens/create_address_screen.dart';
import 'package:delivery/screens/friend_requests_screen.dart';
import 'package:delivery/screens/withdrawal_screen.dart';
import 'package:delivery/services/auth_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'models/offer_model.dart';
import 'theme/app_theme.dart';
import 'services/notification_service.dart';

import 'screens/login_method_screen.dart';
import 'screens/phone_login_screen.dart';
import 'screens/location_permission_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/sender_home_screen.dart';
import 'screens/delivery_home_screen.dart';
import 'screens/delivery_setup_screen.dart';
import 'screens/pending_approval_screen.dart';
import 'screens/create_order_screen.dart';
import 'screens/looking_for_courier_screen.dart';
import 'screens/pick_courier_screen.dart';
import 'screens/sender_orders_screen.dart';
import 'screens/order_history_screen.dart';
import 'screens/my_orders_screen.dart';
import 'screens/delivery_orders_screen.dart';
import 'screens/order_tracking_screen.dart';
import 'screens/pickup_code_screen.dart';
import 'screens/verification_code_screen.dart';
import 'screens/safety_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/payments_screen.dart';
import 'screens/earnings_screen.dart';
import 'screens/delivery_request_screen.dart';
import 'screens/delivery_request_details_screen.dart';
import 'screens/delivery_history_screen.dart';
import 'screens/google_login_screen.dart';
import 'screens/review_screen.dart';
import 'screens/confirm_info_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await NotificationService().init();
  final authService = AuthService();
  await authService.initGoogleSignIn();
  runApp(MyApp(authService: authService));
}

class MyApp extends StatelessWidget {
  final AuthService authService;
  const MyApp({super.key, required this.authService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fast & Fair',
      theme: getAppTheme(),
      debugShowCheckedModeBanner: false,
      home:const SplashScreen(),
      routes: {
        '/login': (context) => const LoginMethodScreen(),
        '/phone-login': (context) => const PhoneLoginScreen(),
        '/google-login': (context) => GoogleLoginScreen(authService: authService),
        '/location-permission': (context) => const LocationPermissionScreen(),
        '/role-selection': (context) => const RoleSelectionScreen(),
        '/confirm-info': (context) => const ConfirmInfoScreen(),
        '/help-support': (context) => HelpSupportScreen(), // ← ADD THIS
        // Sender Flow
        '/sender-home': (context) => const SenderHomeScreen(),
        '/create-order': (context) => const CreateOrderScreen(),
        '/saved-addresses': (context) => const SavedAddressesScreen(),
        '/create-address': (context) => const CreateAddressScreen(),
        '/looking-for-courier': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
          return LookingForCourierScreen(
            orderId: args['orderId'] as String,
            pickupAddress: args['pickupAddress'] as String,
            dropAddress: args['dropAddress'] as String,
            pickupLocation: args['pickupLocation'] as LatLng?,
            dropoffLocation: args['dropoffLocation'] as LatLng?,
            notes: args['notes'] as String,
            specialRequest: args['specialRequest'] as String,
            expiryMinutes: args['expiryMinutes'] as int,
            initialPrice: args['initialPrice'] as double,
          );
        },
        '/pick-courier': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as String;
          return PickCourierScreen(orderId: args);
        },
        '/order-confirmed': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
          return OrderConfirmedScreen(
            orderId: args['orderId'] as String,
            pickupCode: args['pickupCode'] as String,
            paymentMethod: args['paymentMethod'] as String,
          );
        },
        '/review-order': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
          return ReviewScreen(
            orderId: args['orderId'],
            acceptedOffer: args['offer'] as OfferModel,
          );
        },
        '/sender-orders': (context) => const SenderOrdersScreen(),
        '/order-history': (context) => const OrderHistoryScreen(),
        '/my-orders': (context) => const MyOrdersScreen(),
        '/friends': (context) => const FriendsScreen(),
        '/friend-requests': (context) => const FriendRequestsScreen(),
        '/payments': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
          return PaymentsScreen(
            orderId: args['orderId'],
            amount: args['amount'],
          );
        },

        // Delivery Flow
        '/delivery-home': (context) => const DeliveryHomeScreen(),
        '/delivery-setup': (context) => const DeliverySetupScreen(),
        '/delivery-orders': (context) => const DeliveryOrdersScreen(),
        '/pending-approval': (context) => const PendingApprovalScreen(),
        '/delivery-history': (context) => const DeliveryHistoryScreen(),
        '/delivery-request': (context) => const DeliveryRequestScreen(),
        '/delivery-request-details': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as String;
          return DeliveryRequestDetailsScreen(orderId: args);
        },
        '/earnings': (context) => const EarningsScreen(),
        '/withdrawal': (context) => const WithdrawalScreen(),
        '/delivery-profile': (context) => const DeliveryProfileScreen(),

        '/order-tracking': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as String;
          return OrderTrackingScreen(orderId: args);
        },
        '/pickup-code': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as String;
          return PickupCodeScreen(orderId: args);
        },
        '/verification-code': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, String>;
          return VerificationCodeScreen(
            mode: args['mode']!,
            orderId: args['orderId']!,
          );
        },

        '/safety': (context) => const SafetyScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/notifications': (context) => const NotificationsScreen(),
      },
    );
  }
}