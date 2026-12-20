import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/profile/profile_tab.dart';
import 'package:stitchfix/rating_widgets.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/customer/shop_details_page.dart';
import 'package:stitchfix/customer/booking_details_page.dart';
import 'package:stitchfix/customer/payment_history_page.dart';

// Customer Dashboard with the bottom navigation: Home / Bookings / Profile
class CustomerHomePage extends StatefulWidget {
  const CustomerHomePage({super.key});

  @override
  State<CustomerHomePage> createState() => _CustomerHomePageState();
}

class _CustomerHomePageState extends State<CustomerHomePage> {
  final FirestoreService service = FirestoreService();
  final TextEditingController searchCtrl = TextEditingController();
  final List<String> filters = ["All", "Alterations", "Repairs"];

  // accent colors used for the shop cards
  final List<MaterialColor> accents = [
    Colors.purple,
    Colors.pink,
    Colors.teal,
    Colors.indigo,
    Colors.orange,
  ];

  int currentIndex = 0;
  String searchText = "";
  String selectedFilter = "All";

  // filter chips of the Bookings tab
  final List<String> bookingFilters = [
    "All",
    "Active",
    "Completed",
    "Cancelled / Rejected",
  ];
  String bookingFilter = "All";

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  // does a request with this status belong to the chosen filter chip?
  bool matchesBookingFilter(String status) {
    switch (bookingFilter) {
      case "Active":
        return isActiveStatus(status);
      case "Completed":
        return status == "completed";
      case "Cancelled / Rejected":
        return status == "cancelled" || status == "rejected";
      default:
        return true;
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget emptyState(IconData icon, String message) {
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
            child: Icon(icon, size: 36, color: Colors.purple.shade300),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  // ------------------------- HOME TAB -------------------------
  Widget homeTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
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
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Find a Tailor",
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                "Browse tailoring shops near you",
                style: TextStyle(color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: searchCtrl,
            onChanged: (value) {
              setState(() => searchText = value.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: "Search shops...",
              prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Wrap(
            spacing: 8,
            children: filters.map((f) {
              final bool selected = selectedFilter == f;
              return ChoiceChip(
                label: Text(f),
                selected: selected,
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
                showCheckmark: false,
                onSelected: (_) => setState(() => selectedFilter = f),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: service.getShops(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              // filter by chip + search text
              final shops = snapshot.data!.docs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                // shops of suspended owners are hidden from customers
                if (data["suspended"] == true) return false;
                final categories = List<String>.from(data["categories"] ?? []);
                if (selectedFilter != "All" &&
                    !categories.contains(selectedFilter)) {
                  return false;
                }
                final text =
                    "${data["name"] ?? ""} ${data["address"] ?? ""} ${data["city"] ?? ""}"
                        .toLowerCase();
                return text.contains(searchText);
              }).toList();

              if (shops.isEmpty) {
                return emptyState(
                  Icons.storefront_outlined,
                  "No tailoring shops found!",
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                itemCount: shops.length,
                itemBuilder: (context, index) {
                  final doc = shops[index];
                  final shop = doc.data() as Map<String, dynamic>;
                  final MaterialColor accent = accents[index % accents.length];
                  final categories = List<String>.from(
                    shop["categories"] ?? [],
                  );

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
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: accent.shade400, width: 5),
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ShopImage(
                              url: shop["imageUrl"],
                              width: 90,
                              height: 90,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shop["name"] ?? "",
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on,
                                      size: 15,
                                      color: accent.shade400,
                                    ),
                                    const SizedBox(width: 2),
                                    Expanded(
                                      child: Text(
                                        shop["city"] ?? shop["address"] ?? "",
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                ShopRatingSummary(shopId: doc.id, size: 14),
                                if (categories.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: categories
                                        .map(
                                          (c) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              c,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: accent.shade800,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  height: 36,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                    ),
                                    child: const Text("View Shop"),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ShopDetailsPage(
                                            shopId: doc.id,
                                            shop: shop,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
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

  // ------------------------- BOOKINGS TAB -------------------------

  Widget bookingsTab() {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  "My Bookings",
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.receipt_long, size: 18),
                label: const Text("Payments"),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PaymentHistoryPage()),
                  );
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: bookingFilters.map((f) {
              final bool selected = bookingFilter == f;
              return ChoiceChip(
                label: Text(f),
                selected: selected,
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
                showCheckmark: false,
                onSelected: (_) => setState(() => bookingFilter = f),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: service.getMyBookings(uid),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}"));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              // newest first
              final List<QueryDocumentSnapshot> docs = snapshot.data!.docs
                  .toList();
              sortNewestFirst(docs);

              if (docs.isEmpty) {
                return emptyState(
                  Icons.event_note_outlined,
                  "You have no service requests yet.",
                );
              }

              // keep only the requests that match the chosen filter chip
              docs.removeWhere((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return !matchesBookingFilter(
                  (data["status"] ?? "pending").toString(),
                );
              });
              if (docs.isEmpty) {
                return emptyState(
                  Icons.filter_list,
                  "No ${bookingFilter.toLowerCase()} requests.",
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final status = data["status"] ?? "pending";
                  final preferred = data["preferredDate"];
                  final dateText = preferred is Timestamp
                      ? formatDate(preferred.toDate())
                      : "";
                  final imageUrl = data["imageUrl"] ?? "";

                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                BookingDetailsPage(bookingId: docs[index].id),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: statusColor(status),
                              width: 5,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (imageUrl != "") ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: ShopImage(
                                  url: imageUrl,
                                  width: 64,
                                  height: 64,
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          data["serviceName"] ?? "",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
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
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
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
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.storefront_outlined,
                                        size: 14,
                                        color: Colors.grey.shade600,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          data["shopName"] ?? "",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "${data["clothingType"] ?? ""}  •  $dateText",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatPrice(bookingTotal(data)),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Colors.purple.shade700,
                                    ),
                                  ),
                                ],
                              ),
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
    );
  }

  // ------------------------- PROFILE TAB -------------------------
  Widget profileTab() {
    return const ProfileTab(roleLabel: "Customer");
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    Widget currentTab;
    if (currentIndex == 0) {
      currentTab = homeTab();
    } else if (currentIndex == 1) {
      currentTab = bookingsTab();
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
            label: "Bookings",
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