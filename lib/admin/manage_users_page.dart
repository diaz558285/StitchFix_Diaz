import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

// Manage Users: customers, shop owners and admins in three tabs.
// (Shown as the "Users" tab of the admin home page.)
class ManageUsersPage extends StatefulWidget {
  const ManageUsersPage({super.key});

  @override
  State<ManageUsersPage> createState() => _ManageUsersPageState();
}

class _ManageUsersPageState extends State<ManageUsersPage> {
  final FirestoreService service = FirestoreService();
  final String myUid = FirebaseAuth.instance.currentUser!.uid;
  final TextEditingController searchCtrl = TextEditingController();

  String searchText = "";

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  String roleName(String role) {
    if (role == "owner") return "Shop Owner";
    if (role == "admin") return "Admin";
    return "Customer";
  }

  // ------------------------- ACTIONS -------------------------
  // Deactivate / activate an account
  Future<void> setSuspended(
    String uid,
    String name,
    String role,
    bool suspend,
  ) async {
    try {
      await service.updateUser(uid, {"disabled": suspend});
      // a deactivated owner's shop is hidden from customers too
      if (role == "owner") {
        await service.setOwnerSuspended(uid, suspend);
      }
      if (!mounted) return;
      await showSuccessDialog(
        context,
        suspend ? "$name was deactivated." : "$name was activated.",
        title: "Account updated",
      );
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, "Failed to update account: $e");
    }
  }

  // Delete an admin's profile (their login stays in Firebase Authentication)
  Future<void> deleteAdmin(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete Admin?"),
        content: Text(
          "$name will lose all access to StitchFix. This cannot be undone.",
        ),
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
      await service.deleteUserProfile(uid);
      if (!mounted) return;
      await showSuccessDialog(
        context,
        "$name was deleted.",
        title: "Account deleted",
      );
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, "Failed to delete account: $e");
    }
  }

  // Creates a new admin account WITHOUT logging the current admin out.
  // (A second Firebase app instance is used just for creating the login.)
  Future<void> createAdminAccount(
    String firstName,
    String middleName,
    String lastName,
    String email,
    String password,
  ) async {
    FirebaseApp secondary;
    try {
      secondary = Firebase.app("adminCreator");
    } catch (_) {
      secondary = await Firebase.initializeApp(
        name: "adminCreator",
        options: Firebase.app().options,
      );
    }
    final secondaryAuth = FirebaseAuth.instanceFor(app: secondary);

    try {
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;

      // the profile is saved with the logged-in admin's permission
      await FirebaseFirestore.instance.collection("users").doc(user.uid).set({
        "uid": user.uid,
        "firstName": firstName,
        "middleName": middleName,
        "lastName": lastName,
        "email": email,
        "role": "admin",
        "createdAt": Timestamp.now(),
      });

      await user.sendEmailVerification();
    } finally {
      await secondaryAuth.signOut();
    }
  }

  Future<void> showAddAdminDialog() async {
    final formKey = GlobalKey<FormState>();
    final firstCtrl = TextEditingController();
    final middleCtrl = TextEditingController();
    final lastCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? errorText;
    bool saving = false;
    bool obscure = true;

    final createdEmail = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.admin_panel_settings, color: Colors.purple.shade700),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  "Add Admin Account",
                  style: TextStyle(fontSize: 20),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 4),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: firstCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: (v) => Validators.name(v, "First name"),
                    decoration: const InputDecoration(
                      labelText: "First Name",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: middleCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: Validators.middleName,
                    decoration: const InputDecoration(
                      labelText: "Middle Name (optional)",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: lastCtrl,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: [LengthLimitingTextInputFormatter(50)],
                    validator: (v) => Validators.name(v, "Last name"),
                    decoration: const InputDecoration(
                      labelText: "Last Name",
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    inputFormatters: [LengthLimitingTextInputFormatter(100)],
                    validator: Validators.email,
                    decoration: const InputDecoration(
                      labelText: "Email",
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: passCtrl,
                    obscureText: obscure,
                    inputFormatters: [LengthLimitingTextInputFormatter(64)],
                    validator: Validators.password,
                    decoration: InputDecoration(
                      labelText: "Password",
                      errorMaxLines: 3,
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: Colors.purple.shade700,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            "A verification email will be sent. The new admin must verify it before logging in.",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(errorText!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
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
                      if (!formKey.currentState!.validate()) return;

                      final email = emailCtrl.text.trim().toLowerCase();

                      setDialogState(() {
                        saving = true;
                        errorText = null;
                      });
                      try {
                        await createAdminAccount(
                          firstCtrl.text.trim(),
                          middleCtrl.text.trim(),
                          lastCtrl.text.trim(),
                          email,
                          passCtrl.text,
                        );
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, email);
                        }
                      } on FirebaseAuthException catch (e) {
                        setDialogState(() {
                          saving = false;
                          errorText = Validators.authError(e);
                        });
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          errorText = "Could not create account: $e";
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
                  : const Text("Create"),
            ),
          ],
        ),
      ),
    );

    if (createdEmail != null && mounted) {
      await showSuccessDialog(
        context,
        "Admin account created. A verification email was sent to $createdEmail.",
        title: "Admin created",
      );
    }
  }

  // one icon + text line inside the account dialog
  Widget dialogLine(IconData icon, String text, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.purple.shade400),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color))),
        ],
      ),
    );
  }

  // Account information + management buttons
  void showUserDialog(String uid, Map<String, dynamic> data) {
    final String name = displayName(data);
    final String role = data["role"] ?? "customer";
    final bool disabled = data["disabled"] == true;
    final bool isMe = uid == myUid;
    final created = data["createdAt"];

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(name.isEmpty ? "User" : name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ProfileAvatar(
                  url: (data["photoUrl"] ?? "").toString(),
                  radius: 44,
                  fullView: true, // tap to view the photo full screen
                ),
              ),
              const SizedBox(height: 14),
              dialogLine(Icons.email_outlined, "Email: ${data["email"] ?? "-"}"),
              if ((data["phone"] ?? "").toString().isNotEmpty)
                dialogLine(Icons.phone_outlined, "Phone: ${data["phone"]}"),
              dialogLine(Icons.badge_outlined, "Role: ${roleName(role)}"),
              dialogLine(
                Icons.calendar_today_outlined,
                "Joined: ${created is Timestamp ? formatDate(created.toDate()) : "-"}",
              ),
              dialogLine(
                disabled ? Icons.block : Icons.check_circle_outline,
                "Status: ${disabled ? "Deactivated" : "Active"}",
                color: disabled ? Colors.red : Colors.green.shade700,
              ),
              if (isMe) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "This is your own account.",
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            child: const Text("Close"),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          if (!isMe && role == "admin")
            TextButton(
              child: const Text(
                "Delete Admin",
                style: TextStyle(color: Colors.red),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                deleteAdmin(uid, name);
              },
            ),
          if (!isMe)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: disabled ? Colors.green : Colors.red,
              ),
              child: Text(disabled ? "Activate" : "Deactivate"),
              onPressed: () {
                Navigator.pop(dialogContext);
                setSuspended(uid, name, role, !disabled);
              },
            ),
        ],
      ),
    );
  }

  // ------------------------- LIST OF ONE ROLE -------------------------
  Widget userList(List<QueryDocumentSnapshot> docs, String role) {
    final users = docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      if ((data["role"] ?? "customer") != role) return false;
      final text = "${displayName(data)} ${data["email"] ?? ""}".toLowerCase();
      return text.contains(searchText);
    }).toList();

    if (users.isEmpty) {
      return Center(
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
                Icons.people_outline,
                size: 36,
                color: Colors.purple.shade300,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "No accounts found.",
              style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      itemCount: users.length,
      itemBuilder: (context, index) {
        final doc = users[index];
        final data = doc.data() as Map<String, dynamic>;
        final String name = displayName(data);
        final bool disabled = data["disabled"] == true;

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
                left: BorderSide(
                  color: role == "owner"
                      ? Colors.purple
                      : role == "admin"
                      ? Colors.teal
                      : Colors.blue,
                  width: 5,
                ),
              ),
            ),
            child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: ProfileAvatar(
              url: (data["photoUrl"] ?? "").toString(),
              radius: 22,
            ),
            title: Text(
              name.isEmpty ? "(no name)" : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              data["email"] ?? "",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: disabled
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      "Deactivated",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : Icon(Icons.chevron_right, color: Colors.grey.shade400),
            onTap: () => showUserDialog(doc.id, data),
          ),
          ),
        );
      },
    );
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // title + Add Admin button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    "Manage Users",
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
                  icon: const Icon(Icons.person_add, size: 18),
                  label: const Text("Add Admin"),
                  onPressed: showAddAdminDialog,
                ),
              ],
            ),
          ),

          // search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: searchCtrl,
              onChanged: (value) {
                setState(() => searchText = value.trim().toLowerCase());
              },
              decoration: InputDecoration(
                hintText: "Search name or email...",
                prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
              ),
            ),
          ),
          const SizedBox(height: 8),

          TabBar(
            labelColor: Colors.purple.shade700,
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: Colors.purple.shade700,
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.w600),
            tabs: const [
              Tab(text: "Customers"),
              Tab(text: "Shop Owners"),
              Tab(text: "Admins"),
            ],
          ),

          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: service.getAllUsers(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text("Error: ${snapshot.error}"));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;

                return TabBarView(
                  children: [
                    userList(docs, "customer"),
                    userList(docs, "owner"),
                    userList(docs, "admin"),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}