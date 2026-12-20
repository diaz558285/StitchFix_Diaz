import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:stitchfix/auth/auth_service.dart';
import 'package:stitchfix/auth/register_page.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final AuthService auth = AuthService();
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController passwordCtrl = TextEditingController();
  bool loading = false;
  bool obscurePassword = true;

  // Errors and confirmations both open a dialog.
  void showError(String message, {String title = "Something went wrong"}) {
    if (!mounted) return;
    showErrorDialog(context, message, title: title);
  }

  void showMessage(String message) {
    if (!mounted) return;
    showSuccessDialog(context, message, title: "Done");
  }

  Future<void> loginWithEmail() async {
    final emailError = Validators.email(emailCtrl.text);
    if (emailError != null) {
      showError(emailError, title: "Invalid email");
      return;
    }
    if (passwordCtrl.text.isEmpty) {
      showError("Please enter your password.", title: "Missing password");
      return;
    }

    setState(() => loading = true);
    try {
      final user = await auth.signInWithEmail(
        emailCtrl.text.trim(),
        passwordCtrl.text,
      );

      if (user != null && !user.emailVerified) {
        await showVerifyDialog(user);
        await auth.signOut();
      }
      // If verified, main.dart opens the home page for the user's role.
    } on FirebaseAuthException catch (e) {
      showError(
        e.code == "invalid-credential" ||
                e.code == "wrong-password" ||
                e.code == "user-not-found"
            ? "Invalid email or password"
            : Validators.authError(e),
      );
    } catch (e) {
      showError(
        "Something went wrong while logging in. Please check your connection and try again.",
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Tells the user to verify the email and offers to send the link again.
  Future<void> showVerifyDialog(User user) async {
    if (!mounted) return;
    String? info;

    await showDialog(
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
              Icon(
                Icons.mark_email_unread_outlined,
                color: Colors.purple.shade700,
              ),
              const SizedBox(width: 10),
              const Expanded(child: Text("Verify Your Email")),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "We sent a verification link to ${user.email}. Please open it, then log in again.",
              ),
              if (info != null) ...[
                const SizedBox(height: 10),
                Text(info!, style: const TextStyle(color: Colors.purple)),
              ],
            ],
          ),
          actions: [
            TextButton(
              child: const Text("Resend Email"),
              onPressed: () async {
                try {
                  await user.sendEmailVerification();
                  setDialogState(
                    () => info =
                        "Verification email sent again. Check your inbox.",
                  );
                } on FirebaseAuthException catch (e) {
                  setDialogState(
                    () => info = e.code == "too-many-requests"
                        ? "Too many attempts. Please wait a few minutes and try again."
                        : (e.message ?? "Could not send the email."),
                  );
                }
              },
            ),
            ElevatedButton(
              child: const Text("OK"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> loginWithGoogle() async {
    setState(() => loading = true);
    try {
      await auth.signInWithGoogle();
    } on NoAccountException {
      final ctx = appNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        showErrorDialog(
          ctx,
          "This Google account is not registered yet. Please tap Register and create an account first.",
          title: "No account found",
        );
      }
    } catch (e) {
      showError("Google sign-in failed: $e");
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> forgotPassword() async {
    final TextEditingController resetCtrl = TextEditingController(
      text: emailCtrl.text,
    );
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Forgot Password?"),
          content: TextField(
            controller: resetCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: "Email",
              prefixIcon: const Icon(Icons.email_outlined),
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            ElevatedButton(
              child: const Text("Send Reset Link"),
              onPressed: () async {
                final error = Validators.email(resetCtrl.text);
                if (error != null) {
                  setDialogState(() => errorText = error);
                  return;
                }
                try {
                  await auth.resetPassword(resetCtrl.text.trim());
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  showMessage("Password reset email sent. Check your inbox.");
                } catch (e) {
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  showError("Failed to send password reset email.");
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    emailCtrl.dispose();
    passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF1E6FC), Color(0xFFE6EDFC), Color(0xFFFAE8F3)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // logo
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x266A1B9A),
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      "assets/stitchfix_logo.png",
                      height: 130,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // form card
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A6A1B9A),
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          "Welcome Back",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.purple.shade800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Log in to continue to StitchFix",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: "Email",
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: passwordCtrl,
                          obscureText: obscurePassword,
                          decoration: InputDecoration(
                            labelText: "Password",
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setState(() {
                                  obscurePassword = !obscurePassword;
                                });
                              },
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: forgotPassword,
                            child: const Text("Forgot Password?"),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: loading ? null : loginWithEmail,
                            child: loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text("Login with Email"),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                "OR",
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black87,
                              side: BorderSide(color: Colors.grey.shade300),
                            ),
                            icon: const Icon(Icons.login),
                            label: const Text("Sign in with Google"),
                            onPressed: loading ? null : loginWithGoogle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    child: const Text(
                      "Don't have an account? Register",
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const RegisterPage()),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
