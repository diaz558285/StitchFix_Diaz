import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Row of 5 stars for a rating such as 4.5
class StarRow extends StatelessWidget {
  final double rating;
  final double size;

  const StarRow({super.key, required this.rating, this.size = 18});

  @override
  Widget build(BuildContext context) {
    // round to the nearest half star
    final r = (rating * 2).round() / 2;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        IconData icon;
        if (r >= i + 1) {
          icon = Icons.star_rounded;
        } else if (r >= i + 0.5) {
          icon = Icons.star_half_rounded;
        } else {
          icon = Icons.star_border_rounded;
        }
        return Icon(icon, color: Colors.amber.shade600, size: size);
      }),
    );
  }
}

// Average rating of one shop: stars + "4.5 (12)", or "No ratings yet".
class ShopRatingSummary extends StatelessWidget {
  final String shopId;
  final double size;

  const ShopRatingSummary({super.key, required this.shopId, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirestoreService().getShopReviews(shopId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return SizedBox(height: size);

        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return Text(
            "No ratings yet",
            style: TextStyle(fontSize: size * 0.75, color: Colors.grey.shade600),
          );
        }

        double total = 0;
        for (final d in docs) {
          final data = d.data() as Map<String, dynamic>;
          total += (data["rating"] as num?)?.toDouble() ?? 0;
        }
        final average = total / docs.length;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StarRow(rating: average, size: size),
            const SizedBox(width: 6),
            Text(
              average.toStringAsFixed(1),
              style: TextStyle(
                fontSize: size * 0.85,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              " (${docs.length})",
              style: TextStyle(
                fontSize: size * 0.8,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        );
      },
    );
  }
}

// Dialog where the customer rates a completed booking (or edits the review).
Future<void> showReviewDialog(
  BuildContext context, {
  required String bookingId,
  required Map<String, dynamic> booking,
  Map<String, dynamic>? existing,
}) async {
  final FirestoreService service = FirestoreService();
  final commentCtrl = TextEditingController(text: existing?["comment"] ?? "");
  int rating = (existing?["rating"] as num?)?.toInt() ?? 0;
  String? errorText;
  bool saving = false;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.star_rounded, color: Colors.amber.shade600),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                existing == null ? "Rate this Service" : "Edit Your Review",
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                booking["shopName"] ?? "",
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  return IconButton(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    constraints: const BoxConstraints(),
                    style: IconButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      i < rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: Colors.amber.shade600,
                      size: 38,
                    ),
                    onPressed: saving
                        ? null
                        : () => setDialogState(() {
                            rating = i + 1;
                            errorText = null;
                          }),
                  );
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(200)],
                decoration: const InputDecoration(
                  labelText: "Comment (optional)",
                  alignLabelWithHint: true,
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(errorText!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(dialogContext),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: saving
                ? null
                : () async {
                    if (rating == 0) {
                      setDialogState(
                        () => errorText = "Please select 1 to 5 stars.",
                      );
                      return;
                    }

                    setDialogState(() {
                      saving = true;
                      errorText = null;
                    });

                    // show "Juan D." instead of the full name
                    final first = (booking["firstName"] ?? "").toString();
                    final last = (booking["lastName"] ?? "").toString();
                    final shortName = last.isEmpty
                        ? first
                        : "$first ${last[0]}.";

                    try {
                      await service.saveReview(bookingId, {
                        "bookingId": bookingId,
                        "shopId": booking["shopId"],
                        "customerId": booking["customerId"],
                        "customerName": shortName,
                        "rating": rating,
                        "comment": commentCtrl.text.trim(),
                      });
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                      if (context.mounted) {
                        await showSuccessDialog(
                          context,
                          "Thank you for your review!",
                          title: "Review saved",
                        );
                      }
                    } catch (e) {
                      setDialogState(() {
                        saving = false;
                        errorText = "Failed to save review: $e";
                      });
                    }
                  },
            child: saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text("Save"),
          ),
        ],
      ),
    ),
  );
}