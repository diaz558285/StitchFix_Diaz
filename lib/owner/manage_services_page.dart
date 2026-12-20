import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/owner/service_form_page.dart';

// The owner's list of services (add, edit and delete).
class ManageServicesPage extends StatefulWidget {
  const ManageServicesPage({super.key});

  @override
  State<ManageServicesPage> createState() => _ManageServicesPageState();
}

class _ManageServicesPageState extends State<ManageServicesPage> {
  final FirestoreService service = FirestoreService();
  // the shop id is the owner's user id
  final String shopId = FirebaseAuth.instance.currentUser!.uid;

  void openForm({String? serviceId, Map<String, dynamic>? existing}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ServiceFormPage(serviceId: serviceId, existing: existing),
      ),
    );
  }

  Future<void> confirmDelete(String serviceId, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete Service?"),
        content: Text("Remove \"$name\" from your shop?"),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("Delete"),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await service.deleteService(shopId, serviceId);
      if (!mounted) return;
      await showSuccessDialog(
        context,
        "The service was deleted.",
        title: "Service deleted",
      );
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, "Failed to delete the service: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Manage Services")),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.purple.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text("Add Service"),
        onPressed: () => openForm(),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: service.getServices(shopId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.content_cut,
                      size: 36,
                      color: Colors.purple.shade300,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "No services yet. Tap \"Add Service\".",
                    style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final photos = servicePhotos(data);
              final duration = (data["duration"] ?? "").toString();
              final description = (data["description"] ?? "").toString();

              return Card(
                elevation: 0,
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                margin: const EdgeInsets.symmetric(vertical: 5),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: Colors.purple.shade300, width: 5),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: photos.isEmpty
                            ? null
                            : () => openImageViewer(context, photos),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ShopImage(
                            url: photos.isEmpty ? null : photos.first,
                            width: 80,
                            height: 80,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              data["name"] ?? "",
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatPrice(data["price"]),
                              style: TextStyle(
                                color: Colors.purple.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (duration.isNotEmpty)
                              Text(
                                "Estimated completion time: $duration",
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              photos.isEmpty
                                  ? "No photo yet - tap Edit to add one"
                                  : "${photos.length} photo${photos.length == 1 ? "" : "s"}",
                              style: TextStyle(
                                fontSize: 12,
                                color: photos.isEmpty
                                    ? Colors.red
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.edit, color: Colors.blue.shade600),
                            onPressed: () =>
                                openForm(serviceId: doc.id, existing: data),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () =>
                                confirmDelete(doc.id, data["name"] ?? ""),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
