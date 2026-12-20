import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/admin/shop_documents_section.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Shop status -> text and color (pending, approved, rejected)
String shopStatusLabel(String status) {
  if (status == "approved") return "Approved";
  if (status == "rejected") return "Rejected";
  return "Pending";
}

Color shopStatusColor(String status) {
  if (status == "approved") return Colors.green;
  if (status == "rejected") return Colors.red;
  return Colors.orange;
}

// Approve / reject a shop. Rejecting needs a reason (the owner sees it),
// and a shop with no services cannot be approved.
// Used by the shops list and by the details page.
Future<void> changeShopStatus(
  BuildContext context,
  String shopId,
  String shopName,
  String status,
) async {
  final FirestoreService service = FirestoreService();
  String reason = "";

  if (status == "approved") {
    final documentsSnap = await service.getShopDocumentsOnce(shopId);
    if (!documentsSnap.exists) {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "The owner has not uploaded a business permit and valid ID yet. Ask the owner to upload them before approving.",
        title: "Cannot approve",
      );
      return;
    }

    final servicesSnap = await service.getServices(shopId).first;
    if (servicesSnap.docs.isEmpty) {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This shop has no services yet. Ask the owner to add at least one service before approving.",
        title: "Cannot approve",
      );
      return;
    }
  }

  if (status == "rejected") {
    if (!context.mounted) return;
    final reasonCtrl = TextEditingController();
    String? errorText;

    final enteredReason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Reject Shop?"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "\"$shopName\" will be hidden from customers. Tell the owner why:",
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: "Reason",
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
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text("Reject"),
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

    if (enteredReason == null) return;
    reason = enteredReason;
  }

  try {
    await service.updateShopStatus(shopId, status, reason: reason);
    if (!context.mounted) return;
    await showSuccessDialog(
      context,
      "$shopName was ${status == "approved" ? "approved" : "rejected"}.",
      title: "Shop updated",
    );
  } catch (e) {
    if (!context.mounted) return;
    await showErrorDialog(context, "Failed to update the shop: $e");
  }
}

// Submitted information of one shop (admin side).
class AdminShopDetailsPage extends StatelessWidget {
  final String shopId;

  AdminShopDetailsPage({super.key, required this.shopId});

  final FirestoreService service = FirestoreService();

  Widget infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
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

  // A white card with an icon + title header and the given content.
  Widget sectionCard({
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

  Widget noticeBox(String text, MaterialColor color, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color.shade900)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Shop Details")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: service.getShop(shopId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.data!.exists) {
            return const Center(child: Text("This shop no longer exists."));
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final String status = data["status"] ?? "pending";
          final String name = data["name"] ?? "";
          final String ownerId = data["ownerId"] ?? shopId;
          final List categories = data["categories"] ?? [];
          final created = data["createdAt"];

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ShopImage(
                  url: data["imageUrl"],
                  width: double.infinity,
                  height: 200,
                  fullView: true,
                ),
              ),
              const SizedBox(height: 14),

              // name + status
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: shopStatusColor(status),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      shopStatusLabel(status),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),

              if (data["suspended"] == true)
                noticeBox(
                  "The owner's account is deactivated. This shop is hidden from customers.",
                  Colors.red,
                  Icons.block,
                ),
              if (status == "rejected" &&
                  (data["rejectionReason"] ?? "").toString().isNotEmpty)
                noticeBox(
                  "Rejection reason: ${data["rejectionReason"]}",
                  Colors.red,
                  Icons.info_outline,
                ),

              sectionCard(
                icon: Icons.storefront_outlined,
                title: "Shop Information",
                color: Colors.purple,
                children: [
                  infoRow("Address", (data["address"] ?? "").toString()),
                  infoRow("City", (data["city"] ?? "").toString()),
                  infoRow("Contact", (data["phone"] ?? "").toString()),
                  infoRow(
                    "Registered",
                    created is Timestamp ? formatDate(created.toDate()) : "-",
                  ),
                  if (categories.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: categories
                          .map(
                            (c) => Chip(
                              label: Text(c.toString()),
                              backgroundColor: Colors.purple.shade50,
                              labelStyle: TextStyle(
                                color: Colors.purple.shade800,
                                fontSize: 12,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),

              // owner
              sectionCard(
                icon: Icons.person_outline,
                title: "Shop Owner",
                color: Colors.blue,
                children: [
                  StreamBuilder<DocumentSnapshot>(
                    stream: service.getUser(ownerId),
                    builder: (context, ownerSnap) {
                      if (!ownerSnap.hasData || !ownerSnap.data!.exists) {
                        return infoRow("Owner", "Not found");
                      }
                      final o = ownerSnap.data!.data() as Map<String, dynamic>;
                      return Column(
                        children: [
                          infoRow("Name", displayName(o)),
                          infoRow("Email", (o["email"] ?? "").toString()),
                        ],
                      );
                    },
                  ),
                ],
              ),

              // business documents.
              ShopDocumentsSection(shopId: shopId, status: status),

              sectionCard(
                icon: Icons.content_cut,
                title: "Services",
                color: Colors.teal,
                children: [
                  StreamBuilder<QuerySnapshot>(
                    stream: service.getServices(shopId),
                    builder: (context, serviceSnap) {
                      if (!serviceSnap.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(8),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final docs = serviceSnap.data!.docs;
                      if (docs.isEmpty) {
                        return Text(
                          "This shop has no services yet.",
                          style: TextStyle(color: Colors.grey.shade600),
                        );
                      }
                      return Column(
                        children: [
                          for (int i = 0; i < docs.length; i++) ...[
                            Builder(
                              builder: (_) {
                                final s =
                                    docs[i].data() as Map<String, dynamic>;
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    s["name"] ?? "",
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(s["description"] ?? ""),
                                  trailing: Text(
                                    formatPrice(s["price"]),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.purple.shade700,
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (i < docs.length - 1) const Divider(height: 1),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),

              // actions
              const SizedBox(height: 22),
              if (status != "approved")
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text("Approve Shop"),
                    onPressed: () =>
                        changeShopStatus(context, shopId, name, "approved"),
                  ),
                ),
              if (status != "approved" && status != "rejected")
                const SizedBox(height: 10),
              if (status != "rejected")
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                    ),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text("Reject Shop"),
                    onPressed: () =>
                        changeShopStatus(context, shopId, name, "rejected"),
                  ),
                ),
              const SizedBox(height: 10),
            ],
          );
        },
      ),
    );
  }
}