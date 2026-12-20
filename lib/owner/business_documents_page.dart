import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Owner: upload the business permit and a valid ID (front and back).
// Once the shop is approved the documents are locked. The admin can ask
// for updated documents (for example a renewed permit) and unlock them.
class BusinessDocumentsPage extends StatefulWidget {
  const BusinessDocumentsPage({super.key});

  @override
  State<BusinessDocumentsPage> createState() => _BusinessDocumentsPageState();
}

class _BusinessDocumentsPageState extends State<BusinessDocumentsPage> {
  final FirestoreService service = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  final TextEditingController numberCtrl = TextEditingController();

  final List<String> permitTypes = [
    "Mayor's Permit",
    "Barangay Business Clearance",
  ];
  final List<String> idTypes = [
    "Driver's License",
    "UMID",
    "Passport",
    "PhilSys National ID",
    "PRC ID",
    "Postal ID",
    "Voter's ID",
    "SSS ID",
  ];

  String permitType = "Mayor's Permit";
  String? idType;

  // shop status and the admin's update request
  String shopStatus = "pending";
  bool updateRequested = false;
  String updateReason = "";

  // photos already saved
  String savedPermitUrl = "";
  String savedIdFrontUrl = "";
  String savedIdBackUrl = "";

  // photos picked now (not uploaded yet)
  File? newPermit;
  File? newIdFront;
  File? newIdBack;

  bool permitError = false;
  bool idTypeError = false;
  bool idFrontError = false;
  bool idBackError = false;
  bool loadingData = true;
  bool saving = false;

  // approved shops cannot change the documents unless the admin asked
  bool get locked => shopStatus == "approved" && !updateRequested;
  bool get readOnly => saving || locked;

  // a passport only has a photo page, so it has no back
  bool get needsBack => idType != "Passport";

  @override
  void initState() {
    super.initState();
    loadDocuments();
  }

  @override
  void dispose() {
    numberCtrl.dispose();
    super.dispose();
  }

  Future<void> loadDocuments() async {
    try {
      final shopDoc = await service.getShopOnce(uid);
      if (shopDoc.exists) {
        final shop = shopDoc.data() as Map<String, dynamic>;
        shopStatus = (shop["status"] ?? "pending").toString();
      }

      final doc = await service.getShopDocumentsOnce(uid);
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final type = (data["permitType"] ?? "").toString();
        if (permitTypes.contains(type)) permitType = type;
        final savedIdType = (data["idType"] ?? "").toString();
        if (idTypes.contains(savedIdType)) idType = savedIdType;
        numberCtrl.text = (data["permitNumber"] ?? "").toString();
        savedPermitUrl = (data["permitUrl"] ?? "").toString();
        savedIdFrontUrl = (data["idUrl"] ?? "").toString();
        savedIdBackUrl = (data["idBackUrl"] ?? "").toString();
        updateRequested = data["updateRequested"] == true;
        updateReason = (data["updateReason"] ?? "").toString();
      }
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, "Could not load your documents: $e");
      }
    }
    if (mounted) setState(() => loadingData = false);
  }

  // kind: "permit", "front" or "back"
  Future<void> pickPhoto(String kind) async {
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1600,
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
      if (kind == "permit") {
        newPermit = File(picked.path);
        permitError = false;
      } else if (kind == "front") {
        newIdFront = File(picked.path);
        idFrontError = false;
      } else {
        newIdBack = File(picked.path);
        idBackError = false;
      }
    });
  }

  Future<void> save() async {
    final permitOk = newPermit != null || savedPermitUrl.isNotEmpty;
    final typeOk = idType != null;
    final frontOk = newIdFront != null || savedIdFrontUrl.isNotEmpty;
    final backOk = !needsBack || newIdBack != null || savedIdBackUrl.isNotEmpty;

    setState(() {
      permitError = !permitOk;
      idTypeError = !typeOk;
      idFrontError = !frontOk;
      idBackError = !backOk;
    });
    if (!permitOk || !typeOk || !frontOk || !backOk) {
      await showErrorDialog(
        context,
        "Please complete all the required documents.",
        title: "Incomplete documents",
      );
      return;
    }

    // an approved shop that sends new documents goes back to review
    final bool sendsForReview = shopStatus == "approved" && updateRequested;
    if (sendsForReview) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Send for Review?"),
          content: const Text(
            "Your shop will be hidden from customers until the admin approves your new documents.",
          ),
          actions: [
            TextButton(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            ElevatedButton(
              child: const Text("Send"),
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => saving = true);
    try {
      // a permit number can belong to only one shop
      final number = numberCtrl.text.trim().toUpperCase();
      if (number.isNotEmpty && await service.isPermitNumberUsed(number, uid)) {
        if (!mounted) return;
        setState(() => saving = false);
        await showErrorDialog(
          context,
          "This permit number is already registered to another shop.",
          title: "Duplicate permit number",
        );
        return;
      }

      String permitUrl = savedPermitUrl;
      String frontUrl = savedIdFrontUrl;
      String backUrl = needsBack ? savedIdBackUrl : "";
      if (newPermit != null) permitUrl = await service.uploadImage(newPermit!);
      if (newIdFront != null) frontUrl = await service.uploadImage(newIdFront!);
      if (needsBack && newIdBack != null) {
        backUrl = await service.uploadImage(newIdBack!);
      }

      await service.saveShopDocuments(uid, {
        "ownerId": uid,
        "permitType": permitType,
        "permitNumber": number,
        "permitUrl": permitUrl,
        "idType": idType,
        "idUrl": frontUrl, // front of the ID
        "idBackUrl": backUrl,
        "updateRequested": false,
        "updateReason": "",
      });

      // new documents for an approved shop: the admin must approve again
      if (sendsForReview) await service.resubmitShop(uid);

      if (!mounted) return;
      await showSuccessDialog(
        context,
        sendsForReview
            ? "Documents sent. The admin will review your shop again."
            : "Documents saved. The admin can now review them.",
        title: "Documents saved",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      await showErrorDialog(context, "Failed to save the documents: $e");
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
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                  fontSize: 17,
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

  // one upload box with a preview
  Widget photoBox({
    required String title,
    required String hint,
    required File? file,
    required String savedUrl,
    required bool error,
    required String kind,
  }) {
    final bool hasPhoto = file != null || savedUrl.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          error ? "$title (required)" : title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: error ? Colors.red : null,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hint,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          // locked: tapping a saved photo opens it full screen instead
          onTap: locked
              ? (savedUrl.isEmpty
                    ? null
                    : () => openImageViewer(context, [savedUrl]))
              : (saving ? null : () => pickPhoto(kind)),
          child: Container(
            height: 180,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.purple.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: error ? Colors.red : Colors.purple.shade200,
                width: 1.5,
              ),
            ),
            child: !hasPhoto
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_a_photo_outlined,
                        size: 36,
                        color: Colors.purple.shade400,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Tap to upload a photo",
                        style: TextStyle(color: Colors.purple.shade700),
                      ),
                    ],
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: file != null
                        ? Image.file(
                            file,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                        : Image.network(
                            savedUrl,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (context, e, s) => const Center(
                              child: Icon(Icons.broken_image, size: 40),
                            ),
                          ),
                  ),
          ),
        ),
        if (hasPhoto)
          Wrap(
            children: [
              if (!locked)
                TextButton.icon(
                  icon: const Icon(Icons.edit, size: 18),
                  label: const Text("Replace photo"),
                  onPressed: saving ? null : () => pickPhoto(kind),
                ),
              if (file == null)
                TextButton.icon(
                  icon: const Icon(Icons.fullscreen, size: 18),
                  label: const Text("View full screen"),
                  onPressed: () => openImageViewer(context, [savedUrl]),
                ),
            ],
          ),
      ],
    );
  }

  // the message at the top of the page
  Widget topNotice() {
    if (locked) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          border: Border.all(color: Colors.green.shade300),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock, color: Colors.green.shade700),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                "Your shop is approved, so your documents are locked. If the admin needs updated documents (for example a renewed permit), they will ask for them and you can upload them here.",
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    if (updateRequested) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          border: Border.all(color: Colors.orange),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.description, color: Colors.orange.shade800),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "The admin asked for updated documents: $updateReason\n\nAfter you save, your shop is reviewed again and hidden from customers until it is approved.",
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        border: Border.all(color: Colors.purple.shade100),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: Colors.purple.shade700),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              "The admin checks these documents before your shop is shown to customers. They are never shown to customers. Use clear, readable photos.",
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget choiceChip(String label, bool selected, VoidCallback? onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: Colors.white,
      selectedColor: Colors.purple.shade700,
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.grey.shade800,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      side: BorderSide(
        color: selected ? Colors.purple.shade700 : Colors.grey.shade300,
      ),
      onSelected: onTap == null ? null : (_) => onTap(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Business Documents")),
      body: loadingData
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                topNotice(),

                // ---------- business permit ----------
                card(
                  icon: Icons.description_outlined,
                  title: "Business Permit",
                  color: Colors.indigo,
                  children: [
                    const Text(
                      "Document Type",
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: permitTypes.map((t) {
                        return choiceChip(
                          t,
                          permitType == t,
                          readOnly ? null : () => setState(() => permitType = t),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: numberCtrl,
                      enabled: !readOnly,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
                      decoration: const InputDecoration(
                        labelText: "Permit / Clearance Number (optional)",
                        prefixIcon: Icon(Icons.numbers),
                      ),
                    ),
                    const SizedBox(height: 18),
                    photoBox(
                      title: permitType,
                      hint: "A clear photo of the whole document.",
                      file: newPermit,
                      savedUrl: savedPermitUrl,
                      error: permitError,
                      kind: "permit",
                    ),
                  ],
                ),

                // ---------- valid ID ----------
                card(
                  icon: Icons.badge_outlined,
                  title: "Owner's Valid ID",
                  color: Colors.teal,
                  children: [
                    InputDecorator(
                      decoration: InputDecoration(
                        labelText: "Type of ID",
                        errorText: idTypeError ? "Select the type of ID." : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: idType,
                          hint: const Text("Select ID type"),
                          items: idTypes
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t),
                                ),
                              )
                              .toList(),
                          onChanged: readOnly
                              ? null
                              : (v) => setState(() {
                                  idType = v;
                                  idTypeError = false;
                                }),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    photoBox(
                      title: "ID Front",
                      hint: "The side with your name and photo.",
                      file: newIdFront,
                      savedUrl: savedIdFrontUrl,
                      error: idFrontError,
                      kind: "front",
                    ),
                    if (needsBack) ...[
                      const SizedBox(height: 18),
                      photoBox(
                        title: "ID Back",
                        hint: "The back of the same card.",
                        file: newIdBack,
                        savedUrl: savedIdBackUrl,
                        error: idBackError,
                        kind: "back",
                      ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          "A passport only needs the photo page, so no back photo is required.",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
      // no Save button while the documents are locked
      bottomNavigationBar: (loadingData || locked)
          ? null
          : Container(
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.purple.withOpacity(0.12),
                    blurRadius: 14,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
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
                          : const Text("Save Documents"),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}