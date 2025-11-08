// lib/screens/phone_login_screen.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  bool _isLoading = false;
  bool _isVerifying = false;
  String _selectedDialCode = '+1';
  String _selectedFlag = '🇺🇸';
  String? _verificationId;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  static const String _ATTEMPT_COUNT_KEY = 'phone_auth_attempt_count';
  static const String _LOCKOUT_TIME_KEY = 'phone_auth_lockout_time';
  static const int MAX_ATTEMPTS = 3;
  static const Duration LOCKOUT_DURATION = Duration(hours: 1);

  final List<Map<String, String>> _countries = [
    {'name': 'United States', 'code': 'US', 'dialCode': '+1', 'flag': '🇺🇸'},
    {'name': 'Egypt', 'code': 'EG', 'dialCode': '+20', 'flag': '🇪🇬'},
    {'name': 'Canada', 'code': 'CA', 'dialCode': '+1', 'flag': '🇨🇦'},
    {'name': 'United Kingdom', 'code': 'GB', 'dialCode': '+44', 'flag': '🇬🇧'},
    {'name': 'Australia', 'code': 'AU', 'dialCode': '+61', 'flag': '🇦🇺'},
    {'name': 'Bangladesh', 'code': 'BD', 'dialCode': '+880', 'flag': '🇧🇩'},
    {'name': 'Germany', 'code': 'DE', 'dialCode': '+49', 'flag': '🇩🇪'},
    {'name': 'France', 'code': 'FR', 'dialCode': '+33', 'flag': '🇫🇷'},
    {'name': 'Mexico', 'code': 'MX', 'dialCode': '+52', 'flag': '🇲🇽'},
    {'name': 'Brazil', 'code': 'BR', 'dialCode': '+55', 'flag': '🇧🇷'},
  ];

  static const String _privacyPolicyUrl = "https://yourdomain.com/privacy-policy";
  static const String _termsOfServiceUrl = "https://yourdomain.com/terms-of-service";

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _launchUrl(String url) async {
    try {
      final uri = Uri.parse(url.trim());
      if (!await launchUrl(uri)) {
        throw Exception('Could not launch URL');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error opening link: $e")),
        );
      }
    }
  }

  String _normalizePhoneNumber(String input, String dialCode) {
    String cleaned = input.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.startsWith('+')) return cleaned;
    String localNumber = cleaned.replaceAll(RegExp(r'^0+'), '');
    return '$dialCode$localNumber';
  }

  bool _isValidPhoneNumber(String localNumber, String dialCode) {
    if (localNumber.isEmpty) return false;
    if (dialCode == '+1') return localNumber.length == 10;
    if (dialCode == '+880') return localNumber.length == 10;
    return localNumber.length >= 6 && localNumber.length <= 15;
  }

  bool _isFormValid() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();

    if (name.isEmpty) return false;
    if (email.isEmpty || !RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email)) return false;
    if (phone.isEmpty) return false;
    final localNumber = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (!_isValidPhoneNumber(localNumber, _selectedDialCode)) return false;
    return true;
  }

  Future<bool> _isLockedOut() async {
    final prefs = await SharedPreferences.getInstance();
    final lockoutTime = prefs.getInt(_LOCKOUT_TIME_KEY);
    if (lockoutTime == null) return false;

    final now = DateTime.now().millisecondsSinceEpoch;
    return (now - lockoutTime) < LOCKOUT_DURATION.inMilliseconds;
  }

  Future<int> _getRemainingLockoutMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    final lockoutTime = prefs.getInt(_LOCKOUT_TIME_KEY);
    if (lockoutTime == null) return 0;

    final elapsed = DateTime.now().millisecondsSinceEpoch - lockoutTime;
    final remainingMs = LOCKOUT_DURATION.inMilliseconds - elapsed;
    return (remainingMs / 60000).ceil();
  }

  Future<void> _recordFailedAttempt() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getInt(_ATTEMPT_COUNT_KEY) ?? 0;
    final newCount = current + 1;

    if (newCount >= MAX_ATTEMPTS) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(_LOCKOUT_TIME_KEY, now);
      await prefs.setInt(_ATTEMPT_COUNT_KEY, 0);
    } else {
      await prefs.setInt(_ATTEMPT_COUNT_KEY, newCount);
    }
  }

  Future<void> _resetAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_ATTEMPT_COUNT_KEY);
    await prefs.remove(_LOCKOUT_TIME_KEY);
  }

  Future<void> _submitForm() async {
    if (_isVerifying) return;

    if (await _isLockedOut()) {
      final minutes = await _getRemainingLockoutMinutes();
      Fluttertoast.showToast(
        msg: "Too many attempts. Please wait $minutes minute${minutes == 1 ? '' : 's'} before trying again.",
        toastLength: Toast.LENGTH_LONG,
        backgroundColor: Colors.orange,
        textColor: Colors.black,
        fontSize: 14.0,
      );
      return;
    }

    if (!_isFormValid()) {
      Fluttertoast.showToast(
        msg: "Please fill all fields correctly.",
        toastLength: Toast.LENGTH_LONG,
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
      return;
    }

    Fluttertoast.showToast(
      msg: "Verifying your number... A security check may appear.",
      toastLength: Toast.LENGTH_LONG,
      backgroundColor: Colors.blue,
      textColor: Colors.white,
    );

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final fullNumber = _normalizePhoneNumber(_phoneController.text.trim(), _selectedDialCode);

    setState(() {
      _isLoading = true;
      _isVerifying = true;
    });

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: fullNumber,
        timeout: const Duration(seconds: 90),
        verificationCompleted: (PhoneAuthCredential credential) async {
          _isVerifying = false;
          await _handleSuccessfulSignIn(credential, name, email, fullNumber);
          await _resetAttempts();
        },
        verificationFailed: (FirebaseAuthException e) {
          if (mounted) {
            setState(() => _isLoading = false);
            _isVerifying = false;
            _recordFailedAttempt();

            String message;
            if (e.code == 'captcha-check-failed') {
              message = "Verification failed. Please complete the CAPTCHA to receive the OTP.";
            } else if (e.code == 'too-many-requests' || e.message?.contains('blocked') == true) {
              message = "Too many attempts. Please wait 1 hour before trying again.";
            } else if (e.code == 'network-request-failed') {
              message = "No internet connection. Please check and try again.";
            } else {
              message = "Verification failed: ${e.message ?? 'Please try again.'}";
            }

            Fluttertoast.showToast(
              msg: message,
              toastLength: Toast.LENGTH_LONG,
              gravity: ToastGravity.BOTTOM,
              backgroundColor: Colors.red,
              textColor: Colors.white,
              fontSize: 14.0,
            );
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          _isVerifying = false;
          if (mounted) {
            setState(() {
              _isLoading = false;
              _verificationId = verificationId;
              _resendCooldown = 90;
              _startCooldownTimer();
            });
            _showOtpDialog(fullNumber, verificationId, name, email);
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _isVerifying = false;
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _isVerifying = false;
        _recordFailedAttempt();
        Fluttertoast.showToast(
          msg: "Unexpected error. Please try again.",
          toastLength: Toast.LENGTH_LONG,
          backgroundColor: Colors.red,
          textColor: Colors.white,
        );
      }
    }
  }

  void _showCountryPicker() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        height: 400,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text("Select Country", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: _countries.length,
                itemBuilder: (context, index) {
                  final country = _countries[index];
                  return ListTile(
                    leading: Text(country['flag']!),
                    title: Text(country['name']!),
                    subtitle: Text(country['dialCode']!),
                    onTap: () {
                      setState(() {
                        _selectedDialCode = country['dialCode']!;
                        _selectedFlag = country['flag']!;
                      });
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showOtpDialog(String phoneNumber, String verificationId, String name, String email) async {
    final TextEditingController otpController = TextEditingController();

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Enter 6-digit Code"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Sent to $phoneNumber"),
            const SizedBox(height: 16),
            TextField(
              controller: otpController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              decoration: const InputDecoration(
                hintText: "123456",
                border: OutlineInputBorder(),
              ),
              autofocus: true,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            if (_resendCooldown > 0)
              Text(
                "⏳ Resend in $_resendCooldown sec",
                style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
              )
            else
              TextButton(
                onPressed: () => _resendCode(phoneNumber),
                child: const Text("Resend Code", style: TextStyle(color: Colors.deepPurple)),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              String otp = otpController.text.trim();
              if (otp.length != 6) {
                Fluttertoast.showToast(
                  msg: "Please enter a 6-digit code",
                  toastLength: Toast.LENGTH_LONG,
                  backgroundColor: Colors.red,
                  textColor: Colors.white,
                );
                return;
              }
              Navigator.pop(context);
              PhoneAuthCredential credential = PhoneAuthProvider.credential(
                verificationId: verificationId,
                smsCode: otp,
              );
              await _handleSuccessfulSignIn(credential, name, email, phoneNumber);
              await _resetAttempts();
            },
            child: const Text("Verify"),
          ),
        ],
      ),
    );
  }

  Future<void> _resendCode(String phoneNumber) async {
    if (_resendCooldown > 0 || _isVerifying) return;

    if (await _isLockedOut()) {
      final minutes = await _getRemainingLockoutMinutes();
      Fluttertoast.showToast(
        msg: "Too many attempts. Please wait $minutes minute${minutes == 1 ? '' : 's'} before trying again.",
        toastLength: Toast.LENGTH_LONG,
        backgroundColor: Colors.orange,
        textColor: Colors.black,
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _isVerifying = true;
    });

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 90),
        verificationCompleted: (PhoneAuthCredential credential) async {
          _isVerifying = false;
          await _handleSuccessfulSignIn(credential, "", "", phoneNumber);
          await _resetAttempts();
        },
        verificationFailed: (FirebaseAuthException e) {
          if (mounted) {
            setState(() => _isLoading = false);
            _isVerifying = false;
            _recordFailedAttempt();

            String message;
            if (e.code == 'captcha-check-failed') {
              message = "Verification failed. Please complete the CAPTCHA to receive the OTP.";
            } else if (e.code == 'too-many-requests') {
              message = "Too many attempts. Please wait 1 hour before trying again.";
            } else {
              message = "Resend failed: ${e.message ?? 'Please try again.'}";
            }

            Fluttertoast.showToast(
              msg: message,
              toastLength: Toast.LENGTH_LONG,
              backgroundColor: Colors.red,
              textColor: Colors.white,
            );
          }
        },
        codeSent: (String newVerificationId, int? resendToken) {
          _isVerifying = false;
          if (mounted) {
            setState(() {
              _isLoading = false;
              _verificationId = newVerificationId;
              _resendCooldown = 90;
              _startCooldownTimer();
            });
            Fluttertoast.showToast(msg: "New code sent!");
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _isVerifying = false;
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _isVerifying = false;
        _recordFailedAttempt();
        Fluttertoast.showToast(
          msg: "Failed to resend code",
          toastLength: Toast.LENGTH_LONG,
          backgroundColor: Colors.red,
          textColor: Colors.white,
        );
      }
    }
  }

  void _startCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendCooldown--;
        if (_resendCooldown <= 0) {
          timer.cancel();
        }
      });
    });
  }

  Future<void> _handleSuccessfulSignIn(
      PhoneAuthCredential credential,
      String name,
      String email,
      String phone,
      ) async {
    if (!mounted) return;

    setState(() => _isLoading = true);
    try {
      UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
      User? user = userCredential.user;

      if (user != null) {
        DocumentSnapshot userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

        if (!userDoc.exists) {
          // ✅ NEW USER: Save basic profile WITHOUT role
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'uid': user.uid,
            'name': name,
            'email': email,
            'phoneNumber': phone, // 👈 matches UserModel
            'profileImageUrl': null,
            'createdAt': FieldValue.serverTimestamp(),
            'savedAddresses': [],
            'friends': [],
            'fcmToken': null,
            'earningsBalance': 0.0,
            'totalEarned': 0.0,
            'stripeAccountId': null,
            'paypalEmail': null,
            'payoutMethod': null,
            // ⚠️ NO 'role' or 'isApproved' here
          });

          await _saveFcmToken(user.uid);
          await _resetAttempts();

          // ✅ Redirect to role selection
          if (mounted) {
            Navigator.pushNamedAndRemoveUntil(context, '/role-selection', (route) => false);
          }
          return; // stop here
        } else {
          // ✅ EXISTING USER: Update info and go to home
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
            'name': name,
            'email': email,
            'phoneNumber': phone,
            'lastLoginAt': FieldValue.serverTimestamp(),
          });

          await _saveFcmToken(user.uid);
          await _resetAttempts();

          // Fetch updated data
          DocumentSnapshot updatedDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
          final userData = updatedDoc.data() as Map<String, dynamic>?;

          if (userData == null) {
            if (mounted) {
              Fluttertoast.showToast(msg: "User data not found.");
            }
            return;
          }

          String role = userData['role'] as String? ?? 'sender';
          bool isApproved = userData['isApproved'] as bool? ?? false;

          if (mounted) {
            if (role == 'delivery' && isApproved) {
              Navigator.pushNamedAndRemoveUntil(context, '/delivery-home', (route) => false);
            } else if (role == 'delivery' && !isApproved) {
              Navigator.pushNamedAndRemoveUntil(context, '/pending-approval', (route) => false);
            } else {
              Navigator.pushNamedAndRemoveUntil(context, '/sender-home', (route) => false);
            }
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        Fluttertoast.showToast(
          msg: "Sign-in failed. Please try again.",
          toastLength: Toast.LENGTH_LONG,
          backgroundColor: Colors.red,
          textColor: Colors.white,
        );
      }
    }
  }

  Future<void> _saveFcmToken(String uid) async {
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).update({'fcmToken': token});
      }
    } catch (e) {
      print("FCM token save error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Confirm your information",
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 24),

              Center(
                child: Image.asset(
                  'assets/images/profile.png',
                  width: 200,
                  height: 200,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 32),

              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: "Full Name",
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),

              TextField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: "Email Address",
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email),
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),

              TextField(
                controller: _phoneController,
                decoration: InputDecoration(
                  labelText: "Phone Number",
                  border: OutlineInputBorder(),
                  prefixIcon: GestureDetector(
                    onTap: _showCountryPicker,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 8),
                        Text('$_selectedFlag $_selectedDialCode'),
                        const Icon(Icons.arrow_drop_down, size: 18),
                      ],
                    ),
                  ),
                ),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading || _isVerifying ? null : _submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                    "Next",
                    style: TextStyle(fontSize: 16, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Optional: Terms & Privacy links
              Center(
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                    children: [
                      const TextSpan(text: "By continuing, you agree to our "),
                      WidgetSpan(
                        child: GestureDetector(
                          onTap: () => _launchUrl(_termsOfServiceUrl),
                          child: const Text(
                            "Terms of Service",
                            style: TextStyle(color: Colors.blue, decoration: TextDecoration.underline),
                          ),
                        ),
                      ),
                      const TextSpan(text: " and "),
                      WidgetSpan(
                        child: GestureDetector(
                          onTap: () => _launchUrl(_privacyPolicyUrl),
                          child: const Text(
                            "Privacy Policy",
                            style: TextStyle(color: Colors.blue, decoration: TextDecoration.underline),
                          ),
                        ),
                      ),
                      const TextSpan(text: "."),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}