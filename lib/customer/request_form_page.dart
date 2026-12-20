import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Service Request Form Page
class RequestFormPage extends StatefulWidget {
  final String shopId;
  final Map<String, dynamic> shop;
  final String serviceId;
  final Map<String, dynamic> service;

  const RequestFormPage({
    super.key,
    required this.shopId,
    required this.shop,
    required this.serviceId,
    required this.service,
  });

  @override
  State<RequestFormPage> createState() => _RequestFormPageState();
}

class _RequestFormPageState extends State<RequestFormPage> {
  final FirestoreService firestore = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  final TextEditingController firstNameCtrl = TextEditingController();
  final TextEditingController middleNameCtrl = TextEditingController();
  final TextEditingController lastNameCtrl = TextEditingController();
  final TextEditingController contactCtrl = TextEditingController();
  final TextEditingController dateCtrl = TextEditingController();
  final TextEditingController detailsCtrl = TextEditingController();

  final List<String> clothingTypes = [
    "Pants",
    "Shirt",
    "Jacket",
    "Dress",
    "Skirt",
    "Uniform",
    "Other",
  ];

  String? clothingType;
  String? clothingTypeError;
  DateTime? preferredDate;
  File? selectedImage;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    loadName();
  }

  @override
  void dispose() {
    firstNameCtrl.dispose();
    middleNameCtrl.dispose();
    lastNameCtrl.dispose();
    contactCtrl.dispose();
    dateCtrl.dispose();
    detailsCtrl.dispose();
    super.dispose();
  }

  // Fill in the name and contact number from the customer's profile.
  Future<void> loadName() async {
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final doc = await firestore.getUserOnce(uid);
      if (doc.exists && mounted) {
        final data = doc.data() as Map<String, dynamic>;
        firstNameCtrl.text = data["firstName"] ?? "";
        middleNameCtrl.text = data["middleName"] ?? "";
        lastNameCtrl.text = data["lastName"] ?? "";
        contactCtrl.text = data["phone"] ?? "";
      }
    } catch (_) {
      // the form still works: the customer can type the details by hand
    }
  }

  // errors are shown as a dialog
  void showMessage(String message) {
    if (!mounted) return;
    showErrorDialog(context, message);
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: preferredDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null) {
      setState(() {
        preferredDate = picked;
        dateCtrl.text = formatDate(picked);
      });
      formKey.currentState?.validate();
    }
  }

  Future<void> pickImage() async {
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (pickedFile == null) return;

    final size = await pickedFile.length();
    if (!mounted) return;
    if (size > 5 * 1024 * 1024) {
      showMessage("The photo is too large. Please choose one under 5 MB.");
      return;
    }
    setState(() => selectedImage = File(pickedFile.path));
  }

  Future<void> submitRequest() async {
    final formOk = formKey.currentState!.validate();
    setState(() {
      clothingTypeError = clothingType == null
          ? "Select a clothing type."
          : null;
    });
    if (!formOk || clothingType == null) {
      showMessage("Please fill in the highlighted fields.");
      return;
    }

    setState(() => loading = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;

      // 1. no second pending request for the same service at the same shop
      final mine = await firestore.getMyBookings(user.uid).first;
      final duplicate = mine.docs.any((d) {
        final b = d.data() as Map<String, dynamic>;
        return b["shopId"] == widget.shopId &&
            b["serviceId"] == widget.serviceId &&
            isActiveStatus((b["status"] ?? "pending").toString());
      });
      if (duplicate) {
        if (mounted) setState(() => loading = false);
        showMessage(
          "You already have an open request for this service at this shop. Wait until it is finished, or cancel it first.",
        );
        return;
      }

      // 2. upload the photo to Cloudinary (optional)
      String imageUrl = "";
      if (selectedImage != null) {
        imageUrl = await firestore.uploadImage(selectedImage!);
      }

      // 3. save the booking in Firestore, linked to the selected shop
      await firestore.addBooking({
        "customerId": user.uid,
        "customerEmail": user.email ?? "",
        "shopId": widget.shopId,
        "ownerId": widget.shop["ownerId"] ?? widget.shopId,
        "shopName": widget.shop["name"] ?? "",
        "serviceId": widget.serviceId,
        "serviceName": widget.service["name"] ?? "",
        "servicePrice": widget.service["price"] ?? 0,
        "serviceDuration": widget.service["duration"] ?? "",
        "firstName": firstNameCtrl.text.trim(),
        "middleName": middleNameCtrl.text.trim(),
        "lastName": lastNameCtrl.text.trim(),
        "contactNumber": contactCtrl.text.replaceAll(RegExp(r'[\s-]'), ""),
        "clothingType": clothingType,
        "preferredDate": Timestamp.fromDate(preferredDate!),
        "details": detailsCtrl.text.trim(),
        "imageUrl": imageUrl,
      });

      if (!mounted) return;
      setState(() => loading = false);

      // 4. confirmation message, then go back to the dashboard
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade600),
              const SizedBox(width: 10),
              const Expanded(child: Text("Request Submitted")),
            ],
          ),
          content: Text(
            "Your request for ${widget.service["name"]} was sent to ${widget.shop["name"]}. The shop will send you a quotation with the final price. You can check it in the Bookings tab.",
          ),
          actions: [
            TextButton(
              child: const Text("OK"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      );
      if (mounted) {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        showMessage("Failed to submit request: $e");
      }
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  // A white card with a colored icon + title header.
  Widget formCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
    MaterialColor color = Colors.purple,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: color.shade700),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Divider(height: 22),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Request a Service")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // shop + selected service + Change button
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.purple.shade50, Colors.pink.shade50],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.purple.shade100),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ShopImage(
                            url: widget.shop["imageUrl"],
                            width: 56,
                            height: 56,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.shop["name"] ?? "",
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.content_cut,
                            size: 20,
                            color: Colors.purple.shade700,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.service["name"] ?? "",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  formatPrice(widget.service["price"]),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.purple.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                            ),
                            child: const Text("Change"),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              formCard(
                icon: Icons.person_outline,
                title: "Your Information",
                color: Colors.blue,
                children: [
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: firstNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: (v) => Validators.name(v, "First name"),
                    decoration: const InputDecoration(
                      labelText: "First Name",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: middleNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: Validators.middleName,
                    decoration: const InputDecoration(
                      labelText: "Middle Name (optional)",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: lastNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: (v) => Validators.name(v, "Last name"),
                    decoration: const InputDecoration(
                      labelText: "Last Name",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: contactCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(11),
                    ],
                    validator: Validators.phone,
                    decoration: const InputDecoration(
                      labelText: "Contact Number",
                      hintText: "e.g. 09123456789",
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                ],
              ),

              formCard(
                icon: Icons.checkroom,
                title: "Request Details",
                color: Colors.purple,
                children: [
                  // Clothing type dropdown
                  InputDecorator(
                    decoration: InputDecoration(
                      labelText: "Clothing Type",
                      errorText: clothingTypeError,
                      prefixIcon: const Icon(Icons.checkroom),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: clothingType,
                        isExpanded: true,
                        hint: const Text("Select clothing type"),
                        items: clothingTypes
                            .map(
                              (t) =>
                                  DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (value) => setState(() {
                          clothingType = value;
                          clothingTypeError = null;
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Preferred date (date picker)
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: dateCtrl,
                    readOnly: true,
                    onTap: pickDate,
                    validator: (v) {
                      if (preferredDate == null) {
                        return "Select a preferred date.";
                      }
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      if (preferredDate!.isBefore(today)) {
                        return "The date cannot be in the past.";
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: "Preferred Date",
                      prefixIcon: Icon(Icons.event_outlined),
                      suffixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: detailsCtrl,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(300)],
                    validator: (v) =>
                        Validators.optionalText(v, "Details", max: 300),
                    decoration: const InputDecoration(
                      labelText: "Additional Details (Optional)",
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),

              // Upload clothing photo (Cloudinary)
              formCard(
                icon: Icons.photo_camera_outlined,
                title: "Clothing Photo",
                color: Colors.orange,
                children: [
                  const Text(
                    "Upload Clothing Photo (Optional, max 5 MB)",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: loading ? null : pickImage,
                    child: Container(
                      height: 130,
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        border: Border.all(
                          color: Colors.orange.shade200,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: selectedImage == null
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.camera_alt_outlined,
                                  color: Colors.orange.shade700,
                                  size: 30,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Tap to upload",
                                  style: TextStyle(
                                    color: Colors.orange.shade800,
                                  ),
                                ),
                              ],
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(
                                selectedImage!,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: loading ? null : submitRequest,
                  child: loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("Submit Request"),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}