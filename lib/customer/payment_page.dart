import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// The customer pays the down payment or the remaining balance by GCash:
// send the money, then enter the reference number (and a screenshot).
// Cash is paid at the shop and recorded by the shop owner, not here.
class PaymentPage extends StatefulWidget {
  final String bookingId;
  final Map<String, dynamic> booking;
  final String type; // "down_payment" or "remaining_balance"

  const PaymentPage({
    super.key,
    required this.bookingId,
    required this.booking,
    required this.type,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  final FirestoreService service = FirestoreService();
  final ImagePicker picker = ImagePicker();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  final TextEditingController refCtrl = TextEditingController();

  String gcashNumber = "";
  String gcashName = "";
  File? proof;
  bool loadingShop = true;
  bool saving = false;

  bool get isDown => widget.type == "down_payment";
  bool get hasGcash => gcashNumber.isNotEmpty;

  num get amount => isDown
      ? ((widget.booking["downPayment"] as num?) ?? 0)
      : bookingBalance(widget.booking);

  @override
  void initState() {
    super.initState();
    loadShop();
  }

  @override
  void dispose() {
    refCtrl.dispose();
    super.dispose();
  }

  // the shop's GCash account
  Future<void> loadShop() async {
    try {
      final doc = await service.getShopOnce(widget.booking["shopId"]);
      if (doc.exists) {
        final shop = doc.data() as Map<String, dynamic>;
        gcashNumber = (shop["gcashNumber"] ?? "").toString();
        gcashName = (shop["gcashName"] ?? "").toString();
      }
    } catch (_) {
      // without the GCash details the customer pays cash at the shop
    }
    if (mounted) setState(() => loadingShop = false);
  }

  Future<void> pickProof() async {
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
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
    setState(() => proof = File(picked.path));
  }

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) {
      await showErrorDialog(
        context,
        "Please fill in the highlighted fields.",
        title: "Incomplete details",
      );
      return;
    }

    setState(() => saving = true);
    try {
      // the request may have changed in the meantime
      final latestSnap = await service.getBooking(widget.bookingId).first;
      final latest = latestSnap.data() as Map<String, dynamic>?;
      final String expected = isDown ? "awaiting_payment" : "ready";
      if (latest == null ||
          latest["status"] != expected ||
          latest["paymentStatus"] == "awaiting_verification" ||
          latest["paymentStatus"] == "fully_paid") {
        if (!mounted) return;
        setState(() => saving = false);
        await showErrorDialog(
          context,
          "This payment is no longer needed, or one is already waiting to be verified.",
          title: "Cannot pay",
        );
        return;
      }

      final String reference = refCtrl.text.trim();
      if (await service.isReferenceUsed(reference)) {
        if (!mounted) return;
        setState(() => saving = false);
        await showErrorDialog(
          context,
          "This reference number was already used for another payment.",
          title: "Duplicate reference",
        );
        return;
      }

      String proofUrl = "";
      if (proof != null) {
        proofUrl = await service.uploadImage(proof!);
      }

      final user = FirebaseAuth.instance.currentUser!;
      final b = widget.booking;
      await service.addPayment({
        "bookingId": widget.bookingId,
        "shopId": b["shopId"],
        "ownerId": b["ownerId"] ?? b["shopId"],
        "customerId": user.uid,
        "customerName": displayName(b),
        "shopName": b["shopName"] ?? "",
        "serviceName": b["serviceName"] ?? "",
        "type": widget.type,
        "method": "gcash",
        "amount": amount,
        "reference": reference,
        "proofUrl": proofUrl,
      });

      if (!mounted) return;
      await showSuccessDialog(
        context,
        "Your payment was sent. The shop will verify it, and the request updates when they do.",
        title: "Payment sent",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      await showErrorDialog(context, "Failed to send the payment: $e");
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  // a colored notice box with an icon
  Widget notice(String text, MaterialColor color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color.shade800),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isDown ? "Pay Down Payment" : "Pay Balance")),
      body: loadingShop
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // amount
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF6A1B9A),
                            Color(0xFF9C27B0),
                            Color(0xFFEC407A),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          Text(
                            widget.booking["serviceName"] ?? "",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            widget.booking["shopName"] ?? "",
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            isDown ? "Down payment" : "Remaining balance",
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                          Text(
                            formatPrice(amount),
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // how to pay
                    Container(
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
                              Icon(
                                hasGcash
                                    ? Icons.phone_android
                                    : Icons.storefront_outlined,
                                size: 20,
                                color: Colors.purple.shade700,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                hasGcash ? "Pay by GCash" : "Pay at the shop",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          if (hasGcash) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.blue.shade100),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Send exactly ${formatPrice(amount)} to this GCash account:",
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    gcashNumber,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue.shade800,
                                    ),
                                  ),
                                  Text(gcashName),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              controller: refCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(13),
                              ],
                              validator: (v) {
                                final t = (v ?? "").trim();
                                if (t.isEmpty) {
                                  return "Reference number is required.";
                                }
                                if (t.length != 13) {
                                  return "The GCash reference number has 13 digits.";
                                }
                                return null;
                              },
                              decoration: const InputDecoration(
                                labelText: "GCash Reference Number",
                                helperText:
                                    "Shown on your GCash receipt after sending",
                                prefixIcon: Icon(Icons.tag),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              "Screenshot of your GCash receipt (optional)",
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            GestureDetector(
                              onTap: saving ? null : pickProof,
                              child: Container(
                                height: 150,
                                decoration: BoxDecoration(
                                  color: Colors.purple.shade50,
                                  border: Border.all(
                                    color: Colors.purple.shade200,
                                    width: 1.5,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: proof == null
                                    ? Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_a_photo_outlined,
                                            color: Colors.purple.shade400,
                                            size: 30,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            "Tap to upload",
                                            style: TextStyle(
                                              color: Colors.purple.shade700,
                                            ),
                                          ),
                                        ],
                                      )
                                    : ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.file(
                                          proof!,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            notice(
                              "Prefer to pay in cash? Pay at the shop. The shop records it and the request updates by itself.",
                              Colors.amber,
                              Icons.info_outline,
                            ),
                          ] else
                            notice(
                              "This shop has not set up GCash. Pay ${formatPrice(amount)} in cash at the shop. The shop records your payment and the request updates by itself.",
                              Colors.amber,
                              Icons.info_outline,
                            ),
                        ],
                      ),
                    ),

                    if (hasGcash) ...[
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: saving ? null : submit,
                          child: saving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text("Submit Payment"),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ),
    );
  }
}