import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/customer/service_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/rating_widgets.dart';

// Shop Details, Services and Reviews Page
class ShopDetailsPage extends StatelessWidget {
  final String shopId;
  final Map<String, dynamic> shop;

  ShopDetailsPage({super.key, required this.shopId, required this.shop});

  final FirestoreService service = FirestoreService();

  void openServiceDetails(
    BuildContext context,
    String serviceId,
    Map<String, dynamic> data,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceDetailsPage(
          shopId: shopId,
          shop: shop,
          serviceId: serviceId,
          service: data,
        ),
      ),
    );
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget iconBubble(IconData icon, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: color.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: color.shade700),
    );
  }

  Widget sectionHeader(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Shop Details")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ShopImage(
              url: shop["imageUrl"],
              width: double.infinity,
              height: 170,
              fullView: true,
            ),
          ),
          const SizedBox(height: 14),

          // name, rating, address, phone
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shop["name"] ?? "",
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                ShopRatingSummary(shopId: shopId, size: 18),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    iconBubble(Icons.location_on, Colors.orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(shop["address"] ?? shop["city"] ?? ""),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    iconBubble(Icons.phone, Colors.teal),
                    const SizedBox(width: 10),
                    Expanded(child: Text(shop["phone"] ?? "")),
                  ],
                ),
              ],
            ),
          ),

          sectionHeader("Available Services", Colors.purple.shade400),
          StreamBuilder<QuerySnapshot>(
            stream: service.getServices(shopId),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text("Error: ${snapshot.error}");
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!.docs;
              if (docs.isEmpty) {
                return Text(
                  "This shop has no services listed yet.",
                  style: TextStyle(color: Colors.grey.shade700),
                );
              }

              return Column(
                children: docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final photos = servicePhotos(data);
                  final duration = (data["duration"] ?? "").toString();

                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    child: InkWell(
                      onTap: () => openServiceDetails(context, doc.id, data),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: Colors.purple.shade300,
                              width: 5,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ShopImage(
                                url: photos.isEmpty ? null : photos.first,
                                width: 80,
                                height: 80,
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
                                    data["description"] ?? "",
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    "View details & request this service",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.purple.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              color: Colors.grey.shade400,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),

          // customer reviews
          sectionHeader("Ratings & Reviews", Colors.amber.shade600),
          StreamBuilder<QuerySnapshot>(
            stream: service.getShopReviews(shopId),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text("Error: ${snapshot.error}");
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final List<QueryDocumentSnapshot> docs = snapshot.data!.docs
                  .toList();
              sortNewestFirst(docs);

              if (docs.isEmpty) {
                return Text(
                  "No reviews yet.",
                  style: TextStyle(color: Colors.grey.shade700),
                );
              }

              return Column(
                children: docs.take(10).map((doc) {
                  final review = doc.data() as Map<String, dynamic>;
                  final comment = (review["comment"] ?? "").toString();
                  final created = review["createdAt"];
                  final String reviewer = (review["customerName"] ?? "Customer")
                      .toString();

                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: Colors.purple.shade100,
                            child: Text(
                              reviewer.isEmpty
                                  ? "?"
                                  : reviewer[0].toUpperCase(),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.purple.shade800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        review["customerName"] ?? "Customer",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      created is Timestamp
                                          ? formatDate(created.toDate())
                                          : "",
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                StarRow(
                                  rating:
                                      (review["rating"] as num?)?.toDouble() ??
                                      0,
                                  size: 16,
                                ),
                                if (comment.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(comment),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}