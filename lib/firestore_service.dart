import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloudinary_public/cloudinary_public.dart';


// Thrown when a request or payment changed while the user was working on it
// (for example, the customer cancelled while the owner typed a quotation).
class RequestChangedException implements Exception {
  const RequestChangedException();
}

// Same idea as crud_service.dart from the Firebase activity.
class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final CloudinaryPublic _cloudinary = CloudinaryPublic(
    "vv3taogc",
    "flutter_stitchfix_preset",
    cache: false,
  );

  // ------------------------- USERS -------------------------
  Stream<DocumentSnapshot> getUser(String uid) {
    return _db.collection("users").doc(uid).snapshots();
  }

  Future<DocumentSnapshot> getUserOnce(String uid) {
    return _db.collection("users").doc(uid).get();
  }

  // Admin: all registered users
  Stream<QuerySnapshot> getAllUsers() {
    return _db.collection("users").snapshots();
  }

  // Admin or user: update a profile, or deactivate / activate an account
  Future<void> updateUser(String uid, Map<String, dynamic> data) async {
    await _db.collection("users").doc(uid).update(data);
  }

  // ------------------------- SHOPS -------------------------
  // Only shops approved by the admin are shown to customers.
  Stream<QuerySnapshot> getShops() {
    return _db
        .collection("shops")
        .where("status", isEqualTo: "approved")
        .snapshots();
  }

  // Admin: every shop (pending, approved, rejected)
  Stream<QuerySnapshot> getAllShops() {
    return _db.collection("shops").snapshots();
  }

  // The shop document id is the owner's user id (one shop per owner).
  Stream<DocumentSnapshot> getShop(String shopId) {
    return _db.collection("shops").doc(shopId).snapshots();
  }

  Future<DocumentSnapshot> getShopOnce(String shopId) {
    return _db.collection("shops").doc(shopId).get();
  }

  // Creates the shop the first time (status = pending, waits for the admin),
  // and only updates the profile fields after that.
  Future<void> saveShop(String ownerId, Map<String, dynamic> data) async {
    final ref = _db.collection("shops").doc(ownerId);
    final doc = await ref.get();
    if (!doc.exists) {
      data["ownerId"] = ownerId;
      data["status"] = "pending";
      data["createdAt"] = Timestamp.now();
    }
    await ref.set(data, SetOptions(merge: true));
  }

  // Admin: pending, approved or rejected (a rejection needs a reason)
  Future<void> updateShopStatus(
    String shopId,
    String status, {
    String reason = "",
  }) async {
    await _db.collection("shops").doc(shopId).update({
      "status": status,
      "rejectionReason": status == "rejected" ? reason : FieldValue.delete(),
    });
  }

  // Owner: send a rejected shop back to the admin for another review
  Future<void> resubmitShop(String shopId) async {
    await _db.collection("shops").doc(shopId).update({
      "status": "pending",
      "rejectionReason": FieldValue.delete(),
    });
  }

  // Admin: hide / show a shop when its owner is suspended / reactivated
  Future<void> setOwnerSuspended(String ownerId, bool suspended) async {
    final ref = _db.collection("shops").doc(ownerId);
    final doc = await ref.get();
    if (doc.exists) {
      await ref.update({"suspended": suspended});
    }
  }

  // ------------------------- SERVICES -------------------------
  Stream<QuerySnapshot> getServices(String shopId) {
    return _db
        .collection("shops")
        .doc(shopId)
        .collection("services")
        .snapshots();
  }

  Future<void> addService(String shopId, Map<String, dynamic> data) async {
    await _db.collection("shops").doc(shopId).collection("services").add(data);
  }

  Future<void> updateService(
    String shopId,
    String serviceId,
    Map<String, dynamic> data,
  ) async {
    await _db
        .collection("shops")
        .doc(shopId)
        .collection("services")
        .doc(serviceId)
        .update(data);
  }

  Future<void> deleteService(String shopId, String serviceId) async {
    await _db
        .collection("shops")
        .doc(shopId)
        .collection("services")
        .doc(serviceId)
        .delete();
  }

  // ------------------------- BOOKINGS -------------------------
  // Customer side: bookings made by one customer
  Stream<QuerySnapshot> getMyBookings(String customerId) {
    return _db
        .collection("bookings")
        .where("customerId", isEqualTo: customerId)
        .snapshots();
  }

  // Owner side: bookings sent to one shop
  Stream<QuerySnapshot> getShopBookings(String shopId) {
    return _db
        .collection("bookings")
        .where("shopId", isEqualTo: shopId)
        .snapshots();
  }

  // Admin: every booking
  Stream<QuerySnapshot> getAllBookings() {
    return _db.collection("bookings").snapshots();
  }

  Stream<DocumentSnapshot> getBooking(String bookingId) {
    return _db.collection("bookings").doc(bookingId).snapshots();
  }

  Future<void> addBooking(Map<String, dynamic> booking) async {
    booking["status"] = "pending";
    booking["createdAt"] = Timestamp.now();
    await _db.collection("bookings").add(booking);
  }

  // pending, confirmed, in_progress, completed, cancelled
  Future<void> updateBookingStatus(String bookingId, String status) async {
    final data = <String, dynamic>{"status": status};
    // remember when the work was finished (used by the sales report)
    if (status == "completed") data["completedAt"] = Timestamp.now();
    await _db.collection("bookings").doc(bookingId).update(data);
  }

  // ------------------------- QUOTATION & PAYMENTS -------------------------
  // Owner: send the price quotation (total price + down payment).
  Future<void> sendQuote(
    String bookingId,
    num total,
    num downPayment,
    String note,
    String completionTime,
  ) async {
    final ref = _db.collection("bookings").doc(bookingId);
    final snap = await ref.get();
    final status = (snap.data() ?? {})["status"];
    if (status != "pending" && status != "quoted") {
      throw const RequestChangedException();
    }

    await ref.update({
      "status": "quoted",
      "quotedPrice": total,
      "downPayment": downPayment,
      "quoteNote": note,
      "quotedDuration": completionTime,
      "quotedAt": Timestamp.now(),
      "paymentStatus": "unpaid",
      "paidAmount": 0,
    });
  }

  // Customer: accept the quotation, then pay the down payment.
  Future<void> acceptQuote(String bookingId) async {
    await _db.collection("bookings").doc(bookingId).update({
      "status": "awaiting_payment",
    });
  }

  // Owner: reject a request (the customer sees the reason).
  Future<void> rejectBooking(String bookingId, String reason) async {
    final ref = _db.collection("bookings").doc(bookingId);
    final snap = await ref.get();
    final book = snap.data() ?? {};
    final status = book["status"];
    final bool open =
        status == "pending" ||
        status == "quoted" ||
        status == "awaiting_payment";
    if (!open || book["paymentStatus"] == "awaiting_verification") {
      throw const RequestChangedException();
    }

    await ref.update({"status": "rejected", "rejectionReason": reason});
  }

  // Owner: cancel a request that already passed the down payment.
  // The customer sees the reason. refunded = the down payment was given back.
  // Refused when the request changed meanwhile.
  Future<void> cancelByOwner(
    String bookingId,
    String reason,
    bool refunded,
  ) async {
    final bookRef = _db.collection("bookings").doc(bookingId);
    final snap = await bookRef.get();
    final book = snap.data();
    const stages = ["confirmed", "received", "in_progress", "ready"];
    if (book == null ||
        !stages.contains(book["status"]) ||
        book["paymentStatus"] == "awaiting_verification" ||
        book["paymentStatus"] == "fully_paid") {
      throw const RequestChangedException();
    }

    final batch = _db.batch();
    batch.update(bookRef, {
      "status": "cancelled",
      "cancelReason": reason,
      "cancelledBy": "owner",
      "cancelledAt": Timestamp.now(),
      "refundStatus": refunded ? "refunded" : "kept",
    });

    // a refunded down payment no longer counts in the totals
    if (refunded) {
      final paySnap = await _db
          .collection("payments")
          .where("bookingId", isEqualTo: bookingId)
          .get();
      for (final doc in paySnap.docs) {
        if (doc.data()["status"] == "verified") {
          batch.update(doc.reference, {
            "refunded": true,
            "refundedAt": Timestamp.now(),
          });
        }
      }
    }
    await batch.commit();
  }
  
  // payments of one booking, one shop, one customer, or all (admin)
  Stream<QuerySnapshot> getBookingPayments(String bookingId) {
    return _db
        .collection("payments")
        .where("bookingId", isEqualTo: bookingId)
        .snapshots();
  }

  Stream<QuerySnapshot> getShopPayments(String shopId) {
    return _db
        .collection("payments")
        .where("shopId", isEqualTo: shopId)
        .snapshots();
  }

  Stream<QuerySnapshot> getMyPayments(String customerId) {
    return _db
        .collection("payments")
        .where("customerId", isEqualTo: customerId)
        .snapshots();
  }

  Stream<QuerySnapshot> getAllPayments() {
    return _db.collection("payments").snapshots();
  }

  // Customer: send a payment for the shop to verify.
  Future<void> addPayment(Map<String, dynamic> payment) async {
    payment["status"] = "awaiting_verification";
    payment["createdAt"] = Timestamp.now();

    final batch = _db.batch();
    batch.set(_db.collection("payments").doc(), payment);
    batch.update(_db.collection("bookings").doc(payment["bookingId"]), {
      "paymentStatus": "awaiting_verification",
    });
    await batch.commit();
  }

  // Owner: the customer paid cash at the shop. The owner records it and the
  // payment is verified right away (same rules as a verified GCash payment).
  // type = "down_payment" or "remaining_balance"
  Future<void> recordCashPayment(
    String bookingId,
    String type,
    String customerName,
  ) async {
    final bookSnap = await _db.collection("bookings").doc(bookingId).get();
    final book = bookSnap.data();
    if (book == null || book["quotedPrice"] is! num) {
      throw const RequestChangedException();
    }

    // the request must still be waiting for exactly this payment
    final bool isDown = type == "down_payment";
    final String status = (book["status"] ?? "").toString();
    final String payStatus = (book["paymentStatus"] ?? "unpaid").toString();
    final bool waiting = isDown
        ? status == "awaiting_payment"
        : status == "ready";
    if (!waiting ||
        payStatus == "awaiting_verification" ||
        payStatus == "fully_paid") {
      throw const RequestChangedException();
    }

    final num total = book["quotedPrice"] as num;
    final num paid = book["paidAmount"] is num ? book["paidAmount"] as num : 0;
    final num left = ((total - paid) * 100).round() / 100;
    final num amount = isDown ? ((book["downPayment"] as num?) ?? 0) : left;
    if (amount <= 0) throw const RequestChangedException();

    final payRef = await _db.collection("payments").add({
      "bookingId": bookingId,
      "shopId": book["shopId"],
      "ownerId": book["ownerId"] ?? book["shopId"],
      "customerId": book["customerId"],
      "customerName": customerName,
      "shopName": book["shopName"] ?? "",
      "serviceName": book["serviceName"] ?? "",
      "type": type,
      "method": "cash",
      "amount": amount,
      "reference": "",
      "proofUrl": "",
      "recordedByOwner": true,
      "status": "awaiting_verification",
      "createdAt": Timestamp.now(),
    });

    try {
      await verifyPayment(payRef.id);
    } catch (e) {
      await payRef.delete(); // do not leave a half-recorded payment behind
      rethrow;
    }
  }

  // Owner: the money arrived. A verified down payment confirms the request;
  // a verified balance completes it.
  Future<void> verifyPayment(String paymentId) async {
    final payRef = _db.collection("payments").doc(paymentId);
    final paySnap = await payRef.get();
    final pay = paySnap.data();
    // already handled (or gone): tell the caller instead of doing nothing
    if (pay == null || pay["status"] != "awaiting_verification") {
      throw const RequestChangedException();
    }

    final bookRef = _db.collection("bookings").doc(pay["bookingId"]);
    final bookSnap = await bookRef.get();
    final book = bookSnap.data();
    if (book == null) throw const RequestChangedException();

    final num amount = pay["amount"] as num;
    final num total = book["quotedPrice"] as num;
    final num before = book["paidAmount"] is num
        ? book["paidAmount"] as num
        : 0;
    final num paid = ((before + amount) * 100).round() / 100;
    final bool full = paid >= total;

    final update = <String, dynamic>{
      "paidAmount": paid,
      "paymentStatus": full ? "fully_paid" : "partially_paid",
    };
    if (pay["type"] == "down_payment") {
      update["status"] = "confirmed";
    } else if (full) {
      update["status"] = "completed";
      update["completedAt"] = Timestamp.now();
    }

    final batch = _db.batch();
    batch.update(payRef, {"status": "verified", "verifiedAt": Timestamp.now()});
    batch.update(bookRef, update);
    await batch.commit();
  }
  
  // true when this GCash reference number was already used for a payment
  // (rejected payments do not count, so the customer can send it again)
  Future<bool> isReferenceUsed(String reference) async {
    final snap = await _db
        .collection("payments")
        .where("reference", isEqualTo: reference)
        .get();
    return snap.docs.any((d) => (d.data())["status"] != "rejected");
  }

  // Owner: the payment is wrong (for example the reference does not match).
  Future<void> rejectPayment(String paymentId, String reason) async {
    final payRef = _db.collection("payments").doc(paymentId);
    final paySnap = await payRef.get();
    final pay = paySnap.data();
    if (pay == null || pay["status"] != "awaiting_verification") {
      throw const RequestChangedException();
    }

    final bookRef = _db.collection("bookings").doc(pay["bookingId"]);
    final bookSnap = await bookRef.get();
    final book = bookSnap.data() ?? {};
    final num paid = book["paidAmount"] is num ? book["paidAmount"] as num : 0;

    final batch = _db.batch();
    batch.update(payRef, {
      "status": "rejected",
      "rejectionReason": reason,
      "verifiedAt": Timestamp.now(),
    });
    if (bookSnap.exists) {
      batch.update(bookRef, {
        "paymentStatus": paid > 0 ? "partially_paid" : "unpaid",
      });
    }
    await batch.commit();
  }

  // ------------------------- REVIEWS -------------------------
  // One review per booking: the review document id is the booking id.
  Stream<DocumentSnapshot> getReview(String bookingId) {
    return _db.collection("reviews").doc(bookingId).snapshots();
  }

  Stream<QuerySnapshot> getShopReviews(String shopId) {
    return _db
        .collection("reviews")
        .where("shopId", isEqualTo: shopId)
        .snapshots();
  }

  // Creates the review, or updates it (the original createdAt is kept).
  Future<void> saveReview(String bookingId, Map<String, dynamic> data) async {
    final ref = _db.collection("reviews").doc(bookingId);
    final doc = await ref.get();
    if (!doc.exists) {
      data["createdAt"] = Timestamp.now();
    }
    data["updatedAt"] = Timestamp.now();
    await ref.set(data, SetOptions(merge: true));
  }

  Future<void> deleteReview(String bookingId) async {
    await _db.collection("reviews").doc(bookingId).delete();
  }

  // ------------------------- BUSINESS DOCUMENTS -------------------------
  // Permit + valid ID of a shop (kept apart from the public shop record).
  Stream<DocumentSnapshot> getShopDocuments(String shopId) {
    return _db.collection("shopDocuments").doc(shopId).snapshots();
  }

  Future<DocumentSnapshot> getShopDocumentsOnce(String shopId) {
    return _db.collection("shopDocuments").doc(shopId).get();
  }

  Future<void> saveShopDocuments(
    String shopId,
    Map<String, dynamic> data,
  ) async {
    data["updatedAt"] = Timestamp.now();
    await _db
        .collection("shopDocuments")
        .doc(shopId)
        .set(data, SetOptions(merge: true));
  }

  // Admin asks the owner for updated documents (e.g. the permit expired).
  Future<void> requestDocumentUpdate(String shopId, String reason) async {
    await _db.collection("shopDocuments").doc(shopId).set({
      "updateRequested": true,
      "updateReason": reason,
      "updateRequestedAt": Timestamp.now(),
    }, SetOptions(merge: true));
  }

  // true when another shop already uses this permit number
  Future<bool> isPermitNumberUsed(String number, String shopId) async {
    final snap = await _db
        .collection("shopDocuments")
        .where("permitNumber", isEqualTo: number)
        .get();
    return snap.docs.any((d) => d.id != shopId);
  }

  // ------------------------- CLOUDINARY -------------------------
  // Upload a photo to Cloudinary and return its URL.
  Future<String> uploadImage(File file) async {
    final response = await _cloudinary.uploadFile(
      CloudinaryFile.fromFile(
        file.path,
        resourceType: CloudinaryResourceType.Image,
      ),
    );
    return response.secureUrl;
  }

  // Admin: delete a user's profile document (the login stays in Firebase Auth)
  Future<void> deleteUserProfile(String uid) async {
    await _db.collection("users").doc(uid).delete();
  }

  // Delete everything that belongs to one account (used by Delete Account).
  // role = "customer" or "owner". The Firebase login is deleted separately.
  Future<void> deleteAccountData(String uid, String role) async {
    if (role == "owner") {
      final services = await _db
          .collection("shops")
          .doc(uid)
          .collection("services")
          .get();
      for (final s in services.docs) {
        await s.reference.delete();
      }
      await _db.collection("shopDocuments").doc(uid).delete();
      await _db.collection("shops").doc(uid).delete();
    }

    // reviews written by a customer, or reviews of an owner's shop
    final reviews = await _db
        .collection("reviews")
        .where(role == "owner" ? "shopId" : "customerId", isEqualTo: uid)
        .get();
    for (final r in reviews.docs) {
      await r.reference.delete();
    }

    await _db.collection("users").doc(uid).delete();
  }
}
