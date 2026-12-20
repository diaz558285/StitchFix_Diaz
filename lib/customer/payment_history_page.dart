import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/customer/booking_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// On-screen receipt of one verified payment.
Future<void> showReceipt(BuildContext context, Map<String, dynamic> p) {
  final bool gcash = p["method"] == "gcash";
  final verified = p["verifiedAt"];

  Widget row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  return showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.purple.shade50,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.receipt_long,
          color: Colors.purple.shade700,
          size: 32,
        ),
      ),
      title: const Text("Payment Receipt", textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    "Amount paid",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green.shade800,
                    ),
                  ),
                  Text(
                    formatPrice(p["amount"]),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade800,
                    ),
                  ),
                ],
              ),
            ),
            row("Shop", "${p["shopName"] ?? ""}"),
            row("Service", "${p["serviceName"] ?? ""}"),
            row("Payment", paymentTypeText(p["type"] ?? "")),
            row("Method", paymentMethodText(p["method"] ?? "")),
            if (gcash) row("Reference", "${p["reference"] ?? "-"}"),
            row("Amount", formatPrice(p["amount"])),
            row(
              "Paid on",
              verified is Timestamp ? formatDate(verified.toDate()) : "-",
            ),
            row("Status", "Verified by the shop"),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text("OK"),
        ),
      ],
    ),
  );
}

// Customer: every payment made, newest first. Tap a verified payment for its receipt, or any other payment to open its request
class PaymentHistoryPage extends StatefulWidget {
  const PaymentHistoryPage({super.key});

  @override
  State<PaymentHistoryPage> createState() => _PaymentHistoryPageState();
}

class _PaymentHistoryPageState extends State<PaymentHistoryPage> {
  final FirestoreService service = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  final List<String> filters = [
    "all",
    "awaiting_verification",
    "verified",
    "rejected",
  ];
  String selectedFilter = "all";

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Payment History")),
      body: StreamBuilder<QuerySnapshot>(
        stream: service.getMyPayments(uid),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<QueryDocumentSnapshot> docs = snapshot.data!.docs.toList();
          sortNewestFirst(docs);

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
                      Icons.payments_outlined,
                      size: 36,
                      color: Colors.purple.shade300,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "You have no payments yet.",
                    style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
                  ),
                ],
              ),
            );
          }

          // total of the verified payments 
          num paid = 0;
          for (final d in docs) {
            final p = d.data() as Map<String, dynamic>;
            if (p["status"] == "verified" &&
                p["refunded"] != true &&
                p["amount"] is num) {
              paid += p["amount"] as num;
            }
          }

          final shown = docs.where((d) {
            final p = d.data() as Map<String, dynamic>;
            final status = (p["status"] ?? "awaiting_verification").toString();
            return selectedFilter == "all" || status == selectedFilter;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // total paid
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.teal.shade700, Colors.teal.shade400],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        "Total paid (verified)",
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                    Text(
                      formatPrice(paid),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: filters.map((f) {
                  final bool selected = selectedFilter == f;
                  return ChoiceChip(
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
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),

              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      "No payments in this filter.",
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                )
              else
                ...shown.map((d) {
                  final p = d.data() as Map<String, dynamic>;
                  final String status = p["status"] ?? "awaiting_verification";
                  final created = p["createdAt"];
                  final bool refunded = p["refunded"] == true;
                  final Color color = refunded
                      ? Colors.blueGrey
                      : (status == "verified"
                            ? Colors.green
                            : (status == "rejected"
                                  ? Colors.red
                                  : Colors.orange));
                  final String label = refunded
                      ? "Refunded"
                      : (status == "verified"
                            ? "Verified"
                            : (status == "rejected"
                                  ? "Rejected"
                                  : "To verify"));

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
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: color, width: 5),
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        onTap: () {
                          if (status == "verified") {
                            showReceipt(context, p);
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BookingDetailsPage(
                                  bookingId: (p["bookingId"] ?? "").toString(),
                                ),
                              ),
                            );
                          }
                        },
                        title: Text(
                          "${p["serviceName"] ?? ""}",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          "${p["shopName"] ?? ""}\n${paymentTypeText(p["type"] ?? "")} • ${paymentMethodText(p["method"] ?? "")}${created is Timestamp ? " • ${formatDate(created.toDate())}" : ""}",
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatPrice(p["amount"]),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.purple.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
