import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stitchfix/auth/auth_service.dart';
import 'package:stitchfix/helpers.dart';
import 'package:stitchfix/validators.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final AuthService auth = AuthService();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  final TextEditingController firstNameCtrl = TextEditingController();
  final TextEditingController middleNameCtrl = TextEditingController();
  final TextEditingController lastNameCtrl = TextEditingController();
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController passwordCtrl = TextEditingController();
  final TextEditingController confirmCtrl = TextEditingController();
  bool loading = false;
  bool obscurePassword = true;
  bool obscureConfirm = true;
  String role = "customer"; // "customer" or "owner"

  @override
  void dispose() {
    firstNameCtrl.dispose();
    middleNameCtrl.dispose();
    lastNameCtrl.dispose();
    emailCtrl.dispose();
    passwordCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> register() async {
    if (!formKey.currentState!.validate()) {
      showErrorDialog(
        context,
        "Please fill in the highlighted fields.",
        title: "Incomplete details",
      );
      return;
    }

    setState(() => loading = true);
    try {
      await auth.registerWithEmail(
        emailCtrl.text.trim().toLowerCase(),
        passwordCtrl.text,
        firstNameCtrl.text.trim(),
        lastNameCtrl.text.trim(),
        role,
        middleName: middleNameCtrl.text.trim(),
      );
      if (!mounted) return;
      await showSuccessDialog(
        context,
        "Verification email sent. Please check your inbox, then log in.",
        title: "Account created",
      );
      if (mounted) Navigator.pop(context); // back to the Login page
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        showErrorDialog(
          context,
          Validators.authError(e),
          title: "Registration failed",
        );
      }
      if (mounted) setState(() => loading = false);
    } catch (e) {
      if (mounted) showErrorDialog(context, "Registration failed: $e");
      if (mounted) setState(() => loading = false);
    }
  }

  // ------------------------- SMALL WIDGETS (design only) -------------------------
  Widget roleChip(String value, String label, IconData icon) {
    final bool selected = role == value;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 18,
        color: selected ? Colors.white : Colors.purple.shade700,
      ),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: Colors.white,
      selectedColor: Colors.purple.shade700,
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.grey.shade800,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(
        color: selected ? Colors.purple.shade700 : Colors.grey.shade300,
      ),
      onSelected: (_) => setState(() => role = value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Register")),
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
              padding: const EdgeInsets.all(20),
              child: Container(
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
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Create your account",
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.purple.shade800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Join StitchFix in a few steps",
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        "I am a...",
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          roleChip("customer", "Customer", Icons.person),
                          roleChip(
                            "owner",
                            "Tailoring Shop Owner",
                            Icons.storefront,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: firstNameCtrl,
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
                        controller: middleNameCtrl,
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
                        controller: lastNameCtrl,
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
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validator: Validators.email,
                        decoration: const InputDecoration(
                          labelText: "Email",
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: passwordCtrl,
                        obscureText: obscurePassword,
                        inputFormatters: [LengthLimitingTextInputFormatter(64)],
                        validator: Validators.password,
                        decoration: InputDecoration(
                          labelText: "Password",
                          errorMaxLines: 3,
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
                      const SizedBox(height: 12),
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: confirmCtrl,
                        obscureText: obscureConfirm,
                        inputFormatters: [LengthLimitingTextInputFormatter(64)],
                        validator: (v) {
                          if ((v ?? "").isEmpty) {
                            return "Please confirm your password.";
                          }
                          if (v != passwordCtrl.text) {
                            return "Passwords do not match.";
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelText: "Confirm Password",
                          prefixIcon: const Icon(Icons.lock_reset),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                obscureConfirm = !obscureConfirm;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: loading ? null : register,
                          child: loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text("Register"),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: TextButton(
                          child: const Text("Already have an account? Login"),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}