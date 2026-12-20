import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Admin: the permit and valid ID (front and back) uploaded by the shop owner.
// For an approved shop, the admin can ask the owner for updated documents if there is a renewal or concern regarding the business permit.
class ShopDocumentsSection extends StatelessWidget {
  final String shopId;
  final String status; // the shop's status(pending, approved or rejected)

  ShopDocumentsSection({
    super.key,
    required this.shopId,
    this.status = "pending",
  });

  final FirestoreService service = FirestoreService();

  Widget photo(String title, String url) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.image_outlined,
                size: 16,
                color: Colors.purple.shade400,
              ),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ShopImage(
              url: url,
              width: double.infinity,
              height: 190,
              fullView: true, // tap to view full screen
            ),
          ),
        ],
      ),
    );
  }

  Widget infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? "-" : value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // Asks the owner for new documents (the reason is required).
  Future<void> requestUpdate(BuildContext context) async {
    final reasonCtrl = TextEditingController();
    String? errorText;

    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Request Updated Documents"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "The owner will be asked to upload new documents. Tell them why:",
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                inputFormatters: [LengthLimitingTextInputFormatter(150)],
                decoration: InputDecoration(
                  labelText: "Reason",
                  hintText: "e.g. Permit expired",
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            ElevatedButton(
              child: const Text("Send Request"),
              onPressed: () {
                final text = reasonCtrl.text.trim();
                if (text.length < 5) {
                  setDialogState(
                    () => errorText =
                        "Please enter a reason (at least 5 characters).",
                  );
                  return;
                }
                Navigator.pop(dialogContext, text);
              },
            ),
          ],
        ),
      ),
    );
    if (reason == null) return;

    try {
      await service.requestDocumentUpdate(shopId, reason);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "Request sent to the shop owner.",
        title: "Request sent",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to send the request: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  color: Colors.indigo.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.description_outlined,
                  size: 18,
                  color: Colors.indigo.shade700,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "Business Documents",
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const Divider(height: 22),
          StreamBuilder<DocumentSnapshot>(
            stream: service.getShopDocuments(shopId),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text("Error: ${snapshot.error}");
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(8),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              if (!snapshot.data!.exists) {
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: Colors.red.shade700,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          "No documents uploaded yet. The shop cannot be approved until the owner uploads a business permit and a valid ID.",
                        ),
                      ),
                    ],
                  ),
                );
              }

              final data = snapshot.data!.data() as Map<String, dynamic>;
              final updated = data["updatedAt"];
              final idType = (data["idType"] ?? "").toString();
              final idBackUrl = (data["idBackUrl"] ?? "").toString();
              final bool requested = data["updateRequested"] == true;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  infoRow("Permit type", (data["permitType"] ?? "").toString()),
                  infoRow("Number", (data["permitNumber"] ?? "").toString()),
                  infoRow("ID type", idType),
                  infoRow(
                    "Submitted",
                    updated is Timestamp ? formatDate(updated.toDate()) : "-",
                  ),

                  // update request
                  if (requested)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        border: Border.all(color: Colors.orange),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.hourglass_top,
                            size: 18,
                            color: Colors.orange.shade800,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Updated documents requested: ${data["updateReason"] ?? ""}\nWaiting for the owner to upload them.",
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (status == "approved")
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text("Request Updated Documents"),
                        onPressed: () => requestUpdate(context),
                      ),
                    ),

                  photo(
                    (data["permitType"] ?? "Business permit").toString(),
                    (data["permitUrl"] ?? "").toString(),
                  ),
                  photo("ID front", (data["idUrl"] ?? "").toString()),
                  if (idBackUrl.isNotEmpty)
                    photo("ID back", idBackUrl)
                  else if (idType != "Passport")
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        "The back of the ID was not uploaded.",
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.touch_app_outlined,
                        size: 14,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "Tap a photo to view it full screen.",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
