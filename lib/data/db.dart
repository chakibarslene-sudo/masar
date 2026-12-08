import 'dart:io';
import 'dart:math' show min;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../core/format.dart';
import '../core/models.dart';

typedef Json = Map<String, dynamic>;

class SlotTakenException implements Exception {}

/// All Firestore access lives here.
///
/// Double-booking protection: every booked slot cell is a document in `slotLocks`
/// whose ID is `staffId_date_startMin`. Booking runs in ONE transaction that
/// reads all needed lock IDs, aborts if any exists, and writes the appointment
/// plus its locks. The security rules additionally refuse to create a lock that
/// already exists, and refuse appointments whose locks were not created with them.
class Db {
  Db._();
  static final i = Db._();
  final _f = FirebaseFirestore.instance;
  String get uid => FirebaseAuth.instance.currentUser!.uid;
  FieldValue get _now => FieldValue.serverTimestamp();

  CollectionReference<Json> get _shops => _f.collection('shops');
  CollectionReference<Json> get _appts => _f.collection('appointments');
  CollectionReference<Json> get _locks => _f.collection('slotLocks');

  // ---------- users ----------
  Stream<DocumentSnapshot<Json>> userDoc(String id) =>
      _f.collection('users').doc(id).snapshots(includeMetadataChanges: true);

  Future<void> createUser(String name, String role, String lang) => _f.collection('users').doc(uid).set({
        'name': name,
        'phone': FirebaseAuth.instance.currentUser!.phoneNumber,
        'role': role,
        if (role == 'barber') 'barberStatus': 'pending',
        'lang': lang,
        'createdAt': _now,
      });

  Future<void> updateUser(Json data) => _f.collection('users').doc(uid).update(data);

  Future<void> saveFcmToken() async {
    try {
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      final t = await m.getToken();
      if (t != null) await updateUser({'fcmToken': t});
      m.onTokenRefresh.listen((t) => updateUser({'fcmToken': t}));
    } catch (_) {}
  }

  // ---------- shops ----------
  Stream<List<Shop>> shops() =>
      _shops.where('isActive', isEqualTo: true).limit(100).snapshots().map((s) => s.docs.map(Shop.fromDoc).toList());

  Stream<Shop?> shop(String id) => _shops.doc(id).snapshots().map((d) => d.exists ? Shop.fromDoc(d) : null);

  Stream<List<Service>> services(String shopId) => _shops
      .doc(shopId)
      .collection('services')
      .snapshots()
      .map((s) => s.docs.map(Service.fromDoc).toList()..sort((a, b) => a.price.compareTo(b.price)));

  Stream<List<Staff>> staff(String shopId) => _shops
      .doc(shopId)
      .collection('staff')
      .snapshots()
      .map((s) => s.docs.map(Staff.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  Stream<List<Review>> reviews(String shopId) => _shops
      .doc(shopId)
      .collection('reviews')
      .orderBy('createdAt', descending: true)
      .limit(20)
      .snapshots()
      .map((s) => s.docs.map(Review.fromDoc).toList());

  Future<void> createShop(Shop s, String ownerName) async {
    final b = _f.batch();
    final ref = _shops.doc(uid);
    b.set(ref, {
      ...s.toMap(),
      'ownerId': uid,
      'ratingSum': 0,
      'ratingCount': 0,
      'minPrice': 0,
      'isActive': false,
      'createdAt': _now,
    });
    b.set(ref.collection('staff').doc(), {'name': ownerName});
    await b.commit();
  }

  Future<void> updateShop(Json data) => _shops.doc(uid).update(data);

  Future<void> saveService(Service s) async {
    final c = _shops.doc(uid).collection('services');
    if (s.id.isEmpty) {
      await c.add(s.toMap());
    } else {
      await c.doc(s.id).set(s.toMap());
    }
    await _refreshPrice();
  }

  Future<void> deleteService(String id) async {
    await _shops.doc(uid).collection('services').doc(id).delete();
    await _refreshPrice();
  }

  /// A shop becomes visible to customers once it has at least one service.
  Future<void> _refreshPrice() async {
    final q = await _shops.doc(uid).collection('services').get();
    final prices = q.docs.map((d) => (d['price'] as num).toInt()).toList();
    await _shops.doc(uid).update({'minPrice': prices.isEmpty ? 0 : prices.reduce(min), 'isActive': prices.isNotEmpty});
  }

  Future<void> addStaff(String name) => _shops.doc(uid).collection('staff').add({'name': name});
  Future<void> deleteStaff(String id) => _shops.doc(uid).collection('staff').doc(id).delete();

  // ---------- slots & booking ----------
  Stream<Set<int>> takenCells(String staffId, String date) => _locks
      .where('staffId', isEqualTo: staffId)
      .where('date', isEqualTo: date)
      .snapshots()
      .map((s) => {for (final d in s.docs) (d['startMin'] as num).toInt()});

  /// Books atomically. With [replacing], the old appointment is cancelled in the same transaction (reschedule).
  /// Throws [SlotTakenException] if any needed cell is already locked.
  Future<String> book({
    required Shop shop,
    required Staff staff,
    required Service svc,
    required DateTime day,
    required int startMin,
    Appointment? replacing,
  }) async {
    final me = (await _f.collection('users').doc(uid).get()).data() ?? {};
    final step = shop.slotStep;
    final cells = (svc.duration / step).ceil();
    final date = dateKey(day);
    final ref = _appts.doc();
    final startAt = DateTime(day.year, day.month, day.day).add(Duration(minutes: startMin));
    final locks = [for (var i = 0; i < cells; i++) _locks.doc(lockId(staff.id, date, startMin + i * step))];

    await _f.runTransaction((tx) async {
      for (final l in locks) {
        if ((await tx.get(l)).exists) throw SlotTakenException();
      }
      if (replacing != null) {
        final old = _appts.doc(replacing.id);
        final snap = await tx.get(old);
        final st = snap.data()?['status'];
        if (st == 'pending' || st == 'confirmed') {
          tx.update(old, {'status': 'cancelled', 'updatedAt': _now});
          for (final id in replacing.lockIds) {
            tx.delete(_locks.doc(id));
          }
        }
      }
      tx.set(ref, {
        'shopId': shop.id,
        'shopName': shop.name,
        'ownerId': shop.ownerId,
        'staffId': staff.id,
        'staffName': staff.name,
        'customerId': uid,
        'customerName': me['name'] ?? '',
        'customerPhone': FirebaseAuth.instance.currentUser?.phoneNumber ?? '',
        'serviceId': svc.id,
        'serviceName': svc.name,
        'priceDzd': svc.price,
        'durationMin': svc.duration,
        'date': date,
        'startMin': startMin,
        'endMin': startMin + svc.duration,
        'step': step,
        'cells': cells,
        'startAt': Timestamp.fromDate(startAt),
        'status': shop.autoAccept ? 'confirmed' : 'pending',
        'reviewed': false,
        'createdAt': _now,
        'updatedAt': _now,
        if (replacing != null) 'rescheduledFrom': replacing.id,
      });
      for (var i = 0; i < cells; i++) {
        tx.set(locks[i], {
          'appointmentId': ref.id,
          'shopId': shop.id,
          'staffId': staff.id,
          'date': date,
          'startMin': startMin + i * step,
        });
      }
    });
    return ref.id;
  }

  /// status = 'cancelled' | 'rejected'. Frees the slot cells in the same transaction.
  Future<void> closeAppt(Appointment a, String status) => _f.runTransaction((tx) async {
        final ref = _appts.doc(a.id);
        final cur = await tx.get(ref);
        final st = cur.data()?['status'];
        if (st != 'pending' && st != 'confirmed') return;
        tx.update(ref, {'status': status, 'updatedAt': _now});
        for (final id in a.lockIds) {
          tx.delete(_locks.doc(id));
        }
      });

  Future<void> setStatus(String id, String status) =>
      _appts.doc(id).update({'status': status, 'updatedAt': _now});

  Future<void> addReview(Appointment a, int rating, String comment, String name) async {
    final shopRef = _shops.doc(a.shopId);
    final b = _f.batch();
    b.set(shopRef.collection('reviews').doc(a.id),
        {'customerId': uid, 'customerName': name, 'rating': rating, 'comment': comment, 'createdAt': _now});
    b.update(shopRef, {
      'ratingSum': FieldValue.increment(rating),
      'ratingCount': FieldValue.increment(1),
      'lastReviewId': a.id,
    });
    b.update(_appts.doc(a.id), {'reviewed': true, 'updatedAt': _now});
    await b.commit();
  }

  // ---------- appointment queries ----------
  List<Appointment> _list(QuerySnapshot<Json> s) =>
      s.docs.map(Appointment.fromDoc).toList()..sort((a, b) => a.startAt.compareTo(b.startAt));

  Stream<List<Appointment>> myAppointments() =>
      _appts.where('customerId', isEqualTo: uid).limit(150).snapshots().map(_list);

  Stream<List<Appointment>> shopAppointments(String fromKey, String toKey) => _appts
      .where('ownerId', isEqualTo: uid)
      .where('date', isGreaterThanOrEqualTo: fromKey)
      .where('date', isLessThanOrEqualTo: toKey)
      .snapshots()
      .map(_list);

  Stream<Appointment?> appointment(String id) =>
      _appts.doc(id).snapshots().map((d) => d.exists ? Appointment.fromDoc(d) : null);

  // ---------- storage ----------
  Future<String> uploadImage(File f, String path) async {
    final ref = FirebaseStorage.instance.ref(path);
    await ref.putFile(f, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  Future<void> deleteImage(String url) async {
    try {
      await FirebaseStorage.instance.refFromURL(url).delete();
    } catch (_) {}
  }
}
