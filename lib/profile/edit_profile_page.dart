import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Edit the logged-in user's name, contact number and profile photo.
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final FirestoreService service = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  final String email = FirebaseAuth.instance.currentUser!.email ?? "";

  final TextEditingController firstNameCtrl = TextEditingController();
  final TextEditingController middleNameCtrl = TextEditingController();
  final TextEditingController lastNameCtrl = TextEditingController();
  final TextEditingController phoneCtrl = TextEditingController();

  String existingPhotoUrl = "";
  File? newImage;
  bool loadingData = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    firstNameCtrl.dispose();
    middleNameCtrl.dispose();
    lastNameCtrl.dispose();
    phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    try {
      final doc = await service.getUserOnce(uid);
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        firstNameCtrl.text = data["firstName"] ?? "";
        middleNameCtrl.text = data["middleName"] ?? "";
        lastNameCtrl.text = data["lastName"] ?? "";
        phoneCtrl.text = data["phone"] ?? "";
        existingPhotoUrl = data["photoUrl"] ?? "";
      }
    } catch (e) {
      if (mounted) showMessage("Could not load profile: $e");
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
      maxWidth: 800,
    );
    if (pickedFile == null) return;

    final size = await pickedFile.length();
    if (!mounted) return;
    if (size > 5 * 1024 * 1024) {
      showMessage("The photo is too large. Please choose one under 5 MB.");
      return;
    }
    setState(() => newImage = File(pickedFile.path));
  }

  Future<void> saveProfile() async {
    if (!formKey.currentState!.validate()) {
      showMessage("Please fill in the highlighted fields.");
      return;
    }

    setState(() => saving = true);
    try {
      String photoUrl = existingPhotoUrl;
      if (newImage != null) {
        photoUrl = await service.uploadImage(newImage!);
      }

      await service.updateUser(uid, {
        "firstName": firstNameCtrl.text.trim(),
        "middleName": middleNameCtrl.text.trim(),
        "lastName": lastNameCtrl.text.trim(),
        "phone": phoneCtrl.text.replaceAll(RegExp(r'[\s-]'), ""),
        "photoUrl": photoUrl,
      });

      if (!mounted) return;
      await showSuccessDialog(
        context,
        "Your profile was updated.",
        title: "Profile updated",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      showMessage("Failed to save profile: $e");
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
    // the photo to show: the newly picked one, or the saved one
    ImageProvider? photo;
    if (newImage != null) {
      photo = FileImage(newImage!);
    } else if (existingPhotoUrl.isNotEmpty) {
      photo = NetworkImage(existingPhotoUrl);
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Edit Profile")),
      body: loadingData
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // photo
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.purple.shade50, Colors.pink.shade50],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.purple.shade100),
                      ),
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: saving ? null : pickImage,
                            child: Stack(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: CircleAvatar(
                                    radius: 52,
                                    backgroundColor: Colors.purple.shade50,
                                    backgroundImage: photo,
                                    onBackgroundImageError: photo != null
                                        ? (e, s) {}
                                        : null,
                                    child: photo == null
                                        ? Icon(
                                            Icons.person,
                                            size: 52,
                                            color: Colors.purple.shade400,
                                          )
                                        : null,
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: CircleAvatar(
                                    radius: 17,
                                    backgroundColor: Colors.purple.shade700,
                                    child: const Icon(
                                      Icons.camera_alt,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Tap to change photo",
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),

                    card(
                      icon: Icons.person_outline,
                      title: "Personal Information",
                      color: Colors.purple,
                      children: [
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: firstNameCtrl,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(50),
                          ],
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
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(50),
                          ],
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
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(50),
                          ],
                          validator: (v) => Validators.name(v, "Last name"),
                          decoration: const InputDecoration(
                            labelText: "Last Name",
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                      ],
                    ),

                    card(
                      icon: Icons.contact_phone_outlined,
                      title: "Contact",
                      color: Colors.teal,
                      children: [
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(11),
                          ],
                          // optional, but must be valid when filled in
                          validator: (v) => (v ?? "").trim().isEmpty
                              ? null
                              : Validators.phone(v),
                          decoration: const InputDecoration(
                            labelText: "Contact Number (optional)",
                            hintText: "e.g. 09123456789",
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          initialValue: email,
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: "Email (cannot be changed)",
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: saving ? null : saveProfile,
                        child: saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text("Save Changes"),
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