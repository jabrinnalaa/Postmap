// lib/utils/error_handler.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';

void handleFirebaseException(FirebaseAuthException e) {
  String message;
  switch (e.code) {
    case 'invalid-email':
      message = 'The email address is not valid.';
    case 'user-disabled':
      message = 'This user has been disabled.';
    case 'user-not-found':
      message = 'No user found with this email.';
    case 'wrong-password':
      message = 'Incorrect password. Please try again.';
    case 'email-already-in-use':
      message = 'An account already exists with this email.';
    case 'operation-not-allowed':
      message = 'Operation not allowed. Please contact support.';
    case 'weak-password':
      message = 'Password is too weak. Use at least 6 characters.';
    default:
      message = 'An unknown error occurred. Please try again.';
  }
  Fluttertoast.showToast(msg: message);
}

void showErrorMessage(BuildContext context, String message) {
  Fluttertoast.showToast(
    msg: message,
    toastLength: Toast.LENGTH_LONG,
    gravity: ToastGravity.BOTTOM,
    backgroundColor: Colors.red,
    textColor: Colors.white,
  );
}

void showSuccessMessage(BuildContext context, String message) {
  Fluttertoast.showToast(
    msg: message,
    toastLength: Toast.LENGTH_SHORT,
    gravity: ToastGravity.BOTTOM,
    backgroundColor: Colors.green,
    textColor: Colors.white,
  );
}