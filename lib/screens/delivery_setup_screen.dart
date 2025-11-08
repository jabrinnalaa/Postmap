// lib/screens/delivery_setup_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';



class DeliverySetupScreen extends StatefulWidget {
  const DeliverySetupScreen({super.key});

  @override
  State<DeliverySetupScreen> createState() => _DeliverySetupScreenState();
}

class _DeliverySetupScreenState extends State<DeliverySetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _idCardNumberController = TextEditingController();
  final TextEditingController _licenseNumberController = TextEditingController();
  final TextEditingController _vehicleRegistrationController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  String? _selectedVehicle;
  bool _hasInsurance = false;
  bool _isChecked = false;
  bool _isLoading = false;

  // XFile? _idCardFront;
  // XFile? _idCardBack;
  // XFile? _licenseImage;
  // XFile? _profileImage;

  // final ImagePicker _picker = ImagePicker();

  // Future<void> _pickImage(String type) async {
  //   final XFile? picked = await _picker.pickImage(source: ImageSource.gallery);
  //   if (picked != null) {
  //     if (!_isValidImageFile(picked.path)) {
  //       Fluttertoast.showToast(msg: "Please select a valid image (JPG, PNG)");
  //       return;
  //     }
  //     XFile? compressedImage = await _compressImage(picked);
  //     if (compressedImage == null) {
  //       Fluttertoast.showToast(msg: "Failed to process image");
  //       return;
  //     }
  //     setState(() {
  //       switch (type) {
  //         case 'idFront': _idCardFront = compressedImage; break;
  //         case 'idBack': _idCardBack = compressedImage; break;
  //         case 'license': _licenseImage = compressedImage; break;
  //         case 'profile': _profileImage = compressedImage; break;
  //       }
  //     });
  //   }
  // }

  // bool _isValidImageFile(String path) {
  //   final ext = path.split('.').last.toLowerCase();
  //   return ['jpg', 'jpeg', 'png', 'webp'].contains(ext);
  // }

  // Future<XFile?> _compressImage(XFile image) async {
  //   try {
  //     final tempDir = await getTemporaryDirectory();
  //     final path = tempDir.path;
  //     Im.Image? img = Im.decodeImage(File(image.path).readAsBytesSync());
  //     if (img == null) return null;
  //     Im.Image resized = Im.copyResize(
  //       img,
  //       width: img.width > img.height ? 1080 : null,
  //       height: img.height > img.width ? 1080 : null,
  //     );
  //     final file = File('$path/${DateTime.now().millisecondsSinceEpoch}.jpg');
  //     file.writeAsBytesSync(Im.encodeJpg(resized, quality: 85));
  //     return XFile(file.path);
  //   } catch (e) {
  //     print("Compression error: $e");
  //     return null;
  //   }
  // }

  // Future<String> _uploadImage(XFile image, String folder, String fileName) async {
  //   try {
  //     Reference ref = FirebaseStorage.instance.ref().child('$folder/$fileName');
  //     UploadTask task = ref.putFile(File(image.path));
  //     TaskSnapshot snap = await task;
  //     return await snap.ref.getDownloadURL();
  //   } catch (e) {
  //     rethrow;
  //   }
  // }

  Future<void> _submitForm() async {
    if (_formKey.currentState!.validate() &&
        _selectedVehicle != null &&
        _isChecked) {

      setState(() => _isLoading = true);

      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        Fluttertoast.showToast(msg: "User not logged in");
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      try {
        if (_phoneController.text.trim().isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .update({'phoneNumber': _phoneController.text.trim()});
        }

        await FirebaseFirestore.instance
            .collection('deliveryProfiles')
            .doc(user.uid)
            .set({
          'userId': user.uid,
          'vehicleType': _selectedVehicle!,
          'licenseNumber': _licenseNumberController.text.trim(),
          'vehicleRegistration': _vehicleRegistrationController.text.trim(),
          'hasInsurance': _hasInsurance,
          'status': 'pending',
          'submittedAt': FieldValue.serverTimestamp(),
          'reviewedAt': null,
          'rejectionReason': null,
        });

        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({
          'role': 'delivery',
          'isApproved': false,
        });

        Fluttertoast.showToast(msg: "Application submitted! Awaiting admin approval.");
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(context, '/pending-approval', (route) => false);

      } catch (e) {
        Fluttertoast.showToast(msg: "Submission failed. Please try again.");
        print("Error submitting delivery profile: $e");
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else {
      Fluttertoast.showToast(msg: "Please fill all required fields and accept the terms.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Become a Delivery Partner"),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _idCardNumberController,
                  decoration: const InputDecoration(
                    labelText: "National ID / Passport Number *",
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                  value == null || value.isEmpty ? "Required" : null,
                ),
                const SizedBox(height: 20),

                TextFormField(
                  controller: _licenseNumberController,
                  decoration: const InputDecoration(
                    labelText: "Driving License Number *",
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                  value == null || value.isEmpty ? "Required" : null,
                ),
                const SizedBox(height: 20),

                TextFormField(
                  controller: _vehicleRegistrationController,
                  decoration: const InputDecoration(
                    labelText: "Vehicle Registration (Optional)",
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),

                DropdownButtonFormField<String>(
                  value: _selectedVehicle,
                  decoration: const InputDecoration(
                    labelText: "Vehicle Type *",
                    border: OutlineInputBorder(),
                  ),
                  items: const ['Bike', 'Car', 'Van', 'Truck']
                      .map((e) => DropdownMenuItem(
                    value: e.toLowerCase(),
                    child: Text(e),
                  ))
                      .toList(),
                  onChanged: (value) => setState(() => _selectedVehicle = value),
                  validator: (value) => value == null ? "Select vehicle type" : null,
                ),
                const SizedBox(height: 20),

                CheckboxListTile(
                  title: const Text("I have valid vehicle insurance"),
                  value: _hasInsurance,
                  onChanged: (value) => setState(() => _hasInsurance = value!),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 20),

                TextFormField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: "Additional Contact (Optional)",
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 30),

                /*
                      const Text(
                        "Upload Required Documents:",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      _buildImageUploadTile("ID Card Front *", () => _pickImage('idFront'), _idCardFront),
                      const SizedBox(height: 10),
                      _buildImageUploadTile("ID Card Back *", () => _pickImage('idBack'), _idCardBack),
                      const SizedBox(height: 10),
                      _buildImageUploadTile("Driving License *", () => _pickImage('license'), _licenseImage),
                      const SizedBox(height: 10),
                      _buildImageUploadTile("Profile Photo (Optional)", () => _pickImage('profile'), _profileImage),
                      const SizedBox(height: 20),
                      */

                CheckboxListTile(
                  title: const Text(
                    "I agree to the Delivery Terms, Safety Policies, and Privacy Policy *",
                  ),
                  value: _isChecked,
                  onChanged: (value) => setState(() => _isChecked = value!),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 30),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _submitForm,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text(
                      "Submit Application",
                      style: TextStyle(fontSize: 18, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

// Widget _buildImageUploadTile(String label, VoidCallback onTap, XFile? image) {
//   return Column(
//     crossAxisAlignment: CrossAxisAlignment.start,
//     children: [
//       Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
//       const SizedBox(height: 5),
//       GestureDetector(
//         onTap: onTap,
//         child: Container(
//           height: 120,
//           decoration: BoxDecoration(
//             border: Border.all(color: image == null ? Colors.grey : Colors.green),
//             borderRadius: BorderRadius.circular(10),
//             color: image == null ? Colors.grey[100] : null,
//           ),
//           child: image == null
//               ? const Center(child: Icon(Icons.add_a_photo, color: Colors.grey, size: 40))
//               : Image.file(File(image.path), fit: BoxFit.cover),
//         ),
//       ),
//     ],
//   );
// }
}