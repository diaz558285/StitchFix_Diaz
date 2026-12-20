import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:stitchfix/auth/auth_service.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// Asks the user to type the password again (email accounts only).
// "Forgot password?" sends a reset email to the account's address.
Future<String?> _askPassword(BuildContext context) {
  final TextEditingController ctrl = TextEditingController();
  final String email = FirebaseAuth.instance.currentUser?.email ?? "";
  bool obscure = true;
  String? info;

  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.lock_outline, color: Colors.purple.shade700),
            const SizedBox(width: 10),
            const Expanded(child: Text("Confirm your password")),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              TextField(
                controller: ctrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: "Password",
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  child: const Text("Forgot password?"),
                  onPressed: () async {
                    try {
                      await AuthService().resetPassword(email);
                      setDialogState(
                        () => info =
                            "A reset link was sent to $email. Reset your password, then come back and try again.",
                      );
                    } catch (e) {
                      setDialogState(
                        () => info =
                            "Could not send the reset email. Please try again later.",
                      );
                    }
                  },
                ),
              ),
              if (info != null)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    info!,
                    style: TextStyle(color: Colors.purple.shade800),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("Delete Account"),
            onPressed: () => Navigator.pop(dialogContext, ctrl.text),
          ),
        ],
      ),
    ),
  );
}

// Lets the logged-in customer or shop owner delete their own account.
// role = "customer" or "owner"
Future<void> deleteMyAccount(BuildContext context, String role) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;

  final String uid = user.uid;
  final FirestoreService service = FirestoreService();
  final bool isOwner = role == "owner";

  // 1. confirm
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.warning_amber_rounded,
          color: Colors.red.shade600,
          size: 36,
        ),
      ),
      title: const Text("Delete Account?", textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Text(
          isOwner
              ? "Your account, your shop, its services and its business documents will be deleted. This cannot be undone.\n\nUse this if you registered with the wrong role. You can register again with the same email."
              : "Your account and your reviews will be deleted. This cannot be undone.\n\nUse this if you registered with the wrong role. You can register again with the same email.",
        ),
      ),
      actions: [
        TextButton(
          child: const Text("Cancel"),
          onPressed: () => Navigator.pop(dialogContext, false),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          child: const Text("Continue"),
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;

  // 2. refuse while there are unfinished requests
  try {
    final snap = isOwner
        ? await service.getShopBookings(uid).first
        : await service.getMyBookings(uid).first;
    final active = snap.docs.where((d) {
      final status = ((d.data() as Map<String, dynamic>)["status"] ?? "pending")
          .toString();
      return isActiveStatus(status);
    }).length;

    if (active > 0) {
      if (!context.mounted) return;
      await showErrorDialog(
        context,
        "You still have $active unfinished request${active == 1 ? "" : "s"}. "
        "Finish or cancel ${active == 1 ? "it" : "them"} first, then try again.",
        title: "Cannot delete yet",
      );
      return;
    }
  } catch (e) {
    if (!context.mounted) return;
    await showErrorDialog(context, "Could not check your requests: $e");
    return;
  }

  // 3. ask for the password / Google account again
  try {
    final usesPassword = user.providerData.any(
      (p) => p.providerId == "password",
    );

    if (usesPassword) {
      if (!context.mounted) return;
      final password = await _askPassword(context);
      if (password == null) return;
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: user.email ?? "",
          password: password,
        ),
      );
    } else if (kIsWeb) {
      await user.reauthenticateWithPopup(GoogleAuthProvider());
    } else {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) return;
      final googleAuth = await googleUser.authentication;
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        ),
      );
    }
  } on FirebaseAuthException {
    if (!context.mounted) return;
    await showErrorDialog(
      context,
      "The password is wrong or the sign-in could not be confirmed. Please try again.",
      title: "Not confirmed",
    );
    return;
  } catch (e) {
    if (!context.mounted) return;
    await showErrorDialog(context, "Could not confirm your sign-in: $e");
    return;
  }
  if (!context.mounted) return;

  // 4. delete (a "please wait" dialog stays open meanwhile)
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: const Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text("Deleting your account...")),
          ],
        ),
      ),
    ),
  );

  try {
    await service.deleteAccountData(uid, role);
    await user.delete();
    await AuthService().signOut();
  } catch (e) {
    // the screen may already be gone, so the app-wide navigator is used
    appNavigatorKey.currentState?.pop();
    final ctx = appNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      await showErrorDialog(ctx, "Could not delete the account: $e");
    }
    return;
  }

  appNavigatorKey.currentState?.pop(); // close the "please wait" dialog
  final ctx = appNavigatorKey.currentContext;
  if (ctx != null && ctx.mounted) {
    await showSuccessDialog(
      ctx,
      "Your account was deleted. You can register again with the same email.",
      title: "Account deleted",
    );
  }
}