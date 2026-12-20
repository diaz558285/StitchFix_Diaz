import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/customer/booking_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Admin: every booking in the system (view only), with a status filter.
class AdminBookingsPage extends StatefulWidget {
  const AdminBookingsPage({super.key});

  @override
  State<AdminBookingsPage> createState() => _AdminBookingsPageState();
}

class _AdminBookingsPageState extends State<AdminBookingsPage> {
  final FirestoreService service = FirestoreService();
  final List<String> filters = [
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
  String selectedFilter = "all";
  String query = ""; // what the admin typed in the search box

  String filterLabel(String f) => f == "all" ? "All" : statusText(f);

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget pill(String text, Color color, {double fontSize = 12}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget infoLine(IconData icon, String text, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: Colors.grey.shade600),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }

  Widget emptyState(IconData icon, String message) {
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
            child: Icon(icon, size: 36, color: Colors.purple.shade300),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("All Bookings")),
      body: Column(
        children: [
          SearchField(
            hint: "Search service, shop or customer",
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
          ),
          // status filter chips (scroll sideways on small phones)
          Container(
            color: Colors.transparent,
            child: SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                children: filters.map((f) {
                  final bool selected = selectedFilter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filterLabel(f)),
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
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: service.getAllBookings(),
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

                final filtered = docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final status = (data["status"] ?? "pending").toString();
                  final bool statusOk =
                      selectedFilter == "all" || status == selectedFilter;
                  return statusOk &&
                      matchesSearch(query, [
                        data["serviceName"],
                        data["shopName"],
                        displayName(data),
                      ]);
                }).toList();

                if (filtered.isEmpty) {
                  return emptyState(
                    Icons.assignment_outlined,
                    "No bookings found.",
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final doc = filtered[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final status = (data["status"] ?? "pending").toString();
                    final payStatus = (data["paymentStatus"] ?? "unpaid")
                        .toString();
                    final created = data["createdAt"];
                    final customer = displayName(data).trim();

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
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BookingDetailsPage(
                                bookingId: doc.id,
                                readOnly: true,
                              ),
                            ),
                          );
                        },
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
                              // service + status
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      "${data["serviceName"] ?? ""}",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  pill(statusText(status), statusColor(status)),
                                ],
                              ),
                              infoLine(
                                Icons.storefront_outlined,
                                "${data["shopName"] ?? ""}",
                              ),
                              infoLine(
                                Icons.person_outline,
                                customer +
                                    (created is Timestamp
                                        ? "  •  ${formatDate(created.toDate())}"
                                        : ""),
                                maxLines: 2,
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: Divider(height: 1),
                              ),
                              // price + payment status (only after a quotation)
                              Row(
                                children: [
                                  Text(
                                    formatPrice(bookingTotal(data)),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.purple.shade700,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (hasQuote(data))
                                    pill(
                                      paymentStatusText(payStatus),
                                      paymentStatusColor(payStatus),
                                      fontSize: 11,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}