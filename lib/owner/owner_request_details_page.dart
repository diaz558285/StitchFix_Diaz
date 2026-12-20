import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Full details of one customer request (owner side).
// The owner sends the quotation, verifies payments and moves the work
// through its steps from this page.
class OwnerRequestDetailsPage extends StatelessWidget {
  final String bookingId;

  OwnerRequestDetailsPage({super.key, required this.bookingId});

  final FirestoreService service = FirestoreService();

  String dateText(dynamic value) {
    if (value is Timestamp) return formatDate(value.toDate());
    return "-";
  }

  // 150 -> "150", 62.5 -> "62.50"
  String plain(num v) =>
      v == v.roundToDouble() ? "${v.toInt()}" : v.toStringAsFixed(2);

  
  // the down payment is always 50% of the total, rounded to the centavo
  num halfOf(num total) => (total * 100 / 2).round() / 100;

  // shows the automatic down payment and the balance for the typed total
  Widget downPaymentBox(String totalText) {
    final num totalValue = num.tryParse(totalText.trim()) ?? 0;
    final bool valid = totalValue > 0;
    final num down = valid ? halfOf(totalValue) : 0;
    final num balance = valid ? totalValue - down : 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Down payment (50%): ${valid ? formatPrice(down) : "-"}",
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            "Balance after pickup: ${valid ? formatPrice(balance) : "-"}",
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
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

  // ------------------------- DIALOGS -------------------------
  // Asks for a reason (at least 5 characters). Returns null when cancelled.
  Future<String?> askReason(
    BuildContext context, {
    required String title,
    required String message,
    required String button,
  }) {
    final ctrl = TextEditingController();
    String? errorText;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLines: 3,
                inputFormatters: [LengthLimitingTextInputFormatter(150)],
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
              child: Text(button),
              onPressed: () {
                final text = ctrl.text.trim();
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
  }

  // The quotation: the final price (the down payment is always 50% of it)
  // and how long the work will take.
  Future<void> quoteDialog(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final totalCtrl = TextEditingController(text: plain(bookingTotal(data)));
    final durationCtrl = TextEditingController(
      text: (data["quotedDuration"] ?? data["serviceDuration"] ?? "")
          .toString(),
    );
    final noteCtrl = TextEditingController(
      text: (data["quoteNote"] ?? "").toString(),
    );
    String? totalError;
    String? durationError;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.request_quote, color: Colors.purple.shade700),
              const SizedBox(width: 10),
              const Expanded(
                child: Text("Send Quotation", style: TextStyle(fontSize: 20)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Listed price: ${formatPrice(data["servicePrice"])}. Set the final price for this request. The customer pays 50% of it as a down payment first.",
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: totalCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    LengthLimitingTextInputFormatter(9),
                  ],
                  // the 50% box below updates while typing
                  onChanged: (_) => setDialogState(() => totalError = null),
                  decoration: InputDecoration(
                    labelText: "Total price (₱)",
                    errorText: totalError,
                  ),
                ),
                const SizedBox(height: 12),
                downPaymentBox(totalCtrl.text),
                const SizedBox(height: 12),
                TextField(
                  controller: durationCtrl,
                  inputFormatters: [LengthLimitingTextInputFormatter(40)],
                  onChanged: (_) => setDialogState(() => durationError = null),
                  decoration: InputDecoration(
                    labelText: "Estimated completion time",
                    hintText: "e.g. 2 hours, 2-3 days",
                    prefixIcon: const Icon(Icons.schedule),
                    errorText: durationError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  inputFormatters: [LengthLimitingTextInputFormatter(150)],
                  decoration: const InputDecoration(
                    labelText: "Note to the customer (optional)",
                  ),
                ),
                const SizedBox(height: 12),
                const PolicyNote(),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            ElevatedButton(
              child: const Text("Send Quotation"),
              onPressed: () {
                final tErr = Validators.price(totalCtrl.text);
                final dErr = durationCtrl.text.trim().isEmpty
                    ? "Estimated completion time is required."
                    : Validators.duration(durationCtrl.text);
                if (tErr != null || dErr != null) {
                  setDialogState(() {
                    totalError = tErr;
                    durationError = dErr;
                  });
                  return;
                }
                final num total = num.parse(totalCtrl.text.trim());
                Navigator.pop(dialogContext, {
                  "total": total,
                  "down": halfOf(total),
                  "duration": durationCtrl.text.trim(),
                  "note": noteCtrl.text.trim(),
                });
              },
            ),
          ],
        ),
      ),
    );
    if (result == null) return;

    try {
      await service.sendQuote(
        bookingId,
        result["total"] as num,
        result["down"] as num,
        result["note"] as String,
        result["duration"] as String,
      );
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "The quotation was sent. Wait for the customer to accept it.",
        title: "Quotation sent",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This request changed while you were working on it (for example, the customer cancelled it). Please check its latest status.",
        title: "Request changed",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to send the quotation: $e");
    }
  }

  // ------------------------- ACTIONS -------------------------
  Future<void> rejectRequest(BuildContext context) async {
    final reason = await askReason(
      context,
      title: "Reject Request?",
      message: "The customer will see your reason:",
      button: "Reject",
    );
    if (reason == null) return;

    try {
      await service.rejectBooking(bookingId, reason);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "The request was rejected.",
        title: "Request rejected",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This request changed while you were working on it (for example, the customer cancelled it or sent a payment). Please check its latest status.",
        title: "Request changed",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to reject the request: $e");
    }
  }

  // move the work to its next step
  Future<void> moveTo(
    BuildContext context,
    String status,
    String message,
  ) async {
    try {
      await service.updateBookingStatus(bookingId, status);
      if (!context.mounted) return;
      await showSuccessDialog(context, message, title: "Status updated");
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to update the status: $e");
    }
  }

    // The customer paid cash at the shop: the owner records it here.
  // type = "down_payment" or "remaining_balance"
  Future<void> recordCash(
    BuildContext context,
    Map<String, dynamic> data,
    String type,
  ) async {
    final bool isDown = type == "down_payment";
    final num amount = isDown
        ? ((data["downPayment"] as num?) ?? 0)
        : bookingBalance(data);

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Record Cash Payment?"),
        content: Text(
          "Confirm that you received ${formatPrice(amount)} in cash from ${displayName(data)} for the ${isDown ? "down payment" : "remaining balance"}. This cannot be undone.",
        ),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          ElevatedButton(
            child: const Text("Record"),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      await service.recordCashPayment(bookingId, type, displayName(data));
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        isDown
            ? "The cash down payment was recorded. The request is now confirmed."
            : "The cash balance was recorded. The request is completed.",
        title: "Payment recorded",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This request changed (for example, a payment was already sent or recorded). Please check its latest status.",
        title: "Request changed",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to record the payment: $e");
    }
  }

  // Asks why the request is cancelled and what happened to the down payment.
  // Returns {"reason": String, "refunded": bool}, or null when cancelled.
  Future<Map<String, dynamic>?> askCancelDetails(
    BuildContext context,
    num paid,
  ) {
    final ctrl = TextEditingController();
    String? refund; // "refunded" or "kept"
    String? reasonError;
    String? refundError;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Cancel Request?"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("The customer will see your reason:"),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  maxLines: 3,
                  inputFormatters: [LengthLimitingTextInputFormatter(150)],
                  decoration: InputDecoration(
                    labelText: "Reason",
                    errorText: reasonError,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "The customer already paid ${formatPrice(paid)}. What happens to it?",
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text("Refunded"),
                      selected: refund == "refunded",
                      onSelected: (_) => setDialogState(() {
                        refund = "refunded";
                        refundError = null;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text("Kept by the shop"),
                      selected: refund == "kept",
                      onSelected: (_) => setDialogState(() {
                        refund = "kept";
                        refundError = null;
                      }),
                    ),
                  ],
                ),
                if (refundError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      refundError!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  "Pay any refund to the customer yourself, outside the app. This only records it.",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text("Keep"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text("Cancel Request"),
              onPressed: () {
                final text = ctrl.text.trim();
                final bool badReason = text.length < 5;
                final bool noRefund = refund == null;
                if (badReason || noRefund) {
                  setDialogState(() {
                    reasonError = badReason
                        ? "Please enter a reason (at least 5 characters)."
                        : null;
                    refundError = noRefund
                        ? "Choose what happened to the down payment."
                        : null;
                  });
                  return;
                }
                Navigator.pop(dialogContext, {
                  "reason": text,
                  "refunded": refund == "refunded",
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  // The owner cancels a quoted request (after the down payment).
  Future<void> cancelRequest(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final result = await askCancelDetails(context, bookingPaid(data));
    if (result == null) return;

    try {
      await service.cancelByOwner(
        bookingId,
        result["reason"] as String,
        result["refunded"] as bool,
      );
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "The request was cancelled.",
        title: "Request cancelled",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This request changed (for example, a payment was just sent). Please check its latest status.",
        title: "Request changed",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to cancel the request: $e");
    }
  }

  // older requests (without a quotation) can still be cancelled
  Future<void> cancelOldRequest(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Cancel Request?"),
        content: const Text(
          "The request will be cancelled and can no longer be changed.",
        ),
        actions: [
          TextButton(
            child: const Text("Keep"),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("Cancel Request"),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    await moveTo(context, "cancelled", "The request was cancelled.");
  }

  Future<void> verify(
    BuildContext context,
    String paymentId,
    Map<String, dynamic> p,
  ) async {
    final bool gcash = p["method"] == "gcash";
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Verify Payment?"),
        content: Text(
          gcash
              ? "Confirm that ${formatPrice(p["amount"])} arrived in your GCash account (reference ${p["reference"] ?? "-"})."
              : "Confirm that you received ${formatPrice(p["amount"])} in cash.",
        ),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          ElevatedButton(
            child: const Text("Verify"),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      await service.verifyPayment(paymentId);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "The payment was verified.",
        title: "Payment verified",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This payment was already verified or rejected. Check the latest status of the request.",
        title: "Already handled",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to verify the payment: $e");
    }
  }

  Future<void> rejectPayment(BuildContext context, String paymentId) async {
    final reason = await askReason(
      context,
      title: "Reject Payment?",
      message:
          "Tell the customer what is wrong (for example, the reference number does not match):",
      button: "Reject",
    );
    if (reason == null) return;

    try {
      await service.rejectPayment(paymentId, reason);
      if (!context.mounted) return;
      await showSuccessDialog(
        context,
        "The payment was rejected. The customer can send it again.",
        title: "Payment rejected",
      );
    } on RequestChangedException {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "This payment was already verified or rejected. Check the latest status of the request.",
        title: "Already handled",
      );
    } catch (e) {
      if (!context.mounted) return;
      await showErrorDialog(context, "Failed to reject the payment: $e");
    }
  }

  // ------------------------- NEXT STEP CARD -------------------------
  Widget nextStepCard(BuildContext context, Map<String, dynamic> data) {
    final String status = data["status"] ?? "pending";
    final bool quoted = hasQuote(data);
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
            "Review the request, then send a quotation with the final price and the down payment.";
        buttons.add(
          primary("Send Quotation", () => quoteDialog(context, data)),
        );
        buttons.add(danger("Reject Request", () => rejectRequest(context)));
        break;
      case "quoted":
        info =
            "Waiting for the customer to accept the quotation. Made a mistake? You can edit it until the customer accepts.";
        buttons.add(
          primary("Edit Quotation", () => quoteDialog(context, data)),
        );
        buttons.add(danger("Reject Request", () => rejectRequest(context)));
        break;
      case "awaiting_payment":
        if (payStatus == "awaiting_verification") {
          info = "The customer sent the down payment. Verify it below.";
        } else {
          info =
              "Waiting for the customer's down payment of ${formatPrice(data["downPayment"])}. If the customer pays cash at the shop, record it here.";
          buttons.add(
            primary(
              "Record Cash Payment",
              () => recordCash(context, data, "down_payment"),
            ),
          );
          buttons.add(danger("Reject Request", () => rejectRequest(context)));
        }
        break;
      case "confirmed":
        info = quoted
            ? "Down payment received. Mark the request as received when the customer brings in the item."
            : "Mark the request as received when the customer brings in the item.";
        buttons.add(
          primary(
            "Mark as Received",
            () =>
                moveTo(context, "received", "The item was marked as received."),
          ),
        );
        buttons.add(
          danger(
            "Cancel Request",
            () => quoted ? cancelRequest(context, data) : cancelOldRequest(context),
          ),
        );
        break;
      case "received":
        info = "Start working on the item.";
        buttons.add(
          primary(
            "Start Work",
            () => moveTo(
              context,
              "in_progress",
              "The request is now In Progress.",
            ),
          ),
        );
        buttons.add(
          danger(
            "Cancel Request",
            () => quoted ? cancelRequest(context, data) : cancelOldRequest(context),
          ),
        );
        break;
      case "in_progress":
        if (quoted) {
          info =
              "When the work is done, mark it ready so the customer can pay the balance.";
          buttons.add(
            primary(
              "Ready for Pickup",
              () =>
                  moveTo(context, "ready", "The request is Ready for Pickup."),
            ),
          );
          buttons.add(danger("Cancel Request", () => cancelRequest(context, data)));
        } else {
          info = "When the work is done, mark it as completed.";
          buttons.add(
            primary(
              "Mark as Completed",
              () => moveTo(context, "completed", "The request was completed."),
            ),
          );
          buttons.add(
            danger("Cancel Request", () => cancelOldRequest(context)),
          );
        }
        break;
      case "ready":
        if (payStatus == "fully_paid") {
          info = "Everything is paid. Mark the request as completed.";
          buttons.add(
            primary(
              "Mark as Completed",
              () => moveTo(context, "completed", "The request was completed."),
            ),
          );
        } else if (payStatus == "awaiting_verification") {
          info = "The customer sent the balance. Verify it below.";
        } else {
          info =
              "Waiting for the customer to pay the balance of ${formatPrice(bookingBalance(data))}. If the customer pays cash at the shop, record it here. The request completes once the payment is verified or recorded.";
          buttons.add(
            primary(
              "Record Cash Payment",
              () => recordCash(context, data, "remaining_balance"),
            ),
          );
          buttons.add(danger("Cancel Request", () => cancelRequest(context, data)));
        }
        break;
      default:
        info = "This request is closed.";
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

  // ------------------------- PAYMENTS -------------------------
  Widget paymentCard(
    BuildContext context,
    String paymentId,
    Map<String, dynamic> p,
  ) {
    final String status = p["status"] ?? "awaiting_verification";
    final bool gcash = p["method"] == "gcash";
    final bool waiting = status == "awaiting_verification";
    final String proof = (p["proofUrl"] ?? "").toString();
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
              style: const TextStyle(color: Colors.black87),
            ),
            Text(
              dateText(p["createdAt"]),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            if (status == "rejected" && reason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  "Reason: $reason",
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            if (proof.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ShopImage(
                  url: proof,
                  width: double.infinity,
                  height: 150,
                  fullView: true,
                ),
              ),
            ],
            if (waiting && !gcash)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  "Verify this only after you receive the cash.",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),
            if (waiting) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                      ),
                      onPressed: () => rejectPayment(context, paymentId),
                      child: const Text("Reject"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => verify(context, paymentId, p),
                      child: const Text("Verify"),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Request Details")),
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
            return const Center(child: Text("This request no longer exists."));
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final String status = data["status"] ?? "pending";
          final String payStatus = data["paymentStatus"] ?? "unpaid";
          final bool quoted = hasQuote(data);
          final imageUrl = (data["imageUrl"] ?? "").toString();
          final fullName = displayName(data);
          final rejectionReason = (data["rejectionReason"] ?? "").toString();
          final cancelReason = (data["cancelReason"] ?? "").toString();
          final refundNote = data["refundStatus"] == "refunded"
              ? "\nDown payment: refunded to the customer."
              : (data["refundStatus"] == "kept"
                    ? "\nDown payment: kept by the shop."
                    : "");
          final quoteNote = (data["quoteNote"] ?? "").toString();
          final quotedDuration = (data["quotedDuration"] ?? "").toString();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // status chips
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
                          "Rejection reason: $rejectionReason",
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              nextStepCard(context, data),

              // service
              const SizedBox(height: 14),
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
                            data["serviceName"] ?? "",
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          formatPrice(data["servicePrice"]),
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
                    infoRow("Total price", formatPrice(data["quotedPrice"])),
                    infoRow("Down payment", formatPrice(data["downPayment"])),
                    infoRow("Paid so far", formatPrice(bookingPaid(data))),
                    infoRow("Balance", formatPrice(bookingBalance(data))),
                    if (quotedDuration.isNotEmpty)
                      infoRow("Est. completion", quotedDuration),
                    if (quoteNote.isNotEmpty) infoRow("Note", quoteNote),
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
                                  d.id,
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

              // customer
              sectionCard(
                icon: Icons.person_outline,
                title: "Customer Information",
                color: Colors.blue,
                children: [
                  infoRow("Name", fullName),
                  infoRow(
                    "Contact Number",
                    (data["contactNumber"] ?? "").toString(),
                  ),
                  infoRow("Email", (data["customerEmail"] ?? "").toString()),
                ],
              ),

              // request
              sectionCard(
                icon: Icons.assignment_outlined,
                title: "Request Information",
                color: Colors.indigo,
                children: [
                  infoRow(
                    "Clothing Type",
                    (data["clothingType"] ?? "").toString(),
                  ),
                  infoRow("Preferred Date", dateText(data["preferredDate"])),
                  infoRow("Date Submitted", dateText(data["createdAt"])),
                  infoRow(
                    "Additional Details",
                    (data["details"] ?? "").toString(),
                  ),
                ],
              ),

              // photo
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
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }
}