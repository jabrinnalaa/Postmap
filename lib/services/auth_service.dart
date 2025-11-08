// lib/services/auth_service.dart

import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const String _webClientId =
      '1033841046067-t0lt4bdp3q3pr6oim7uipu10s1hibnkb.apps.googleusercontent.com';

  Future<void> initGoogleSignIn() async {
    await GoogleSignIn.instance.initialize(
      clientId: _webClientId,
      serverClientId: _webClientId,
    );
  }

  Stream<User?> get userChanges => _auth.authStateChanges();

  Future<void> _saveFcmToken(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _firestore.collection('users').doc(uid).set(
          {'fcmToken': token},
          SetOptions(merge: true),
        );
        if (kDebugMode) print("FCM Token saved for user: $uid");
      }
    } catch (e) {
      if (kDebugMode) print("Failed to save FCM token: $e");
    }
  }

  // ✅ Sign Up with Email/Password
  Future<User?> signUp({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = userCredential.user;

      if (user != null) {
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'name': name,
          'email': email,
          'phoneNumber': phone,
          'profileImageUrl': '',
          'role': 'sender',
          'isApproved': false,
          'createdAt': FieldValue.serverTimestamp(),
          'lastLoginAt': FieldValue.serverTimestamp(),
          'savedAddresses': [],
          'friends': [],
          'earningsBalance': 0.0,
          'totalEarned': 0.0,
          'stripeAccountId': null,
          'paypalEmail': null,
          'payoutMethod': null,
          'fcmToken': null,
        });

        await _saveFcmToken(user.uid);
        if (kDebugMode) print("✅ User signed up: ${user.uid}");
        return user;
      }
      return null;
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) print("Firebase sign up error: ${e.code} - ${e.message}");
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      if (kDebugMode) print("General sign up error: $e");
      rethrow;
    }
  }

  // ✅ Sign In with Email/Password
  Future<User?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = userCredential.user;

      if (user != null) {
        await _saveFcmToken(user.uid);
        if (kDebugMode) print("✅ Signed in: ${user.uid}");
        return user;
      }
      return null;
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) print("Firebase sign in error: ${e.code} - ${e.message}");
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      if (kDebugMode) print("General sign in error: $e");
      rethrow;
    }
  }

  // ✅ GOOGLE SIGN-IN — FULLY COMPATIBLE WITH v7.2.0
  Future<User?> signInWithGoogle() async {
    final completer = Completer<User?>();
    late StreamSubscription subscription;

    // ✅ 1. SET UP LISTENER FIRST (before authenticate)
    subscription = GoogleSignIn.instance.authenticationEvents.listen(
          (event) async {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          final googleUser = event.user;
          if (googleUser == null) {
            completer.complete(null);
            await subscription.cancel();
            return;
          }

          try {
            final googleAuth = await googleUser.authentication;
            final idToken = googleAuth.idToken;
            if (idToken == null) {
              throw Exception("Missing ID token");
            }

            final credential = GoogleAuthProvider.credential(idToken: idToken);
            final userCredential = await _auth.signInWithCredential(credential);
            final user = userCredential.user;

            if (user != null) {
              final userRef = _firestore.collection('users').doc(user.uid);
              final doc = await userRef.get();

              if (!doc.exists) {
                await userRef.set({
                  'uid': user.uid,
                  'name': googleUser.displayName ?? user.displayName ?? 'Google User',
                  'email': googleUser.email ?? user.email ?? '',
                  'phoneNumber': '',
                  'profileImageUrl': googleUser.photoUrl ?? user.photoURL ?? '',
                  'role': 'sender',
                  'isApproved': false,
                  'createdAt': FieldValue.serverTimestamp(),
                  'lastLoginAt': FieldValue.serverTimestamp(),
                  'savedAddresses': [],
                  'friends': [],
                  'earningsBalance': 0.0,
                  'totalEarned': 0.0,
                  'stripeAccountId': null,
                  'paypalEmail': null,
                  'payoutMethod': null,
                  'fcmToken': null,
                });
              } else {
                await userRef.update({
                  'name': googleUser.displayName ?? user.displayName,
                  'email': googleUser.email ?? user.email,
                  'profileImageUrl': googleUser.photoUrl ?? user.photoURL,
                  'lastLoginAt': FieldValue.serverTimestamp(),
                });
              }

              await _saveFcmToken(user.uid);
              if (kDebugMode) print('✅ Google login: ${user.displayName ?? user.email}');
              completer.complete(user);
            } else {
              completer.complete(null);
            }
          } catch (e) {
            completer.completeError(e);
          }
          await subscription.cancel();
        } else if (event is GoogleSignInAuthenticationEventSignOut) {
          completer.complete(null);
          await subscription.cancel();
        }
      },
      onError: (error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
          subscription.cancel();
        }
      },
    );

    try {
      // ✅ 2. NOW trigger sign-in
      await GoogleSignIn.instance.authenticate();
    } catch (e) {
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      await subscription.cancel();
      rethrow;
    }

    // ✅ 3. Wait up to 30 seconds for result
    try {
      return await completer.future.timeout(const Duration(seconds: 30));
    } catch (e) {
      await subscription.cancel();
      if (kDebugMode) print("Google Sign-In timeout: $e");
      rethrow;
    }
  }
  // ✅ Phone Sign-In (with SMS code input placeholder)
  Future<User?> signInWithPhone(String phoneNumber) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _auth.signInWithCredential(credential);
        },
        verificationFailed: (FirebaseAuthException e) {
          throw Exception("Verification failed: ${e.message}");
        },
        codeSent: (String verificationId, int? resendToken) async {
          final smsCode = await _showSmsCodeDialog();
          final credential = PhoneAuthProvider.credential(
            verificationId: verificationId,
            smsCode: smsCode,
          );
          await _auth.signInWithCredential(credential);
        },
        codeAutoRetrievalTimeout: (String verificationId) {},
        timeout: const Duration(seconds: 60),
      );

      final user = _auth.currentUser;
      if (user != null) {
        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        if (!userDoc.exists) {
          // New user — let UI handle profile confirmation
          return user;
        }
        await _saveFcmToken(user.uid);
        return user;
      }
      return null;
    } catch (e) {
      if (kDebugMode) print("❌ Phone Sign-In error: $e");
      rethrow;
    }
  }

  // Replace this with real UI (e.g., AlertDialog with TextField)
  Future<String> _showSmsCodeDialog() async {
    // In production, show a dialog and return user input
    throw UnimplementedError('Implement SMS code input UI');
  }

  // ✅ Sign Out (Google + Firebase)
  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.disconnect(); // v7+ uses disconnect()
      await _auth.signOut();
      if (kDebugMode) print('✅ User signed out');
    } catch (e) {
      if (kDebugMode) print('❌ Sign-out error: $e');
      rethrow;
    }
  }

  // ✅ Get current user
  User? getCurrentUser() => _auth.currentUser;

  // ✅ Password reset
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      if (kDebugMode) print('✅ Password reset email sent to: $email');
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) print('Password reset error: ${e.code} - ${e.message}');
      throw Exception(_mapAuthError(e.code));
    } catch (e) {
      if (kDebugMode) print('General reset error: $e');
      rethrow;
    }
  }

  // ✅ Map Firebase errors to user-friendly messages
  String _mapAuthError(String errorCode) {
    switch (errorCode) {
      case 'invalid-email': return 'The email address is not valid.';
      case 'user-disabled': return 'This user has been disabled.';
      case 'user-not-found': return 'No user found with this email.';
      case 'wrong-password': return 'Incorrect password. Please try again.';
      case 'email-already-in-use': return 'An account already exists with this email.';
      case 'operation-not-allowed': return 'Operation not allowed. Please contact support.';
      case 'weak-password': return 'Password is too weak. Use at least 6 characters.';
      default: return 'An unknown error occurred. Please try again.';
    }
  }
}