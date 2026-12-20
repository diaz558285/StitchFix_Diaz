import 'package:firebase_auth/firebase_auth.dart';

// Simple input checks shared by all screens.
// Each function returns an error message, or null when the value is OK.
class Validators {
  // required text with a minimum and maximum length
  static String? text(
    String? value,
    String label, {
    int min = 1,
    int max = 100,
  }) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return "$label is required.";
    if (t.length < min) return "$label must be at least $min characters.";
    if (t.length > max) return "$label must be at most $max characters.";
    return null;
  }

  // optional text with only a maximum length
  static String? optionalText(String? value, String label, {int max = 300}) {
    if ((value ?? "").trim().length > max) {
      return "$label must be at most $max characters.";
    }
    return null;
  }

  // first / last names: letters, spaces and . ' -
  static String? name(String? value, String label) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return "$label is required.";
    if (t.length < 2) return "$label must be at least 2 characters.";
    if (t.length > 50) return "$label must be at most 50 characters.";
    if (!RegExp(r"^[A-Za-zÀ-ÿ\s.'-]+$").hasMatch(t)) {
      return "$label can only contain letters.";
    }
    return null;
  }

  // optional middle name (can be just an initial): letters, spaces and . ' -
  static String? middleName(String? value) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return null; // optional
    if (t.length > 50) return "Middle name must be at most 50 characters.";
    if (!RegExp(r"^[A-Za-zÀ-ÿ\s.'-]+$").hasMatch(t)) {
      return "Middle name can only contain letters.";
    }
    return null;
  }

  static String? email(String? value) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return "Email is required.";
    if (t.length > 100) return "Email must be at most 100 characters.";
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
      return "Enter a valid email address.";
    }
    return null;
  }

  // used when creating an account (not when logging in)
  static String? password(String? value) {
    final t = value ?? "";
    if (t.isEmpty) return "Password is required.";
    if (t.length < 8) return "Password must be at least 8 characters.";
    if (t.length > 64) return "Password must be at most 64 characters.";
    if (!RegExp(r'[A-Z]').hasMatch(t)) {
      return "Add at least one capital letter.";
    }
    if (!RegExp(r'[0-9]').hasMatch(t)) {
      return "Add at least one number.";
    }
    if (!RegExp(r'[^A-Za-z0-9\s]').hasMatch(t)) {
      return "Add at least one special character (e.g. ! @ # \$ %).";
    }
    return null;
  }

  // Philippine mobile number: 11 digits starting with 09
  static String? phone(String? value) {
    final t = (value ?? "").replaceAll(RegExp(r'[\s-]'), "");
    if (t.isEmpty) return "Contact number is required.";
    if (!RegExp(r'^09\d{9}$').hasMatch(t)) {
      return "Contact number must be 11 digits and start with 09.";
    }
    return null;
  }

  // optional estimated completion time: a number (or range) and a unit,
  // e.g. "30 minutes", "2 hours", "2-3 days"
  static String? duration(String? value) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return null; // optional
    if (t.length > 40) return "Must be at most 40 characters.";
    final ok = RegExp(
      r'^\d+(\s*-\s*\d+)?\s*(minutes?|mins?|hours?|hrs?|days?|weeks?)$',
      caseSensitive: false,
    ).hasMatch(t);
    if (!ok) {
      return "Add a unit, e.g. 30 minutes, 2 hours or 2-3 days.";
    }
    return null;
  }

  static String? price(String? value) {
    final t = (value ?? "").trim();
    if (t.isEmpty) return "Price is required.";
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) {
      return "Enter a valid amount, e.g. 150 or 150.50.";
    }
    final n = num.parse(t);
    if (n <= 0) return "Price must be greater than 0.";
    if (n > 100000) return "Price must be at most ₱100,000.";
    return null;
  }

  // Friendly text for the most common Firebase Auth errors
  static String authError(FirebaseAuthException e) {
    switch (e.code) {
      case "email-already-in-use":
        return "This email is already registered. Try logging in instead.";
      case "invalid-email":
        return "Enter a valid email address.";
      case "weak-password":
        return "That password is too weak. Use at least 8 characters.";
      case "network-request-failed":
        return "No internet connection. Please check your network and try again.";
      case "too-many-requests":
        return "Too many attempts. Please wait a few minutes and try again.";
      default:
        return e.message ?? "Something went wrong. Please try again.";
    }
  }
}
