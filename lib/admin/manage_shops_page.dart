import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/admin/admin_shop_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Manage Shops: review the registered shops, approve or reject them.
// (Shown as the "Shops" tab of the admin home page.)
class ManageShopsPage extends StatefulWidget {
  final String initialFilter; // "all", "pending", "approved" or "rejected"

  const ManageShopsPage({super.key, this.initialFilter = "pending"});

  @override
  State<ManageShopsPage> createState() => _ManageShopsPageState();
}

class _ManageShopsPageState extends State<ManageShopsPage> {
  final FirestoreService service = FirestoreService();
  final TextEditingController searchCtrl = TextEditingController();
  final List<String> filters = ["all", "pending", "approved", "rejected"];

  String searchText = "";
  late String selectedFilter = widget.initialFilter;

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // title
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Text(
            "Manage Shops",
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
        ),

        // search
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: searchCtrl,
            onChanged: (value) {
              setState(() => searchText = value.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: "Search shop name or city...",
              prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
            ),
          ),
        ),

        // status filter chips
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: filters.map((f) {
              final bool selected = selectedFilter == f;
              return ChoiceChip(
                label: Text(f == "all" ? "All" : shopStatusLabel(f)),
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
                  color: selected
                      ? Colors.purple.shade700
                      : Colors.grey.shade300,
                ),
                onSelected: (_) => setState(() => selectedFilter = f),
              );
            }).toList(),
          ),
        ),

        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: service.getAllShops(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              // filter by status + search text
              final shops = snapshot.data!.docs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                final status = data["status"] ?? "pending";
                if (selectedFilter != "all" && status != selectedFilter) {
                  return false;
                }
                final text = "${data["name"] ?? ""} ${data["city"] ?? ""}"
                    .toLowerCase();
                return text.contains(searchText);
              }).toList();

              if (shops.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.storefront_outlined,
                          size: 36,
                          color: Colors.purple.shade300,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "No shops found.",
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: shops.length,
                itemBuilder: (context, index) {
                  final doc = shops[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final String status = data["status"] ?? "pending";
                  final String name = data["name"] ?? "";

                  return Card(
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: shopStatusColor(status),
                            width: 5,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: ShopImage(
                                  url: data["imageUrl"],
                                  width: 64,
                                  height: 64,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.location_on_outlined,
                                          size: 14,
                                          color: Colors.grey.shade600,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            data["city"] ?? "",
                                            style: TextStyle(
                                              color: Colors.grey.shade700,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.phone_outlined,
                                          size: 14,
                                          color: Colors.grey.shade600,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            data["phone"] ?? "",
                                            style: TextStyle(
                                              color: Colors.grey.shade700,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (data["suspended"] == true)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 4),
                                        child: Text(
                                          "Owner deactivated",
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: shopStatusColor(status),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  shopStatusLabel(status),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                  ),
                                  child: const Text("View"),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => AdminShopDetailsPage(
                                          shopId: doc.id,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (status != "approved") ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                    ),
                                    child: const Text("Approve"),
                                    onPressed: () => changeShopStatus(
                                      context,
                                      doc.id,
                                      name,
                                      "approved",
                                    ),
                                  ),
                                ),
                              ],
                              if (status != "rejected") ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                    ),
                                    child: const Text("Reject"),
                                    onPressed: () => changeShopStatus(
                                      context,
                                      doc.id,
                                      name,
                                      "rejected",
                                    ),
                                  ),
                                ),
                              ],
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
        ),
      ],
    );
  }
}