import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

// Thrown when a Google account has not registered in StitchFix yet.
class NoAccountException implements Exception {
  const NoAccountException();
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn? _googleSignIn = kIsWeb ? null : GoogleSignIn();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Save the user's profile in the "users" collection.
  // role = "customer", "owner" or "admin"
  Future<void> saveUserProfile(
    User user,
    String firstName,
    String lastName,
    String role, {
    String middleName = "",
  }) async {
    await _db.collection("users").doc(user.uid).set({
      "uid": user.uid,
      "firstName": firstName,
      "middleName": middleName,
      "lastName": lastName,
      "email": user.email ?? "",
      "role": role,
      "createdAt": Timestamp.now(),
    });
  }

  // Google sign-in only works for accounts that already registered in the app
  Future<User?> signInWithGoogle() async {
    UserCredential result;

    if (kIsWeb) {
      result = await _auth.signInWithPopup(GoogleAuthProvider());
    } else {
      final googleUser = await _googleSignIn!.signIn();
      if (googleUser == null) return null;

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      result = await _auth.signInWithCredential(credential);
    }

    final user = result.user;
    if (user == null) return null;

    // no profile = this Google account never registered
    final doc = await _db.collection("users").doc(user.uid).get();
    if (!doc.exists) {
      // Firebase just created an empty login for it, so remove that login
      if (result.additionalUserInfo?.isNewUser == true) {
        await user.delete();
      }
      await signOut();
      throw const NoAccountException();
    }
    return user;
  }

  // Register, save the profile, send the verification email, then sign out
  // (the user must verify the email before logging in).
  Future<User?> registerWithEmail(
    String email,
    String password,
    String firstName,
    String lastName,
    String role, {
    String middleName = "",
  }) async {
    final userCredential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = userCredential.user;
    if (user != null) {
      await saveUserProfile(
        user,
        firstName,
        lastName,
        role,
        middleName: middleName,
      );
      await user.sendEmailVerification();
      await _auth.signOut();
    }
    return user;
  }

  Future<User?> signInWithEmail(String email, String password) async {
    final userCredential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return userCredential.user;
  }

  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      await _googleSignIn?.signOut();
    }
    await _auth.signOut();
  }

  Stream<User?> get userStream => _auth.authStateChanges();
}
