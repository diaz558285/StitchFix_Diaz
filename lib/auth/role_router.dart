import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/admin/admin_home_page.dart';
import 'package:stitchfix/auth/auth_service.dart';
import 'package:stitchfix/customer/customer_home_page.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/owner/owner_home_page.dart';

// Reads the user's role from Firestore and opens the matching home page.
class RoleRouter extends StatefulWidget {
  final String uid;

  const RoleRouter({super.key, required this.uid});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  final FirestoreService service = FirestoreService();
  late final Stream<DocumentSnapshot> userStream = service.getUser(widget.uid);

  // true when the profile still can't be found after a few seconds
  bool waitedTooLong = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted) setState(() => waitedTooLong = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: userStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return placeholder("Error", "Could not load your account.");
        }
        if (!snapshot.hasData || !snapshot.data!.exists) {
          if (waitedTooLong) {
            return placeholder(
              "Account Not Found",
              "We could not load your profile. Please log out and try again, or contact the administrator.",
            );
          }
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;
        final role = data["role"] ?? "customer";

        // accounts deactivated by the admin cannot use the app
        if (data["disabled"] == true) {
          return placeholder(
            "Account Deactivated",
            "Your account has been deactivated by the administrator.",
          );
        }

        if (role == "owner") {
          return const OwnerHomePage();
        } else if (role == "admin") {
          return const AdminHomePage();
        } else {
          return const CustomerHomePage();
        }
      },
    );
  }

  Widget placeholder(String title, String message) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => AuthService().signOut(),
                child: const Text("Log Out"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
