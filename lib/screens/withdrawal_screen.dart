// lib/screens/withdrawal_screen.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class WithdrawalScreen extends StatefulWidget {
  const WithdrawalScreen({super.key});

  @override
  State<WithdrawalScreen> createState() => _WithdrawalScreenState();
}

class _WithdrawalScreenState extends State<WithdrawalScreen> {
  final _formKey = GlobalKey<FormState>();
  double _availableBalance = 0.0;
  bool _isLoadingBalance = true;
  bool _isSubmitting = false;

  String _selectedMethod = 'paypal';

  // PayPal Fields
  final _paypalEmailController = TextEditingController();
  final _paypalNameController = TextEditingController();
  final _paypalCountryController = TextEditingController();

  // Stripe Fields
  final _stripeNameController = TextEditingController();
  final _stripeEmailController = TextEditingController();
  final _stripeCountryController = TextEditingController();
  final _stripeAccountIdController = TextEditingController();

  // Bank Fields
  final _amountController = TextEditingController();
  final _bankAccountController = TextEditingController();
  final _routingController = TextEditingController();
  final _accountHolderController = TextEditingController();
  final _bankNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadBalanceAndSavedData();
  }

  @override
  void dispose() {
    _paypalEmailController.dispose();
    _paypalNameController.dispose();
    _paypalCountryController.dispose();
    _stripeNameController.dispose();
    _stripeEmailController.dispose();
    _stripeCountryController.dispose();
    _stripeAccountIdController.dispose();
    _amountController.dispose();
    _bankAccountController.dispose();
    _routingController.dispose();
    _accountHolderController.dispose();
    _bankNameController.dispose();
    super.dispose();
  }

  Future<void> _loadBalanceAndSavedData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) Navigator.pop(context);
      return;
    }

    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!userDoc.exists) {
        throw Exception("User document not found");
      }

      final data = userDoc.data()!;
      final balance = (data['availableForWithdrawal'] as num?)?.toDouble() ?? 0.0;

      if (mounted) {
        setState(() {
          _availableBalance = balance;
          _isLoadingBalance = false;

          if (data['paypalEmail'] != null) _paypalEmailController.text = data['paypalEmail'];
          if (data['paypalName'] != null) _paypalNameController.text = data['paypalName'];
          if (data['paypalCountry'] != null) _paypalCountryController.text = data['paypalCountry'];

          if (data['stripeName'] != null) _stripeNameController.text = data['stripeName'];
          if (data['stripeEmail'] != null) _stripeEmailController.text = data['stripeEmail'];
          if (data['stripeCountry'] != null) _stripeCountryController.text = data['stripeCountry'];
          if (data['stripeAccountId'] != null) _stripeAccountIdController.text = data['stripeAccountId'];
        });
      }
    } catch (e) {
      debugPrint("Error loading withdrawal  $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to load account  $e")),
        );
        setState(() {
          _availableBalance = 0.0;
          _isLoadingBalance = false;
        });
      }
    }
  }

  Future<void> _submitWithdrawal() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final amountText = _amountController.text.trim();
    final amount = double.tryParse(amountText) ?? 0.0;

    if (amount < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Minimum withdrawal amount is \$10")),
      );
      return;
    }

    if (amount > _availableBalance) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Amount cannot exceed available balance of \$${_availableBalance.toStringAsFixed(2)}")),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser!;
    final withdrawalRef = FirebaseFirestore.instance.collection('withdrawalRequests').doc();
    final requestId = withdrawalRef.id;

    final feePercent = 0.0;
    final fee = 0.0;
    final net = amount;

    Map<String, dynamic> details = {};
    Map<String, dynamic> userUpdate = {};

    if (_selectedMethod == 'paypal') {
      final email = _paypalEmailController.text.trim();
      final name = _paypalNameController.text.trim();
      final country = _paypalCountryController.text.trim();
      if (email.isEmpty || name.isEmpty || country.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("All PayPal fields are required")));
        return;
      }
      details = {'email': email, 'name': name, 'country': country};
      userUpdate = {'paypalEmail': email, 'paypalName': name, 'paypalCountry': country};

    } else if (_selectedMethod == 'stripe') {
      final name = _stripeNameController.text.trim();
      final email = _stripeEmailController.text.trim();
      final country = _stripeCountryController.text.trim();
      final accountId = _stripeAccountIdController.text.trim();
      if (name.isEmpty || email.isEmpty || country.isEmpty || accountId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("All Stripe fields are required")));
        return;
      }
      if (!accountId.startsWith('acct_') || accountId.length < 10) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid Stripe Account ID")));
        return;
      }
      details = {'name': name, 'email': email, 'country': country, 'accountId': accountId};
      userUpdate = {
        'stripeName': name,
        'stripeEmail': email,
        'stripeCountry': country,
        'stripeAccountId': accountId,
      };

    } else if (_selectedMethod == 'bank') {
      final accNum = _bankAccountController.text.trim();
      final routing = _routingController.text.trim();
      final holder = _accountHolderController.text.trim();
      final bank = _bankNameController.text.trim();
      if (accNum.isEmpty || routing.isEmpty || holder.isEmpty || bank.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Fill all bank fields")));
        return;
      }
      details = {
        'accountNumber': accNum,
        'routingNumber': routing,
        'accountHolder': holder,
        'bankName': bank,
      };
      userUpdate = {'bankAccount': details};
    }

    setState(() => _isSubmitting = true);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final userDocRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
        final userDoc = await transaction.get(userDocRef);

        if (!userDoc.exists) {
          throw Exception("User not found");
        }

        final currentBalance = (userDoc['availableForWithdrawal'] as num?)?.toDouble() ?? 0.0;

        if (amount > currentBalance) {
          throw Exception("Insufficient funds");
        }

        transaction.set(withdrawalRef, {
          'requestId': requestId,
          'userId': user.uid,
          'grossAmount': amount,
          'platformFeeAmount': fee,
          'netAmount': net,
          'platformFeePercent': feePercent,
          'payoutMethod': _selectedMethod,
          'details': details,
          'status': 'pending',
          'rejectionReason': null,
          'requestedAt': FieldValue.serverTimestamp(),
          'processedAt': null,
        });

        transaction.update(userDocRef, {
          'availableForWithdrawal': currentBalance - amount,
        });
      });

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set(userUpdate, SetOptions(merge: true));

      if (mounted) {
        _amountController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Withdrawal request submitted! We'll process it manually.")),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Submission failed: ${e.toString().split('(').first}")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Request Withdrawal", style: TextStyle(fontWeight: FontWeight.w600)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoadingBalance
          ? const Center(child: CircularProgressIndicator.adaptive())
          : SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Form(
            key: _formKey,
            child: ListView(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Available to Withdraw",
                        style: TextStyle(color: Colors.green, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        "\$${_availableBalance.toStringAsFixed(2)}",
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _amountController,
                  decoration: InputDecoration(
                    labelText: "Amount to withdraw (\$)",
                    hintText: "Minimum \$10",
                    prefixIcon: const Icon(Icons.attach_money),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    helperText: "Max: \$${_availableBalance.toStringAsFixed(2)}",
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (value) {
                    if (value == null || value.isEmpty) return "Enter an amount";
                    final num = double.tryParse(value);
                    if (num == null) return "Invalid number";
                    if (num < 10) return "Minimum withdrawal is \$10";
                    if (num > _availableBalance) {
                      return "Cannot exceed \$${_availableBalance.toStringAsFixed(2)}";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                const Text("Payout Method", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedMethod,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'paypal', child: Text('PayPal')),
                    DropdownMenuItem(value: 'stripe', child: Text('Stripe')),
                    DropdownMenuItem(value: 'bank', child: Text('Bank Transfer')),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedMethod = value!);
                  },
                ),
                const SizedBox(height: 24),

                // === PAYPAL FORM ===
                if (_selectedMethod == 'paypal') ...[
                  TextFormField(
                    controller: _paypalEmailController,
                    decoration: InputDecoration(
                      labelText: "PayPal Email *",
                      hintText: "user@example.com",
                      prefixIcon: const Icon(Icons.email),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _paypalNameController,
                    decoration: InputDecoration(
                      labelText: "Full Legal Name *",
                      hintText: "John Smith",
                      prefixIcon: const Icon(Icons.person),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _paypalCountryController,
                    decoration: InputDecoration(
                      labelText: "Country / Region *",
                      hintText: "United States",
                      prefixIcon: const Icon(Icons.public),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                ],

                // === STRIPE FORM ===
                if (_selectedMethod == 'stripe') ...[
                  TextFormField(
                    controller: _stripeNameController,
                    decoration: InputDecoration(
                      labelText: "Full Legal Name *",
                      hintText: "As on ID or bank",
                      prefixIcon: const Icon(Icons.person),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _stripeEmailController,
                    decoration: InputDecoration(
                      labelText: "Email Address *",
                      hintText: "Used for Stripe account",
                      prefixIcon: const Icon(Icons.email),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _stripeCountryController,
                    decoration: InputDecoration(
                      labelText: "Country of Residence *",
                      hintText: "e.g., United States",
                      prefixIcon: const Icon(Icons.public),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _stripeAccountIdController,
                    decoration: InputDecoration(
                      labelText: "Stripe Account ID *",
                      hintText: "acct_1234ABCD5678",
                      prefixIcon: const Icon(Icons.account_balance),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) {
                      final val = v?.trim();
                      if (val == null || val.isEmpty) return "Required";
                      if (!val.startsWith('acct_') || val.length < 10) {
                        return "Must start with 'acct_'";
                      }
                      return null;
                    },
                  ),
                ],

                // === BANK TRANSFER FORM ===
                if (_selectedMethod == 'bank') ...[
                  const Text(
                    "Enter your bank details for manual transfer.",
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _accountHolderController,
                    decoration: InputDecoration(
                      labelText: "Account Holder Name *",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _bankNameController,
                    decoration: InputDecoration(
                      labelText: "Bank Name *",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _bankAccountController,
                    decoration: InputDecoration(
                      labelText: "Account Number *",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _routingController,
                    decoration: InputDecoration(
                      labelText: "Routing Number (US) *",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? "Required" : null,
                  ),
                ],

                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitWithdrawal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isSubmitting ? Colors.grey : Colors.blueAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isSubmitting
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("Submit Request", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    "All payouts are processed manually within 3–5 business days.",
                    style: TextStyle(color: Colors.blue, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}