import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/admin/admin_bookings_page.dart';
import 'package:stitchfix/admin/admin_payments_page.dart';
import 'package:stitchfix/admin/manage_shops_page.dart';
import 'package:stitchfix/admin/manage_users_page.dart';
import 'package:stitchfix/customer/booking_details_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/profile/profile_tab.dart';

// Admin Dashboard with the bottom navigation: Dashboard / Shops / Users / Profile
class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  final FirestoreService service = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser!.uid;
  int currentIndex = 0;
  String shopsFilter = "pending"; // filter the Shops tab opens with

  // open the Shops tab with a chosen filter
  void openShops(String filter) {
    setState(() {
      shopsFilter = filter;
      currentIndex = 1;
    });
  }

  void openBookings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminBookingsPage()),
    );
  }

  void openPayments() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminPaymentsPage()),
    );
  }

  // ------------------------- SMALL WIDGETS -------------------------
  // white rounded card shape used by the tiles
  ShapeBorder cardShape() => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: BorderSide(color: Colors.grey.shade200),
  );

  Widget iconBubble(
    IconData icon, {
    double size = 22,
    MaterialColor color = Colors.purple,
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

  Widget statTile(
    IconData icon,
    String label,
    String value,
    VoidCallback? onTap, {
    MaterialColor color = Colors.purple,
  }) {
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
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconBubble(icon, color: color),
              const SizedBox(height: 12),
              Text(
                value,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: color.shade800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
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
    VoidCallback onTap, {
    MaterialColor color = Colors.purple,
  }) {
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
                iconBubble(icon, size: 20, color: color),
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

  String roleLabel(String role) {
    if (role == "owner") return "shop owner";
    return role; // customer / admin
  }

  // ------------------------- DASHBOARD TAB -------------------------
  Widget dashboardTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: service.getAllShops(),
      builder: (context, shopSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: service.getAllUsers(),
          builder: (context, userSnap) {
            return StreamBuilder<QuerySnapshot>(
              stream: service.getAllBookings(),
              builder: (context, bookSnap) {
                if (!shopSnap.hasData ||
                    !userSnap.hasData ||
                    !bookSnap.hasData) {
                  if (shopSnap.hasError ||
                      userSnap.hasError ||
                      bookSnap.hasError) {
                    return Center(
                      child: Text(
                        "Error: ${shopSnap.error ?? userSnap.error ?? bookSnap.error}",
                      ),
                    );
                  }
                  return const Center(child: CircularProgressIndicator());
                }

                final List<QueryDocumentSnapshot> shops = shopSnap.data!.docs;
                final List<QueryDocumentSnapshot> users = userSnap.data!.docs;
                final List<QueryDocumentSnapshot> bookings =
                    bookSnap.data!.docs;

                // shops waiting for approval
                int pending = 0;
                for (final doc in shops) {
                  final data = doc.data() as Map<String, dynamic>;
                  if ((data["status"] ?? "pending") == "pending") pending++;
                }

                // recent activities: new shops, new users, new bookings
                // each one opens the matching page when tapped
                final List<Map<String, dynamic>> activities = [];
                for (final doc in shops) {
                  final data = doc.data() as Map<String, dynamic>;
                  if (data["createdAt"] is Timestamp) {
                    activities.add({
                      "icon": Icons.storefront,
                      "color": Colors.purple,
                      "text": "Shop registered: ${data["name"] ?? ""}",
                      "time": (data["createdAt"] as Timestamp).toDate(),
                      "onTap": () => openShops("all"),
                    });
                  }
                }
                for (final doc in users) {
                  final data = doc.data() as Map<String, dynamic>;
                  if (data["createdAt"] is Timestamp) {
                    activities.add({
                      "icon": Icons.person_add,
                      "color": Colors.blue,
                      "text":
                          "New ${roleLabel(data["role"] ?? "customer")}: ${displayName(data)}",
                      "time": (data["createdAt"] as Timestamp).toDate(),
                      "onTap": () => setState(() => currentIndex = 2),
                    });
                  }
                }
                for (final doc in bookings) {
                  final data = doc.data() as Map<String, dynamic>;
                  if (data["createdAt"] is Timestamp) {
                    activities.add({
                      "icon": Icons.assignment,
                      "color": Colors.indigo,
                      "text":
                          "${displayName(data)} booked ${data["serviceName"] ?? ""} at ${data["shopName"] ?? ""}",
                      "time": (data["createdAt"] as Timestamp).toDate(),
                      "onTap": () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BookingDetailsPage(
                            bookingId: doc.id,
                            readOnly: true,
                          ),
                        ),
                      ),
                    });
                  }
                }
                activities.sort(
                  (a, b) =>
                      (b["time"] as DateTime).compareTo(a["time"] as DateTime),
                );
                final recent = activities.take(6).toList();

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
                          onPressed: () => setState(() => currentIndex = 3),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // welcome banner + name
                    StreamBuilder<DocumentSnapshot>(
                      stream: service.getUser(uid),
                      builder: (context, snapshot) {
                        String name = "";
                        if (snapshot.hasData && snapshot.data!.exists) {
                          final u =
                              snapshot.data!.data() as Map<String, dynamic>;
                          name = (u["firstName"] ?? "").toString();
                        }
                        return Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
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
                                      name.isEmpty
                                          ? "Welcome!"
                                          : "Welcome, $name!",
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      "Here's what's happening in StitchFix.",
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.dashboard_customize_outlined,
                                color: Colors.white54,
                                size: 44,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    // stats (2 x 2) - tap a card to open its page
                    Row(
                      children: [
                        Expanded(
                          child: statTile(
                            Icons.storefront,
                            "Registered Shops",
                            "${shops.length}",
                            () => openShops("all"),
                            color: Colors.purple,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: statTile(
                            Icons.groups,
                            "Total Users",
                            "${users.length}",
                            () => setState(() => currentIndex = 2),
                            color: Colors.blue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: statTile(
                            Icons.assignment,
                            "Total Bookings",
                            "${bookings.length}",
                            openBookings,
                            color: Colors.indigo,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: statTile(
                            Icons.pending_actions,
                            "Pending Reviews",
                            "$pending",
                            () => openShops("pending"),
                            color: Colors.orange,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // total of the verified payments - tap to see them all
                    StreamBuilder<QuerySnapshot>(
                      stream: service.getAllPayments(),
                      builder: (context, paySnap) {
                        num collected = 0;
                        int toVerify = 0;
                        if (paySnap.hasData) {
                          for (final doc in paySnap.data!.docs) {
                            final p = doc.data() as Map<String, dynamic>;
                            final status =
                                (p["status"] ?? "awaiting_verification")
                                    .toString();
                            if (status == "verified" &&
                                p["refunded"] != true &&
                                p["amount"] is num) {
                              collected += p["amount"] as num;
                            } else if (status == "awaiting_verification") {
                              toVerify++;
                            }
                          }
                        }
                        return Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: Ink(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.teal.shade700,
                                  Colors.teal.shade400,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: InkWell(
                              onTap: openPayments,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white24,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.payments,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            "Payments collected",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.white70,
                                            ),
                                          ),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              formatPrice(collected),
                                              style: const TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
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
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white24,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        "$toVerify to verify",
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Colors.white70,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),

                    // quick actions
                    sectionHeader("Quick Actions"),
                    actionTile(
                      Icons.storefront,
                      "Manage Shops",
                      () => openShops("pending"),
                      color: Colors.purple,
                    ),
                    actionTile(
                      Icons.manage_accounts,
                      "Manage Users",
                      () => setState(() => currentIndex = 2),
                      color: Colors.blue,
                    ),
                    actionTile(
                      Icons.assignment,
                      "View All Bookings",
                      openBookings,
                      color: Colors.indigo,
                    ),
                    actionTile(
                      Icons.payments,
                      "Payments Overview",
                      openPayments,
                      color: Colors.teal,
                    ),
                    const SizedBox(height: 14),

                    // recent activity
                    sectionHeader("Recent Activity"),
                    if (recent.isEmpty)
                      Card(
                        elevation: 0,
                        color: Colors.white,
                        shape: cardShape(),
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.history,
                                  size: 32,
                                  color: Colors.purple.shade200,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "No activity yet.",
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
                        shape: cardShape(),
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (int i = 0; i < recent.length; i++) ...[
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 2,
                                ),
                                onTap: recent[i]["onTap"] as VoidCallback,
                                leading: CircleAvatar(
                                  backgroundColor:
                                      (recent[i]["color"] as MaterialColor)
                                          .shade100,
                                  child: Icon(
                                    recent[i]["icon"] as IconData,
                                    color: (recent[i]["color"] as MaterialColor)
                                        .shade700,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  recent[i]["text"] as String,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Text(
                                  formatDate(recent[i]["time"] as DateTime),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Icon(
                                  Icons.chevron_right,
                                  color: Colors.grey.shade400,
                                ),
                              ),
                              if (i < recent.length - 1)
                                const Divider(height: 1, indent: 70),
                            ],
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
      },
    );
  }

  // ------------------------- PROFILE TAB -------------------------
  Widget profileTab() {
    return const ProfileTab(roleLabel: "Administrator");
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    Widget currentTab;
    if (currentIndex == 0) {
      currentTab = dashboardTab();
    } else if (currentIndex == 1) {
      currentTab = ManageShopsPage(initialFilter: shopsFilter);
    } else if (currentIndex == 2) {
      currentTab = const ManageUsersPage();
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
        type: BottomNavigationBarType.fixed,
        currentIndex: currentIndex,
        backgroundColor: Colors.white,
        elevation: 12,
        selectedItemColor: Colors.purple.shade700,
        unselectedItemColor: Colors.grey.shade500,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
        onTap: (index) => setState(() {
          // the Shops tab opens on "pending" when tapped from the bar
          if (index == 1 && currentIndex != 1) shopsFilter = "pending";
          currentIndex = index;
        }),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: "Dashboard",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.storefront_outlined),
            activeIcon: Icon(Icons.storefront),
            label: "Shops",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.groups_outlined),
            activeIcon: Icon(Icons.groups),
            label: "Users",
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