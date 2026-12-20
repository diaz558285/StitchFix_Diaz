import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/profile/profile_tab.dart';
import 'package:stitchfix/rating_widgets.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/owner/edit_shop_profile_page.dart';
import 'package:stitchfix/owner/manage_services_page.dart';
import 'package:stitchfix/owner/owner_request_details_page.dart';
import 'package:stitchfix/owner/business_documents_page.dart';
import 'package:stitchfix/owner/owner_requests_page.dart';
import 'package:stitchfix/owner/sales_report_page.dart';

// Shop Owner Dashboard with the bottom navigation: Home / Requests / Profile
class OwnerHomePage extends StatefulWidget {
  const OwnerHomePage({super.key});

  @override
  State<OwnerHomePage> createState() => _OwnerHomePageState();
}

class _OwnerHomePageState extends State<OwnerHomePage> {
  final FirestoreService service = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  int currentIndex = 0;

  void showMessage(String message) {
    showErrorDialog(context, message, title: "Not available yet");
  }

  // ------------------------- SMALL WIDGETS -------------------------
  Widget iconBubble(
    IconData icon,
    MaterialColor color, {
    double size = 22,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color.shade700, size: size),
    );
  }

  Widget sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.purple.shade400,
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

  // Tapping a tile opens the matching page.
  Widget statTile(
    IconData icon,
    String label,
    String value,
    MaterialColor color, [
    VoidCallback? onTap,
  ]) {
    return Material(
      color: color.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.shade100),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              iconBubble(icon, color, size: 22),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color.shade800,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: color.shade900),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget actionTile(
    IconData icon,
    String label,
    VoidCallback onTap,
    MaterialColor color,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.shade100, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                iconBubble(icon, color, size: 20),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget banner(
    Color color,
    IconData icon,
    String message, {
    String? buttonText,
    VoidCallback? onPressed,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withAlpha(35),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(message),
                ),
              ),
            ],
          ),
          if (buttonText != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onPressed,
                child: Text(buttonText),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------- HOME TAB -------------------------
  Widget homeTab() {
    return StreamBuilder<DocumentSnapshot>(
      stream: service.getShop(uid),
      builder: (context, shopSnap) {
        if (!shopSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final shopExists = shopSnap.data!.exists;
        final Map<String, dynamic> shop = shopExists
            ? shopSnap.data!.data() as Map<String, dynamic>
            : <String, dynamic>{};
        final String shopStatus = shop["status"] ?? "pending";

        return StreamBuilder<QuerySnapshot>(
          stream: service.getShopBookings(uid),
          builder: (context, bookSnap) {
            final List<QueryDocumentSnapshot> bookings = bookSnap.hasData
                ? bookSnap.data!.docs.toList()
                : [];
            sortNewestFirst(bookings);

            // money collected this month (completed requests)
            final now = DateTime.now();
            num monthSales = 0;
            for (final doc in bookings) {
              final d = doc.data() as Map<String, dynamic>;
              if (d["status"] != "completed") continue;
              final stamp = d["completedAt"] ?? d["createdAt"];
              if (stamp is Timestamp) {
                final date = stamp.toDate();
                if (date.year == now.year && date.month == now.month) {
                  monthSales += bookingTotal(d);
                }
              }
            }
            final recent = bookings.take(5).toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // header
                Row(
                  children: [
                    Image.asset("assets/stitchfix_logo.png", height: 40),
                    const SizedBox(width: 8),
                    Text(
                      "StitchFix",
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple.shade700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        Icons.account_circle_outlined,
                        size: 30,
                        color: Colors.purple.shade700,
                      ),
                      onPressed: () => setState(() => currentIndex = 2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Welcome banner + the owner's name
                StreamBuilder<DocumentSnapshot>(
                  stream: service.getUser(uid),
                  builder: (context, userSnap) {
                    String ownerName = "";
                    if (userSnap.hasData && userSnap.data!.exists) {
                      final u = userSnap.data!.data() as Map<String, dynamic>;
                      ownerName = (u["firstName"] ?? "").toString();
                    }
                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF6A1B9A),
                            Color(0xFF9C27B0),
                            Color(0xFFEC407A),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ownerName.isEmpty
                                      ? "Welcome!"
                                      : "Welcome, $ownerName!",
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  "Here's how your shop is doing.",
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.storefront_outlined,
                            color: Colors.white54,
                            size: 44,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),

                // shop photo at the top (tap to view it full screen)
                if (shopExists)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: ShopImage(
                        url: shop["imageUrl"],
                        width: double.infinity,
                        height: 120,
                        fullView: true,
                      ),
                    ),
                  ),

                // Shop name card
                if (shopExists)
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.purple.shade100),
                    ),
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.storefront,
                            color: Colors.purple.shade700,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              shop["name"] ?? "",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 14),

                // shop rating (from customer reviews)
                if (shopExists)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Center(
                      child: ShopRatingSummary(shopId: uid, size: 18),
                    ),
                  ),

                // reminder until the permit and valid ID are uploaded
                if (shopExists)
                  StreamBuilder<DocumentSnapshot>(
                    stream: service.getShopDocuments(uid),
                    builder: (context, docSnap) {
                      if (!docSnap.hasData) return const SizedBox.shrink();

                      // the admin asked for updated documents
                      if (docSnap.data!.exists) {
                        final d = docSnap.data!.data() as Map<String, dynamic>;
                        if (d["updateRequested"] != true) {
                          return const SizedBox.shrink();
                        }
                        return banner(
                          Colors.orange,
                          Icons.description,
                          "The admin asked for updated documents: ${d["updateReason"] ?? ""}",
                          buttonText: "Update Documents",
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const BusinessDocumentsPage(),
                            ),
                          ),
                        );
                      }
                      return banner(
                        Colors.orange,
                        Icons.description,
                        "Upload your business permit and valid ID so the admin can review your shop.",
                        buttonText: "Upload Documents",
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BusinessDocumentsPage(),
                          ),
                        ),
                      );
                    },
                  ),

                // shop status banners
                if (!shopExists)
                  banner(
                    Colors.blue,
                    Icons.storefront,
                    "Set up your shop profile so customers can find you.",
                    buttonText: "Set Up Shop",
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EditShopProfilePage(),
                      ),
                    ),
                  )
                else if (shopStatus == "pending")
                  banner(
                    Colors.orange,
                    Icons.hourglass_top,
                    "Your shop is waiting for the admin's approval. Customers cannot see it yet.",
                  )
                else if (shopStatus == "rejected")
                  banner(
                    Colors.red,
                    Icons.block,
                    (shop["rejectionReason"] ?? "").toString().isEmpty
                        ? "Your shop was rejected by the admin. Update your shop profile if needed, then resubmit it."
                        : "Your shop was rejected. Reason: ${shop["rejectionReason"]}\n\nUpdate your shop profile if needed, then resubmit it.",
                    buttonText: "Resubmit for Review",
                    onPressed: () async {
                      try {
                        await service.resubmitShop(uid);
                        if (!context.mounted) return;
                        await showSuccessDialog(
                          context,
                          "Your shop was sent back for review.",
                          title: "Resubmitted",
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        await showErrorDialog(
                          context,
                          "Failed to resubmit: $e",
                        );
                      }
                    },
                  ),

                // stats
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: service.getServices(uid),
                        builder: (context, snapshot) {
                          final count = snapshot.hasData
                              ? snapshot.data!.docs.length
                              : 0;
                          return statTile(
                            Icons.checkroom,
                            "Services",
                            "$count",
                            Colors.teal,
                            () {
                              if (!shopExists) {
                                showMessage(
                                  "Please set up your shop profile first.",
                                );
                                return;
                              }
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ManageServicesPage(),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: statTile(
                        Icons.groups,
                        "Customer\nRequests",
                        "${bookings.length}",
                        Colors.blue,
                        () => setState(() => currentIndex = 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: statTile(
                        Icons.bar_chart,
                        "Sales\nThis Month",
                        formatPrice(monthSales),
                        Colors.green,
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SalesReportPage(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // quick actions
                sectionHeader("Quick Actions"),
                actionTile(Icons.settings, "Manage Services", () {
                  if (!shopExists) {
                    showMessage("Please set up your shop profile first.");
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ManageServicesPage(),
                    ),
                  );
                }, Colors.teal),

                actionTile(Icons.verified_user, "Business Documents", () {
                  if (!shopExists) {
                    showMessage("Please set up your shop profile first.");
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const BusinessDocumentsPage(),
                    ),
                  );
                }, Colors.indigo),
                actionTile(Icons.bar_chart, "Sales Report", () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SalesReportPage()),
                  );
                }, Colors.green),
                actionTile(
                  Icons.assignment,
                  "View Requests",
                  () => setState(() => currentIndex = 1),
                  Colors.blue,
                ),
                actionTile(Icons.storefront, "Edit Shop Profile", () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EditShopProfilePage(),
                    ),
                  );
                }, Colors.purple),
                const SizedBox(height: 14),

                // recent requests
                sectionHeader("Recent Requests"),
                if (recent.isEmpty)
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.inbox_outlined,
                              size: 32,
                              color: Colors.purple.shade200,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "No customer requests yet.",
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < recent.length; i++)
                          Builder(
                            builder: (_) {
                              final doc = recent[i];
                              final data = doc.data() as Map<String, dynamic>;
                              return Column(
                                children: [
                                  ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 2,
                                    ),
                                    leading: CircleAvatar(
                                      backgroundColor: Colors.purple.shade100,
                                      child: Icon(
                                        Icons.person,
                                        color: Colors.purple.shade700,
                                      ),
                                    ),
                                    title: Text(
                                      displayName(data),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(data["serviceName"] ?? ""),
                                    trailing: Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey.shade400,
                                    ),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              OwnerRequestDetailsPage(
                                                bookingId: doc.id,
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                  if (i < recent.length - 1)
                                    const Divider(height: 1, indent: 70),
                                ],
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            );
          },
        );
      },
    );
  }

  // ------------------------- PROFILE TAB -------------------------
  Widget profileTab() {
    return const ProfileTab(roleLabel: "Shop Owner");
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    Widget currentTab;
    if (currentIndex == 0) {
      currentTab = homeTab();
    } else if (currentIndex == 1) {
      currentTab = const OwnerRequestsPage();
    } else {
      currentTab = profileTab();
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF1E6FC), Color(0xFFE6EDFC), Color(0xFFFAE8F3)],
          ),
        ),
        child: SafeArea(child: currentTab),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        backgroundColor: Colors.white,
        elevation: 12,
        selectedItemColor: Colors.purple.shade700,
        unselectedItemColor: Colors.grey.shade500,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
        onTap: (index) => setState(() => currentIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: "Home",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month_outlined),
            activeIcon: Icon(Icons.calendar_month),
            label: "Requests",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: "Profile",
          ),
        ],
      ),
    );
  }
}