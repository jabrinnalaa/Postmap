// lib/widgets/sender/order_creation_form.dart
import 'package:flutter/material.dart';

class OrderCreationForm extends StatefulWidget {
  final TextEditingController pickupController;
  final TextEditingController dropoffController;
  final TextEditingController priceController;
  final TextEditingController notesController;
  final TextEditingController specialRequestController;
  final double estimatedPrice;
  final double estimatedDistance;
  final double estimatedDuration;
  final bool isLoading;
  final Future<void> Function() onUseCurrentLocation;
  final Future<void> Function(TextEditingController) onPickFromSaved;
  final Future<void> Function(TextEditingController) onOpenMapPicker;
  final void Function() onCalculateEstimate;
  final void Function(String phone) onPostOrder; // ✅ Updated: now takes phone
  final int selectedExpiryMinutes;
  final void Function(int?) onExpiryChanged;
  final String? initialUserPhone;
  final void Function(String) onUpdateUserPhone;

  const OrderCreationForm({
    super.key,
    required this.pickupController,
    required this.dropoffController,
    required this.priceController,
    required this.notesController,
    required this.specialRequestController,
    required this.estimatedPrice,
    required this.estimatedDistance,
    required this.estimatedDuration,
    required this.isLoading,
    required this.onUseCurrentLocation,
    required this.onPickFromSaved,
    required this.onOpenMapPicker,
    required this.onCalculateEstimate,
    required this.onPostOrder,
    required this.selectedExpiryMinutes,
    required this.onExpiryChanged,
    this.initialUserPhone,
    required this.onUpdateUserPhone,
  });

  @override
  State<OrderCreationForm> createState() => _OrderCreationFormState();
}

class _OrderCreationFormState extends State<OrderCreationForm> {
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.initialUserPhone);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<int> expiryOptions = List.generate(25, (i) => i + 1);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- Pickup ---
          Row(
            children: [
              const Icon(Icons.location_on, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: widget.pickupController,
                  cursorColor: Colors.teal,
                  decoration: InputDecoration(
                    labelText: "From",
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.bookmark_border, size: 18),
                          onPressed: () => widget.onPickFromSaved(widget.pickupController),
                          tooltip: "Saved addresses",
                        ),
                        IconButton(
                          icon: const Icon(Icons.map, size: 18),
                          onPressed: () => widget.onOpenMapPicker(widget.pickupController),
                          tooltip: "Pick on map",
                        ),
                      ],
                    ),
                  ),
                  onChanged: (_) => widget.onCalculateEstimate(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: widget.onUseCurrentLocation,
                icon: const Icon(Icons.gps_fixed, size: 18),
                label: const Text("Use", style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // --- Dropoff ---
          Row(
            children: [
              const Icon(Icons.location_on, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: widget.dropoffController,
                  cursorColor: Colors.teal,
                  decoration: InputDecoration(
                    labelText: "To",
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.bookmark_border, size: 18),
                          onPressed: () => widget.onPickFromSaved(widget.dropoffController),
                          tooltip: "Saved addresses",
                        ),
                        IconButton(
                          icon: const Icon(Icons.map, size: 18),
                          onPressed: () => widget.onOpenMapPicker(widget.dropoffController),
                          tooltip: "Pick on map",
                        ),
                      ],
                    ),
                  ),
                  onChanged: (_) => widget.onCalculateEstimate(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // --- Expiry ---
          DropdownButtonFormField<int>(
            value: widget.selectedExpiryMinutes,
            items: expiryOptions.map((min) {
              return DropdownMenuItem(
                value: min,
                child: Text("$min minute${min == 1 ? '' : 's'}"),
              );
            }).toList(),
            onChanged: widget.onExpiryChanged,
            decoration: const InputDecoration(
              labelText: "Offer expires in",
              border: OutlineInputBorder(), // ← plain border (no radius)
            ),
            isExpanded: true,
            menuMaxHeight: 200.0,
          ),
          const SizedBox(height: 16),

// --- Price ---
          TextField(
            controller: widget.priceController,
            cursorColor: Colors.teal,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.attach_money, color: Colors.grey),
              labelText: "Suggested Fair",
              border: OutlineInputBorder(), // ← no borderRadius!
            ),
          ),
          const SizedBox(height: 16),

// --- Notes ---
          TextField(
            controller: widget.notesController,
            maxLines: 2,
            cursorColor: Colors.teal,
            decoration: const InputDecoration(
              labelText: "Describe your parcel",
              border: OutlineInputBorder(), // ← plain border
            ),
          ),
          const SizedBox(height: 16),

// --- Special Request ---
          TextField(
            controller: widget.specialRequestController,
            maxLines: 3,
            cursorColor: Colors.teal,
            decoration: const InputDecoration(
              labelText: "Special request (optional)",
              border: OutlineInputBorder(), // ← plain border
            ),
          ),
          const SizedBox(height: 16),

// ✅ PHONE NUMBER FIELD
          TextField(
            controller: _phoneController,
            cursorColor: Colors.teal,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.phone, color: Colors.grey),
              labelText: "Your contact number",
              hintText: null, // adjust as needed
              border: OutlineInputBorder(), // ← plain, like Expiry
            ),
          ),
          const SizedBox(height: 24),

          // --- Estimate Summary ---
          if (widget.estimatedPrice > 0)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Estimated", style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text("Distance: ${widget.estimatedDistance.toStringAsFixed(1)} km", style: const TextStyle(fontSize: 14, color: Colors.grey)),
                Text("Duration: ${widget.estimatedDuration.toStringAsFixed(0)} mins", style: const TextStyle(fontSize: 14, color: Colors.grey)),
              ],
            ),
          const SizedBox(height: 24),

          // --- Post Button ---
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: widget.isLoading
                  ? null
                  : () {
                final phone = _phoneController.text.trim();
                if (phone.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Please enter your phone number.")),
                  );
                  return;
                }

                // Optional: update user profile if changed
                if (widget.initialUserPhone != phone) {
                  widget.onUpdateUserPhone(phone);
                }

                widget.onPostOrder(phone); // ✅ pass phone to order creation
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: widget.isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("Find a courier", style: TextStyle(fontSize: 18, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}