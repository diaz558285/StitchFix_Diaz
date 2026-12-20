import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/owner/owner_request_details_page.dart';

// Booking Management: the customer requests sent to this owner's shop.
// (Shown as the "Requests" tab of the owner home page.)
class OwnerRequestsPage extends StatefulWidget {
  const OwnerRequestsPage({super.key});

  @override
  State<OwnerRequestsPage> createState() => _OwnerRequestsPageState();
}

class _OwnerRequestsPageState extends State<OwnerRequestsPage> {
  final FirestoreService service = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  final TextEditingController searchCtrl = TextEditingController();
  final List<String> statuses = [
    "all",
    "pending",
    "quoted",
    "awaiting_payment",
    "confirmed",
    "received",
    "in_progress",
    "ready",
    "completed",
    "rejected",
    "cancelled",
  ];

  String searchText = "";
  String selectedStatus = "all";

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
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Text(
            "Customer Requests",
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
              hintText: "Search customer or service...",
              prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
            ),
          ),
        ),

        // status filter
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: InputDecorator(
            decoration: InputDecoration(
              prefixIcon: Icon(
                Icons.filter_list,
                color: Colors.purple.shade400,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 2,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedStatus,
                isExpanded: true,
                items: statuses.map((s) {
                  return DropdownMenuItem(
                    value: s,
                    child: Text(s == "all" ? "All Requests" : statusText(s)),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => selectedStatus = value);
                },
              ),
            ),
          ),
        ),

        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: service.getShopBookings(uid),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final List<QueryDocumentSnapshot> docs = snapshot.data!.docs
                  .toList();
              sortNewestFirst(docs);

              // filter by status + search text
              final requests = docs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                if (selectedStatus != "all" &&
                    (data["status"] ?? "pending") != selectedStatus) {
                  return false;
                }
                final text =
                    "${data["firstName"] ?? ""} ${data["lastName"] ?? ""} ${data["serviceName"] ?? ""} ${data["clothingType"] ?? ""}"
                        .toLowerCase();
                return text.contains(searchText);
              }).toList();

              if (requests.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.7),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.inbox_outlined,
                          size: 36,
                          color: Colors.purple.shade300,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "No customer requests found.",
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                itemCount: requests.length,
                itemBuilder: (context, index) {
                  final doc = requests[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final String status = data["status"] ?? "pending";
                  final preferred = data["preferredDate"];
                  final dateText = preferred is Timestamp
                      ? formatDate(preferred.toDate())
                      : "-";

                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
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
                            color: statusColor(status),
                            width: 5,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.purple.shade100,
                                child: Icon(
                                  Icons.person,
                                  color: Colors.purple.shade700,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName(data),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      data["serviceName"] ?? "",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor(status),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  statusText(status),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 15,
                                color: Colors.indigo.shade300,
                              ),
                              const SizedBox(width: 6),
                              Text(dateText),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.checkroom,
                                size: 15,
                                color: Colors.teal.shade300,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  data["clothingType"] ?? "",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                  ),
                                  child: const Text("View & Manage"),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => OwnerRequestDetailsPage(
                                          bookingId: doc.id,
                                        ),
                                      ),
                                    );
                                  },
                                ),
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
        ),
      ],
    );
  }
}