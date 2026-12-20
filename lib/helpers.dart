import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// Shows the shop / photo from a URL, or a soft purple box when there is none.
// fullView: true lets the user tap the photo to see it full screen.
class ShopImage extends StatelessWidget {
  final String? url;
  final double width;
  final double height;
  final bool fullView;

  const ShopImage({
    super.key,
    this.url,
    required this.width,
    required this.height,
    this.fullView = false,
  });

  Widget placeholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.purple.shade50, Colors.pink.shade50],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(Icons.content_cut, size: 36, color: Colors.purple.shade200),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasImage = url != null && url!.isNotEmpty;

    final Widget picture = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: !hasImage
          ? placeholder()
          : Image.network(
              url!,
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => placeholder(),
            ),
    );

    if (fullView && hasImage) {
      return GestureDetector(
        onTap: () => openImageViewer(context, [url!]),
        child: picture,
      );
    }
    return picture;
  }
}

// 80 -> "₱80"
String formatPrice(dynamic price) {
  final num value = price is num ? price : (num.tryParse("$price") ?? 0);
  if (value == value.roundToDouble()) return "₱${value.toInt()}";
  return "₱${value.toStringAsFixed(2)}";
}

// DateTime -> "Dec 16, 2026"
String formatDate(DateTime d) {
  const months = [
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];
  return "${months[d.month - 1]} ${d.day}, ${d.year}";
}

// Booking status -> text and color (used by the customer and the owner)
String statusText(String status) {
  switch (status) {
    case "quoted":
      return "Quote Sent";
    case "awaiting_payment":
      return "Awaiting Payment";
    case "confirmed":
      return "Confirmed";
    case "received":
      return "Received";
    case "in_progress":
      return "In Progress";
    case "ready":
      return "Ready for Pickup";
    case "completed":
      return "Completed";
    case "rejected":
      return "Rejected";
    case "cancelled":
      return "Cancelled";
    default:
      return "Pending";
  }
}

Color statusColor(String status) {
  switch (status) {
    case "quoted":
      return Colors.purple;
    case "awaiting_payment":
      return Colors.amber.shade800;
    case "confirmed":
      return Colors.blue;
    case "received":
      return Colors.teal;
    case "in_progress":
      return Colors.orange;
    case "ready":
      return Colors.indigo;
    case "completed":
      return Colors.green;
    case "rejected":
      return Colors.red.shade700;
    case "cancelled":
      return Colors.red;
    default:
      return Colors.grey;
  }
}

// Payment status (separate from the booking status)
String paymentStatusText(String status) {
  switch (status) {
    case "awaiting_verification":
      return "Payment to verify";
    case "partially_paid":
      return "Down payment paid";
    case "fully_paid":
      return "Fully paid";
    default:
      return "Unpaid";
  }
}

Color paymentStatusColor(String status) {
  switch (status) {
    case "awaiting_verification":
      return Colors.orange;
    case "partially_paid":
      return Colors.blue;
    case "fully_paid":
      return Colors.green;
    default:
      return Colors.grey;
  }
}

String paymentTypeText(String type) =>
    type == "remaining_balance" ? "Remaining balance" : "Down payment";

String paymentMethodText(String method) => method == "cash" ? "Cash" : "GCash";


// Cancellation and refund rules, shown with every quotation.
class PolicyNote extends StatelessWidget {
  const PolicyNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: Colors.amber.shade800),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              "A 50% down payment is required. It is refundable before work starts and not refundable once work has started. Refunds are settled directly with the shop, not in the app.",
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// Sorts bookings newest first (documents without createdAt go last).
void sortNewestFirst(List<QueryDocumentSnapshot> docs) {
  docs.sort((a, b) {
    final da = (a.data() as Map<String, dynamic>)["createdAt"];
    final db = (b.data() as Map<String, dynamic>)["createdAt"];
    final ta = da is Timestamp ? da : Timestamp(0, 0);
    final tb = db is Timestamp ? db : Timestamp(0, 0);
    return tb.compareTo(ta);
  });
}

// true while a request is still open (not completed, rejected or cancelled)
bool isActiveStatus(String status) =>
    status != "completed" && status != "cancelled" && status != "rejected";

// true when the shop sent a price quotation (older requests have none)
bool hasQuote(Map<String, dynamic> data) => data["quotedPrice"] is num;

num _asNum(dynamic value) =>
    value is num ? value : (num.tryParse("$value") ?? 0);

// the agreed price: the quotation, or the listed price of older requests
num bookingTotal(Map<String, dynamic> data) =>
    hasQuote(data) ? data["quotedPrice"] as num : _asNum(data["servicePrice"]);

// money already verified by the shop
num bookingPaid(Map<String, dynamic> data) => _asNum(data["paidAmount"]);

num bookingBalance(Map<String, dynamic> data) {
  final left = bookingTotal(data) - bookingPaid(data);
  return left < 0 ? 0 : (left * 100).round() / 100;
}

// Round profile picture: shows the photo from a URL, or a person icon.
// fullView: true lets the user tap the photo to see it full screen.
class ProfileAvatar extends StatelessWidget {
  final String? url;
  final double radius;
  final bool fullView;

  const ProfileAvatar({
    super.key,
    this.url,
    this.radius = 40,
    this.fullView = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = url != null && url!.isNotEmpty;

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: Colors.purple.shade100,
      backgroundImage: hasImage ? NetworkImage(url!) : null,
      onBackgroundImageError: hasImage ? (error, stackTrace) {} : null,
      child: hasImage
          ? null
          : Icon(Icons.person, size: radius, color: Colors.purple.shade400),
    );

    if (fullView && hasImage) {
      return GestureDetector(
        onTap: () => openImageViewer(context, [url!]),
        child: avatar,
      );
    }
    return avatar;
  }
}

// Photos of a service: the new list, or the old single image.
List<String> servicePhotos(Map<String, dynamic> data) {
  final list = data["imageUrls"];
  if (list is List && list.isNotEmpty) {
    return list.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }
  final single = (data["imageUrl"] ?? "").toString();
  return single.isEmpty ? [] : [single];
}

// Lets a dialog be shown even after the screen that started it is gone
// (used by Delete Account). It is set as the navigatorKey in main.dart.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

// Shared look of the message dialogs (design only).
Future<void> _messageDialog(
  BuildContext context, {
  required IconData icon,
  required MaterialColor color,
  required String title,
  required String message,
}) {
  return showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.shade50, shape: BoxShape.circle),
        child: Icon(icon, color: color.shade600, size: 36),
      ),
      title: Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Text(message, textAlign: TextAlign.center),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color.shade600,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("OK"),
          ),
        ),
      ],
    ),
  );
}

// Confirmation message shown as a dialog (used instead of a SnackBar).
Future<void> showSuccessDialog(
  BuildContext context,
  String message, {
  String title = "Success",
}) {
  return _messageDialog(
    context,
    icon: Icons.check_circle_outline,
    color: Colors.green,
    title: title,
    message: message,
  );
}

// Error message shown as a dialog (used instead of a SnackBar for errors).
Future<void> showErrorDialog(
  BuildContext context,
  String message, {
  String title = "Something went wrong",
}) {
  return _messageDialog(
    context,
    icon: Icons.error_outline,
    color: Colors.red,
    title: title,
    message: message,
  );
}

// Opens pictures in full screen (swipe between them, pinch to zoom).
void openImageViewer(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
}) {
  if (urls.isEmpty) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ImageViewerPage(urls: urls, initialIndex: initialIndex),
    ),
  );
}

class ImageViewerPage extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;

  const ImageViewerPage({super.key, required this.urls, this.initialIndex = 0});

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  late final PageController controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int current = widget.initialIndex;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.urls.length > 1
              ? "${current + 1} / ${widget.urls.length}"
              : "Photo",
        ),
      ),
      body: PageView.builder(
        controller: controller,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => current = i),
        itemBuilder: (context, i) {
          return InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: Image.network(
                widget.urls[i],
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(child: CircularProgressIndicator()),
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.broken_image,
                  color: Colors.white54,
                  size: 64,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// Full name from a user or booking record: first + middle (if any) + last.
String displayName(Map<String, dynamic> data) {
  final parts = [
    data["firstName"],
    data["middleName"],
    data["lastName"],
  ].map((e) => (e ?? "").toString().trim()).where((e) => e.isNotEmpty);
  return parts.join(" ");
}

// A small search box shown above a list. The page keeps the typed text in a
// variable and filters the list it already loaded (nothing is queried again).
class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;

  const SearchField({super.key, required this.hint, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search),
          isDense: true,
        ),
      ),
    );
  }
}

// True when the search text is empty, or appears in any of the given texts.
// "query" is already trimmed and in lowercase.
bool matchesSearch(String query, List<dynamic> texts) {
  if (query.isEmpty) return true;
  return texts.any((t) => (t ?? "").toString().toLowerCase().contains(query));
}