import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Create / update the owner's shop profile (name, address, contact, image).
class EditShopProfilePage extends StatefulWidget {
  const EditShopProfilePage({super.key});

  @override
  State<EditShopProfilePage> createState() => _EditShopProfilePageState();
}

class _EditShopProfilePageState extends State<EditShopProfilePage> {
  final FirestoreService service = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  // the shop id is the owner's user id
  final String uid = FirebaseAuth.instance.currentUser!.uid;

  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController addressCtrl = TextEditingController();
  final TextEditingController cityCtrl = TextEditingController();
  final TextEditingController phoneCtrl = TextEditingController();
  final TextEditingController gcashNumberCtrl = TextEditingController();
  final TextEditingController gcashNameCtrl = TextEditingController();

  final List<String> allCategories = ["Alterations", "Repairs"];
  List<String> categories = [];
  bool categoryError = false;
  bool imageError = false;

  String existingImageUrl = "";
  File? newImage;
  bool loadingData = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    loadShop();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    addressCtrl.dispose();
    cityCtrl.dispose();
    phoneCtrl.dispose();
    gcashNumberCtrl.dispose();
    gcashNameCtrl.dispose();
    super.dispose();
  }

  // Fill the form with the saved shop information (if the shop exists).
  Future<void> loadShop() async {
    try {
      final doc = await service.getShopOnce(uid);
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        nameCtrl.text = data["name"] ?? "";
        addressCtrl.text = data["address"] ?? "";
        cityCtrl.text = data["city"] ?? "";
        phoneCtrl.text = data["phone"] ?? "";
        gcashNumberCtrl.text = data["gcashNumber"] ?? "";
        gcashNameCtrl.text = data["gcashName"] ?? "";
        categories = List<String>.from(data["categories"] ?? []);
        existingImageUrl = data["imageUrl"] ?? "";
      }
    } catch (e) {
      if (mounted) showMessage("Could not load shop: $e");
    }
    if (mounted) setState(() => loadingData = false);
  }

  // errors are shown as a dialog
  void showMessage(String message) {
    if (!mounted) return;
    showErrorDialog(context, message);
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
    setState(() {
      newImage = File(pickedFile.path);
      imageError = false;
    });
  }

  Future<void> saveShop() async {
    final formOk = formKey.currentState!.validate();
    final categoryOk = categories.isNotEmpty;
    final imageOk = newImage != null || existingImageUrl.isNotEmpty;
    setState(() {
      categoryError = !categoryOk;
      imageError = !imageOk;
    });
    if (!formOk || !categoryOk || !imageOk) {
      showMessage("Please fill in the highlighted fields.");
      return;
    }

    setState(() => saving = true);
    try {
      // no two shops with the same name or the same contact number
      String normalize(String s) =>
          s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), " ");
      final newName = normalize(nameCtrl.text);
      final newPhone = phoneCtrl.text.replaceAll(RegExp(r'[\s-]'), "");
      final allShops = await service.getAllShops().first;
      String? duplicateMessage;
      for (final doc in allShops.docs) {
        if (doc.id == uid) continue; // my own shop
        final other = doc.data() as Map<String, dynamic>;
        if (normalize((other["name"] ?? "").toString()) == newName) {
          duplicateMessage =
              "A shop named \"${nameCtrl.text.trim()}\" already exists. Please choose a different name.";
          break;
        }
        if ((other["phone"] ?? "").toString().replaceAll(
              RegExp(r'[\s-]'),
              "",
            ) ==
            newPhone) {
          duplicateMessage =
              "This contact number is already used by another shop.";
          break;
        }
      }
      if (duplicateMessage != null) {
        if (mounted) setState(() => saving = false);
        showMessage(duplicateMessage);
        return;
      }

      // upload the new shop image to Cloudinary (if one was picked)
      String imageUrl = existingImageUrl;
      if (newImage != null) {
        imageUrl = await service.uploadImage(newImage!);
      }

      await service.saveShop(uid, {
        "name": nameCtrl.text.trim(),
        "address": addressCtrl.text.trim(),
        "city": cityCtrl.text.trim(),
        "phone": phoneCtrl.text.replaceAll(RegExp(r'[\s-]'), ""),
        "gcashNumber": gcashNumberCtrl.text.replaceAll(RegExp(r'[\s-]'), ""),
        "gcashName": gcashNameCtrl.text.trim(),
        "categories": categories,
        "imageUrl": imageUrl,
      });

      if (!mounted) return;
      await showSuccessDialog(
        context,
        "Your shop profile was saved.",
        title: "Shop saved",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      showMessage("Failed to save shop: $e");
      if (mounted) setState(() => saving = false);
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  // A white card with a colored icon + title header.
  Widget card({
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
      appBar: AppBar(title: const Text("Shop Profile")),
      body: loadingData
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // shop image
                    card(
                      icon: Icons.image_outlined,
                      title: "Shop Image",
                      color: Colors.orange,
                      children: [
                        if (imageError)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              "Shop Image (required - tap to upload)",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.red,
                              ),
                            ),
                          ),
                        GestureDetector(
                          onTap: saving ? null : pickImage,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              height: 160,
                              child: newImage != null
                                  ? Image.file(
                                      newImage!,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    )
                                  : Stack(
                                      children: [
                                        ShopImage(
                                          url: existingImageUrl,
                                          width: double.infinity,
                                          height: 160,
                                        ),
                                        const Positioned(
                                          right: 8,
                                          bottom: 8,
                                          child: CircleAvatar(
                                            radius: 18,
                                            backgroundColor: Colors.black54,
                                            child: Icon(
                                              Icons.camera_alt,
                                              color: Colors.white,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    card(
                      icon: Icons.storefront_outlined,
                      title: "Shop Information",
                      color: Colors.purple,
                      children: [
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(60),
                          ],
                          validator: (v) =>
                              Validators.text(v, "Shop name", min: 2, max: 60),
                          decoration: const InputDecoration(
                            labelText: "Shop Name",
                            prefixIcon: Icon(Icons.store_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: addressCtrl,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(120),
                          ],
                          validator: (v) =>
                              Validators.text(v, "Address", min: 5, max: 120),
                          decoration: const InputDecoration(
                            labelText: "Address",
                            hintText: "e.g. Blk 2, Daisy St., Barangay Santan",
                            prefixIcon: Icon(Icons.location_on_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: cityCtrl,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(50),
                          ],
                          validator: (v) =>
                              Validators.text(v, "City", min: 2, max: 50),
                          decoration: const InputDecoration(
                            labelText: "City",
                            hintText: "e.g. Davao City",
                            prefixIcon: Icon(Icons.location_city_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: phoneCtrl,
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

                    // GCash account (customers send the down payment here)
                    card(
                      icon: Icons.account_balance_wallet_outlined,
                      title: "GCash Payment (optional)",
                      color: Colors.blue,
                      children: [
                        Text(
                          "Customers send their down payment to this GCash account. Without it, they can only pay in cash at your shop.",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: gcashNumberCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(11),
                          ],
                          validator: (v) => (v ?? "").trim().isEmpty
                              ? null
                              : Validators.phone(v),
                          decoration: const InputDecoration(
                            labelText: "GCash Number",
                            hintText: "e.g. 09123456789",
                            prefixIcon: Icon(Icons.phone_android),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: gcashNameCtrl,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(60),
                          ],
                          validator: (v) {
                            if (gcashNumberCtrl.text.trim().isNotEmpty &&
                                (v ?? "").trim().length < 2) {
                              return "Enter the GCash account name.";
                            }
                            return Validators.optionalText(
                              v,
                              "Account name",
                              max: 60,
                            );
                          },
                          decoration: const InputDecoration(
                            labelText: "GCash Account Name",
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                      ],
                    ),

                    // categories (used by the customer's filter chips)
                    card(
                      icon: Icons.content_cut,
                      title: "Services Offered",
                      color: Colors.teal,
                      children: [
                        Wrap(
                          spacing: 8,
                          children: allCategories.map((c) {
                            final bool selected = categories.contains(c);
                            return FilterChip(
                              label: Text(c),
                              selected: selected,
                              showCheckmark: false,
                              backgroundColor: Colors.white,
                              selectedColor: Colors.purple.shade700,
                              labelStyle: TextStyle(
                                color: selected
                                    ? Colors.white
                                    : Colors.grey.shade800,
                                fontWeight: FontWeight.w600,
                              ),
                              side: BorderSide(
                                color: selected
                                    ? Colors.purple.shade700
                                    : Colors.grey.shade300,
                              ),
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    categories.add(c);
                                  } else {
                                    categories.remove(c);
                                  }
                                  if (categories.isNotEmpty) {
                                    categoryError = false;
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        if (categoryError)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              "Select at least one category.",
                              style: TextStyle(color: Colors.red, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: saving ? null : saveShop,
                        child: saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text("Save Shop Profile"),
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