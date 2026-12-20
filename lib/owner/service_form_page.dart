import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Add a new service (serviceId == null) or edit an existing one.
// A service works like a small portfolio: photos, details, duration, price.
class ServiceFormPage extends StatefulWidget {
  final String? serviceId;
  final Map<String, dynamic>? existing;

  const ServiceFormPage({super.key, this.serviceId, this.existing});

  @override
  State<ServiceFormPage> createState() => _ServiceFormPageState();
}

class _ServiceFormPageState extends State<ServiceFormPage> {
  final FirestoreService service = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  // the shop id is the owner's user id
  final String shopId = FirebaseAuth.instance.currentUser!.uid;
  static const int maxPhotos = 4;

  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController descCtrl = TextEditingController();
  final TextEditingController durationCtrl = TextEditingController();
  final TextEditingController priceCtrl = TextEditingController();

  List<String> savedPhotos = []; // already uploaded
  final List<File> newPhotos = []; // picked but not uploaded yet
  bool photoError = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      nameCtrl.text = e["name"] ?? "";
      descCtrl.text = e["description"] ?? "";
      durationCtrl.text = e["duration"] ?? "";
      final p = e["price"];
      priceCtrl.text = p is num
          ? (p == p.roundToDouble() ? "${p.toInt()}" : "$p")
          : "";
      savedPhotos = servicePhotos(e);
    }
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    descCtrl.dispose();
    durationCtrl.dispose();
    priceCtrl.dispose();
    super.dispose();
  }

  int get photoCount => savedPhotos.length + newPhotos.length;

  Future<void> addPhoto() async {
    if (photoCount >= maxPhotos) {
      await showErrorDialog(
        context,
        "You can add up to $maxPhotos photos.",
        title: "Photo limit",
      );
      return;
    }
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1000,
    );
    if (picked == null) return;

    final size = await picked.length();
    if (!mounted) return;
    if (size > 5 * 1024 * 1024) {
      await showErrorDialog(
        context,
        "The photo is too large. Please choose one under 5 MB.",
        title: "Photo too large",
      );
      return;
    }
    setState(() {
      newPhotos.add(File(picked.path));
      photoError = false;
    });
  }

  Future<void> save() async {
    final formOk = formKey.currentState!.validate();
    final photoOk = photoCount > 0;
    setState(() => photoError = !photoOk);
    if (!formOk || !photoOk) {
      await showErrorDialog(
        context,
        photoOk
            ? "Please fill in the highlighted fields."
            : "Please add at least one photo of this service.",
        title: "Incomplete details",
      );
      return;
    }

    setState(() => saving = true);
    try {
      // no two services with the same name in one shop
      final name = nameCtrl.text.trim();
      final existingServices = await service.getServices(shopId).first;
      final duplicate = existingServices.docs.any((d) {
        final other = ((d.data() as Map<String, dynamic>)["name"] ?? "")
            .toString()
            .trim()
            .toLowerCase();
        return d.id != widget.serviceId && other == name.toLowerCase();
      });
      if (duplicate) {
        if (!mounted) return;
        setState(() => saving = false);
        await showErrorDialog(
          context,
          "You already have a service named \"$name\".",
          title: "Duplicate service",
        );
        return;
      }

      // upload the new photos, keep the old ones
      final urls = <String>[...savedPhotos];
      for (final file in newPhotos) {
        urls.add(await service.uploadImage(file));
      }

      final data = {
        "name": name,
        "description": descCtrl.text.trim(),
        "duration": durationCtrl.text.trim(),
        "price": num.parse(priceCtrl.text.trim()),
        "imageUrls": urls,
        "imageUrl": urls.first, // cover photo
      };

      if (widget.serviceId == null) {
        await service.addService(shopId, data);
      } else {
        await service.updateService(shopId, widget.serviceId!, data);
      }

      if (!mounted) return;
      await showSuccessDialog(
        context,
        widget.serviceId == null
            ? "The service was added."
            : "The service was updated.",
        title: "Service saved",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      await showErrorDialog(context, "Failed to save the service: $e");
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

  // one photo box with a red X to remove it
  Widget photoTile({required Widget image, required VoidCallback onRemove}) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: image,
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: GestureDetector(
              onTap: saving ? null : onRemove,
              child: const CircleAvatar(
                radius: 11,
                backgroundColor: Colors.red,
                child: Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.serviceId == null ? "Add Service" : "Edit Service"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card(
                icon: Icons.photo_library_outlined,
                title: "Photos",
                color: Colors.orange,
                children: [
                  Text(
                    photoError
                        ? "Photos (add at least 1)"
                        : "Photos (1 to $maxPhotos)",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: photoError ? Colors.red : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Show examples of your work so customers know what to expect.",
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (int i = 0; i < savedPhotos.length; i++)
                        photoTile(
                          image: ShopImage(
                            url: savedPhotos[i],
                            width: 80,
                            height: 80,
                          ),
                          onRemove: () =>
                              setState(() => savedPhotos.removeAt(i)),
                        ),
                      for (int i = 0; i < newPhotos.length; i++)
                        photoTile(
                          image: Image.file(
                            newPhotos[i],
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                          ),
                          onRemove: () =>
                              setState(() => newPhotos.removeAt(i)),
                        ),
                      if (photoCount < maxPhotos)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: saving ? null : addPhoto,
                          child: Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: photoError
                                    ? Colors.red
                                    : Colors.orange.shade300,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_a_photo_outlined,
                                  color: Colors.orange.shade700,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Add",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.orange.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              card(
                icon: Icons.content_cut,
                title: "Service Details",
                color: Colors.purple,
                children: [
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    validator: (v) =>
                        Validators.text(v, "Service name", min: 2, max: 60),
                    decoration: const InputDecoration(
                      labelText: "Service Name",
                      prefixIcon: Icon(Icons.label_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: descCtrl,
                    minLines: 3,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(500)],
                    validator: (v) =>
                        Validators.text(v, "Description", min: 10, max: 500),
                    decoration: const InputDecoration(
                      labelText: "Detailed Description",
                      hintText: "What is included, materials, how it is done...",
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: durationCtrl,
                    inputFormatters: [LengthLimitingTextInputFormatter(40)],
                    validator: Validators.duration,
                    decoration: const InputDecoration(
                      labelText: "Estimated Completion Time (optional)",
                      helperText: "How long the work usually takes",
                      hintText: "e.g. 30 minutes, 2 hours, 2-3 days",
                      prefixIcon: Icon(Icons.schedule),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      LengthLimitingTextInputFormatter(9),
                    ],
                    validator: Validators.price,
                    decoration: const InputDecoration(
                      labelText: "Price (₱)",
                      prefixIcon: Icon(Icons.payments_outlined),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: saving ? null : save,
                  child: saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("Save Service"),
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