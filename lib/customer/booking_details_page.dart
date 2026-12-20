import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/customer/payment_history_page.dart';
import 'package:stitchfix/customer/payment_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/rating_widgets.dart';

// Shows the full details of one booking (customer side). Updates live.
// The customer answers the quotation, pays, and sees receipts from here.
class BookingDetailsPage extends StatelessWidget {
  final String bookingId;
  final bool readOnly; // true when the admin only views the booking

  BookingDetailsPage({
    super.key,
    required this.bookingId,
    this.readOnly = false,
  });

  final FirestoreService service = FirestoreService();

  String dateText(dynamic value) {
    if (value is Timestamp) return formatDate(value.toDate());
    return "-";
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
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

  // A white card with a colored icon + title header.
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

  Widget chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // The customer can cancel before paying: while the request is pending,
  // quoted, or waiting for the down payment (and not while a payment is
  // waiting to be verified).
  bool canCancel(Map<String, dynamic> data) {
    final String status = data["status"] ?? "pending";
    final String payStatus = data["paymentStatus"] ?? "unpaid";
    return (status == "pending" ||
            status == "quoted" ||
            status == "awaiting_payment") &&
        payStatus != "awaiting_verification";
  }

  // declining = true when the customer says no to the quotation
  Future<void> cancelBooking(
    BuildContext context, {
    bool declining = false,
  }) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(declining ? "Decline Quotation?" : "Cancel Request?"),
        content: Text(
          declining
              ? "The request will be cancelled and the shop will see that you declined. This cannot be undone."
              : "Your request will be cancelled and the shop will see it as cancelled. This cannot be undone.",
        ),
        actions: [
          TextButton(
            child: Text(declining ? "Go Back" : "Keep Request"),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(declining ? "Decline" : "Cancel Request"),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      // the shop may have answered or been paid in the meantime
      final latest = await service.getBooking(bookingId).first;
      final data = latest.data() as Map<String, dynamic>?;
      if (data == null || !canCancel(data)) {
        if (!context.mounted) return;
        await showErrorDialog(
          context,
          "This request can no longer be cancelled here. If you already paid, please contact the shop.",
          title: "Cannot cancel",
        );
        return;
      }

      await service.updateBookingStatus(bookingId, "cancelled");
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        declining
            ? "You declined the quotation."
            : "Your request was cancelled.",
        title: "Request cancelled",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to cancel request: $e");
    }
  }

  Future<void> acceptQuote(BuildContext context) async {
    try {
      final latest = await service.getBooking(bookingId).first;
      final data = latest.data() as Map<String, dynamic>?;
      if (data == null || data["status"] != "quoted") {
        if (!context.mounted) return;
        await showErrorDialog(
          context,
          "This quotation is no longer available.",
          title: "Cannot accept",
        );
        return;
      }

      await service.acceptQuote(bookingId);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "You accepted the quotation. Now pay the down payment of ${formatPrice(data["downPayment"])} by GCash, or in cash at the shop, to confirm your request.",
        title: "Quotation accepted",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to accept the quotation: $e");
    }
  }

  void openPayment(
    BuildContext context,
    Map<String, dynamic> data,
    String type,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PaymentPage(bookingId: bookingId, booking: data, type: type),
      ),
    );
  }

  Future<void> deleteReview(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete Review?"),
        content: const Text("Your rating and comment will be removed."),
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
      await service.deleteReview(bookingId);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "Your review was deleted.",
        title: "Review deleted",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to delete review: $e");
    }
  }

  // ------------------------- NEXT STEP CARD -------------------------
  Widget stepCard(BuildContext context, Map<String, dynamic> data) {
    final String status = data["status"] ?? "pending";
    final String payStatus = data["paymentStatus"] ?? "unpaid";

    String info = "";
    final List<Widget> buttons = [];

    Widget primary(String label, VoidCallback onPressed) => SizedBox(
      height: 46,
      child: ElevatedButton(onPressed: onPressed, child: Text(label)),
    );
    Widget danger(String label, VoidCallback onPressed) => SizedBox(
      height: 46,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.red,
          backgroundColor: Colors.white,
          side: const BorderSide(color: Colors.red),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );

    switch (status) {
      case "pending":
        info =
            "Waiting for the shop to review your request and send a quotation.";
        break;
      case "quoted":
        info =
          "The shop sent you a quotation. Check the price, completion time and policy below, then accept or decline it.";
        buttons.add(primary("Accept Quotation", () => acceptQuote(context)));
        buttons.add(
          danger(
            "Decline Quotation",
            () => cancelBooking(context, declining: true),
          ),
        );
        break;
      case "awaiting_payment":
        if (payStatus == "awaiting_verification") {
          info = "Your down payment is waiting for the shop to verify it.";
        } else {
          info =
            "Pay the down payment of ${formatPrice(data["downPayment"])} by GCash to confirm your request. Prefer cash? Pay it at the shop and the shop will record it.";
          buttons.add(
            primary(
              "Pay Down Payment",
              () => openPayment(context, data, "down_payment"),
            ),
          );
        }
        break;
      case "confirmed":
        info = "Your request is confirmed. Bring your item to the shop.";
        break;
      case "received":
        info = "The shop received your item.";
        break;
      case "in_progress":
        info = "The shop is working on your item.";
        break;
      case "ready":
        if (payStatus == "fully_paid") {
          info = "Everything is paid. The shop will complete your request.";
        } else if (payStatus == "awaiting_verification") {
          info = "Your payment is waiting for the shop to verify it.";
        } else {
          info =
            "Your item is ready for pickup. Pay the remaining balance of ${formatPrice(bookingBalance(data))} by GCash, or pay cash at the shop and the shop will record it.";
          buttons.add(
            primary(
              "Pay Balance",
              () => openPayment(context, data, "remaining_balance"),
            ),
          );
        }
        break;
      case "completed":
        info = "Your request is complete. Thank you!";
        break;
      case "rejected":
        info = "The shop rejected this request.";
        break;
      default:
        info = "This request was cancelled.";
    }

    // cancel is only offered before paying (a declined quotation has its own button)
    if (canCancel(data) && status != "quoted") {
      buttons.add(danger("Cancel Request", () => cancelBooking(context)));
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.purple.shade200, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_outlined, size: 20, color: Colors.purple.shade700),
              const SizedBox(width: 8),
              Text(
                "Next step",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.purple.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(info),
          for (final b in buttons) ...[const SizedBox(height: 10), b],
        ],
      ),
    );
  }

  Widget paymentCard(BuildContext context, Map<String, dynamic> p) {
    final String status = p["status"] ?? "awaiting_verification";
    final bool gcash = p["method"] == "gcash";
    final String reason = (p["rejectionReason"] ?? "").toString();

    final Color color = status == "verified"
        ? Colors.green
        : (status == "rejected" ? Colors.red : Colors.orange);
    final String label = status == "verified"
        ? "Verified"
        : (status == "rejected" ? "Rejected" : "To verify");

    return Card(
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "${paymentTypeText(p["type"] ?? "")}  •  ${formatPrice(p["amount"])}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              gcash
                  ? "GCash  •  Ref: ${p["reference"] ?? "-"}"
                  : "Cash (paid at the shop)",
            ),
            Text(
              dateText(p["createdAt"]),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            if (status == "rejected" && reason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  "The shop rejected it: $reason",
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            if (status == "verified")
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.receipt_long, size: 18),
                  label: const Text("View Receipt"),
                  onPressed: () => showReceipt(context, p),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Booking Details")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: service.getBooking(bookingId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.data!.exists) {
            return const Center(child: Text("This booking no longer exists."));
          }

          final booking = snapshot.data!.data() as Map<String, dynamic>;
          final String status = booking["status"] ?? "pending";
          final String payStatus = booking["paymentStatus"] ?? "unpaid";
          final bool quoted = hasQuote(booking);
          final imageUrl = (booking["imageUrl"] ?? "").toString();
          final details = (booking["details"] ?? "").toString();
          final fullName = displayName(booking).trim();
          final rejectionReason = (booking["rejectionReason"] ?? "").toString();
          final cancelReason = (booking["cancelReason"] ?? "").toString();
          final refundNote = booking["refundStatus"] == "refunded"
              ? "\nDown payment: refunded to you."
              : (booking["refundStatus"] == "kept"
                    ? "\nDown payment: kept by the shop."
                    : "");
          final quoteNote = (booking["quoteNote"] ?? "").toString();
          final quotedDuration = (booking["quotedDuration"] ?? "").toString();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Shop + status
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
                    Row(
                      children: [
                        Icon(
                          Icons.storefront,
                          size: 22,
                          color: Colors.purple.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            booking["shopName"] ?? "",
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        chip(statusText(status), statusColor(status)),
                        if (quoted)
                          chip(
                            paymentStatusText(payStatus),
                            paymentStatusColor(payStatus),
                          ),
                      ],
                    ),
                    if (status == "cancelled" && cancelReason.isNotEmpty)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "Cancelled by the shop. Reason: $cancelReason$refundNote",
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    if (status == "rejected" && rejectionReason.isNotEmpty)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "Reason: $rejectionReason",
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // what to do next (not shown to the admin)
              if (!readOnly) ...[
                stepCard(context, booking),
                const SizedBox(height: 14),
              ],

              // Service
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.purple.shade50, Colors.pink.shade50],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.purple.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.content_cut,
                          size: 20,
                          color: Colors.purple.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            booking["serviceName"] ?? "",
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          formatPrice(booking["servicePrice"]),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.purple.shade800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Listed price",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),

              // quotation and payments
              if (quoted) ...[
                sectionCard(
                  icon: Icons.request_quote_outlined,
                  title: "Quotation & Payment",
                  color: Colors.teal,
                  children: [
                    infoRow("Total price", formatPrice(booking["quotedPrice"])),
                    infoRow(
                      "Down payment",
                      formatPrice(booking["downPayment"]),
                    ),
                    infoRow("Paid so far", formatPrice(bookingPaid(booking))),
                    infoRow("Balance", formatPrice(bookingBalance(booking))),
                    if (quotedDuration.isNotEmpty)
                      infoRow("Est. completion", quotedDuration),
                    if (quoteNote.isNotEmpty) infoRow("Shop's note", quoteNote),
                    const SizedBox(height: 10),
                    const PolicyNote(),
                  ],
                ),
                sectionCard(
                  icon: Icons.payments_outlined,
                  title: "Payments",
                  color: Colors.green,
                  children: [
                    StreamBuilder<QuerySnapshot>(
                      stream: service.getBookingPayments(bookingId),
                      builder: (context, paySnap) {
                        if (paySnap.hasError) {
                          return Text("Error: ${paySnap.error}");
                        }
                        if (!paySnap.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final List<QueryDocumentSnapshot> docs = paySnap
                            .data!
                            .docs
                            .toList();
                        sortNewestFirst(docs);
                        if (docs.isEmpty) {
                          return Text(
                            "No payments yet.",
                            style: TextStyle(color: Colors.grey.shade600),
                          );
                        }
                        return Column(
                          children: docs
                              .map(
                                (d) => paymentCard(
                                  context,
                                  d.data() as Map<String, dynamic>,
                                ),
                              )
                              .toList(),
                        );
                      },
                    ),
                  ],
                ),
              ],

              // Request information
              sectionCard(
                icon: Icons.assignment_outlined,
                title: "Request Information",
                color: Colors.indigo,
                children: [
                  infoRow("Name", fullName),
                  infoRow(
                    "Contact Number",
                    (booking["contactNumber"] ?? "").toString(),
                  ),
                  infoRow(
                    "Clothing Type",
                    (booking["clothingType"] ?? "").toString(),
                  ),
                  infoRow("Preferred Date", dateText(booking["preferredDate"])),
                  infoRow("Date Submitted", dateText(booking["createdAt"])),
                  infoRow("Additional Details", details),
                ],
              ),

              // Photo
              if (imageUrl.isNotEmpty)
                sectionCard(
                  icon: Icons.image_outlined,
                  title: "Clothing Photo",
                  color: Colors.orange,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ShopImage(
                        url: imageUrl,
                        width: double.infinity,
                        height: 260,
                        fullView: true,
                      ),
                    ),
                  ],
                ),

              // Review (only after the service is completed, customer only)
              if (!readOnly && status == "completed")
                sectionCard(
                  icon: Icons.star_outline,
                  title: "Your Review",
                  color: Colors.amber,
                  children: [
                    StreamBuilder<DocumentSnapshot>(
                      stream: service.getReview(bookingId),
                      builder: (context, reviewSnap) {
                        if (!reviewSnap.hasData) return const SizedBox();

                        // no review yet
                        if (!reviewSnap.data!.exists) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "How was the service? Share your experience.",
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.star),
                                label: const Text("Rate this Service"),
                                onPressed: () => showReviewDialog(
                                  context,
                                  bookingId: bookingId,
                                  booking: booking,
                                ),
                              ),
                            ],
                          );
                        }

                        // existing review
                        final review =
                            reviewSnap.data!.data() as Map<String, dynamic>;
                        final comment = (review["comment"] ?? "").toString();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StarRow(
                              rating:
                                  (review["rating"] as num?)?.toDouble() ?? 0,
                              size: 26,
                            ),
                            if (comment.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(comment),
                            ],
                            Row(
                              children: [
                                TextButton.icon(
                                  icon: const Icon(Icons.edit, size: 18),
                                  label: const Text("Edit"),
                                  onPressed: () => showReviewDialog(
                                    context,
                                    bookingId: bookingId,
                                    booking: booking,
                                    existing: review,
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.red,
                                  ),
                                  icon: const Icon(Icons.delete, size: 18),
                                  label: const Text("Delete"),
                                  onPressed: () => deleteReview(context),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }
}