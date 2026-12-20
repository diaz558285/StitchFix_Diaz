import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/customer/booking_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Admin: every payment in the system (view only), with totals and a filter.
// Only the shop owner can verify or reject a payment.
class AdminPaymentsPage extends StatefulWidget {
  const AdminPaymentsPage({super.key});

  @override
  State<AdminPaymentsPage> createState() => _AdminPaymentsPageState();
}

class _AdminPaymentsPageState extends State<AdminPaymentsPage> {
  final FirestoreService service = FirestoreService();
  final List<String> filters = [
    "all",
    "awaiting_verification",
    "verified",
    "rejected",
  ];
  String selectedFilter = "all";
  String query = ""; // what the admin typed in the search box

  String filterLabel(String f) {
    switch (f) {
      case "awaiting_verification":
        return "To verify";
      case "verified":
        return "Verified";
      case "rejected":
        return "Rejected";
      default:
        return "All";
    }
  }

  Color filterColor(String f) {
    switch (f) {
      case "verified":
        return Colors.green;
      case "rejected":
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget summaryTile(
    IconData icon,
    String label,
    String value,
    MaterialColor color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: color.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color.shade700),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color.shade700,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Payments Overview")),
      body: StreamBuilder<QuerySnapshot>(
        stream: service.getAllPayments(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<QueryDocumentSnapshot> docs = snapshot.data!.docs.toList();
          sortNewestFirst(docs);

          // totals
          num collected = 0;
          int toVerify = 0;
          int rejected = 0;
          for (final d in docs) {
            final p = d.data() as Map<String, dynamic>;
            final status = (p["status"] ?? "awaiting_verification").toString();
            if (status == "verified") {
              if (p["refunded"] != true && p["amount"] is num) {
                collected += p["amount"] as num;
              }
            } else if (status == "rejected") {
              rejected++;
            } else {
              toVerify++;
            }
          }

          final filtered = docs.where((d) {
            final p = d.data() as Map<String, dynamic>;
            final status = (p["status"] ?? "awaiting_verification").toString();
            final bool statusOk =
                selectedFilter == "all" || status == selectedFilter;
            return statusOk &&
                matchesSearch(query, [
                  p["serviceName"],
                  p["shopName"],
                  p["customerName"],
                ]);
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Row(
                  children: [
                    summaryTile(
                      Icons.check_circle_outline,
                      "Collected",
                      formatPrice(collected),
                      Colors.green,
                    ),
                    const SizedBox(width: 8),
                    summaryTile(
                      Icons.hourglass_empty,
                      "To verify",
                      "$toVerify",
                      Colors.orange,
                    ),
                    const SizedBox(width: 8),
                    summaryTile(
                      Icons.cancel_outlined,
                      "Rejected",
                      "$rejected",
                      Colors.red,
                    ),
                  ],
                ),
              ),
              SearchField(
                hint: "Search service, shop or customer",
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
              ),
              SizedBox(
                height: 56,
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
              Expanded(
                child: filtered.isEmpty
                    ? Center(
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
                                Icons.payments_outlined,
                                size: 36,
                                color: Colors.purple.shade300,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              "No payments found.",
                              style: TextStyle(
                                fontSize: 15,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final p =
                              filtered[index].data() as Map<String, dynamic>;
                          final status =
                              (p["status"] ?? "awaiting_verification")
                                  .toString();
                          final created = p["createdAt"];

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
                                      bookingId: (p["bookingId"] ?? "")
                                          .toString(),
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
                                      color: filterColor(status),
                                      width: 5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "${p["serviceName"] ?? ""}",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          infoLine(
                                            Icons.storefront_outlined,
                                            "${p["shopName"] ?? ""}",
                                          ),
                                          infoLine(
                                            Icons.person_outline,
                                            "${p["customerName"] ?? ""}",
                                          ),
                                          infoLine(
                                            Icons.receipt_long_outlined,
                                            "${paymentTypeText(p["type"] ?? "")}  •  ${paymentMethodText(p["method"] ?? "")}${created is Timestamp ? "  •  ${formatDate(created.toDate())}" : ""}",
                                            maxLines: 2,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          formatPrice(p["amount"]),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Colors.purple.shade700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: filterColor(status),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: Text(
                                            filterLabel(status),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}