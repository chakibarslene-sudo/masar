import 'package:cloud_firestore/cloud_firestore.dart';
import 'format.dart';

int _i(dynamic v, [int d = 0]) => v is num ? v.toInt() : d;

/// One lock document per occupied slot cell. The document ID makes double booking impossible.
String lockId(String staffId, String date, int startMin) => '${staffId}_${date}_$startMin';

class AppUser {
  AppUser(this.id, this.name, this.phone, this.role, this.photoUrl);
  final String id, name, phone, role;
  final String? photoUrl;
  factory AppUser.fromMap(String id, Map<String, dynamic> m) =>
      AppUser(id, m['name'] ?? '', m['phone'] ?? '', m['role'] ?? 'customer', m['photoUrl']);
}

class WorkDay {
  WorkDay({this.closed = false, this.open = 540, this.close = 1140});
  bool closed;
  int open, close; // minutes from midnight
  Map<String, dynamic> toMap() => {'closed': closed, 'open': open, 'close': close};
  factory WorkDay.fromMap(Map? m) => m == null
      ? WorkDay()
      : WorkDay(closed: m['closed'] == true, open: _i(m['open'], 540), close: _i(m['close'], 1140));
}

class Range {
  const Range(this.start, this.end);
  final int start, end;
  Map<String, dynamic> toMap() => {'start': start, 'end': end};
  factory Range.fromMap(Map m) => Range(_i(m['start']), _i(m['end']));
}

class Block {
  const Block(this.date, this.start, this.end);
  final String date;
  final int start, end;
  Map<String, dynamic> toMap() => {'date': date, 'start': start, 'end': end};
  factory Block.fromMap(Map m) => Block(m['date'] ?? '', _i(m['start']), _i(m['end']));
}

class Shop {
  Shop({
    required this.id,
    required this.ownerId,
    this.name = '',
    this.description = '',
    this.phone = '',
    this.address = '',
    this.city = '',
    this.lat,
    this.lng,
    List<String>? photos,
    Map<int, WorkDay>? hours,
    List<Range>? breaks,
    List<String>? daysOff,
    List<Block>? blocks,
    this.slotStep = 30,
    this.autoAccept = false,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.minPrice = 0,
    this.isActive = false,
  })  : photos = photos ?? [],
        hours = hours ?? {for (var i = 1; i <= 7; i++) i: WorkDay(closed: i == 5)},
        breaks = breaks ?? [],
        daysOff = daysOff ?? [],
        blocks = blocks ?? [];

  final String id, ownerId;
  String name, description, phone, address, city;
  double? lat, lng;
  List<String> photos;
  Map<int, WorkDay> hours; // DateTime.weekday: 1=Mon … 7=Sun
  List<Range> breaks;
  List<String> daysOff;
  List<Block> blocks;
  int slotStep, ratingSum, ratingCount, minPrice;
  bool autoAccept, isActive;

  double get rating => ratingCount == 0 ? 0 : ratingSum / ratingCount;
  bool openOn(DateTime d) => !(hours[d.weekday]?.closed ?? true) && !daysOff.contains(dateKey(d));

  factory Shop.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    final h = (m['hours'] as Map?) ?? {};
    return Shop(
      id: d.id,
      ownerId: m['ownerId'] ?? d.id,
      name: m['name'] ?? '',
      description: m['description'] ?? '',
      phone: m['phone'] ?? '',
      address: m['address'] ?? '',
      city: m['city'] ?? '',
      lat: (m['lat'] as num?)?.toDouble(),
      lng: (m['lng'] as num?)?.toDouble(),
      photos: List<String>.from(m['photos'] ?? const []),
      hours: {for (var i = 1; i <= 7; i++) i: WorkDay.fromMap(h['$i'] as Map?)},
      breaks: [for (final b in (m['breaks'] as List? ?? [])) Range.fromMap(b as Map)],
      daysOff: List<String>.from(m['daysOff'] ?? const []),
      blocks: [for (final b in (m['blocks'] as List? ?? [])) Block.fromMap(b as Map)],
      slotStep: _i(m['slotStep'], 30),
      autoAccept: m['autoAccept'] == true,
      ratingSum: _i(m['ratingSum']),
      ratingCount: _i(m['ratingCount']),
      minPrice: _i(m['minPrice']),
      isActive: m['isActive'] == true,
    );
  }

  /// Fields the owner may edit (rating fields are protected by the security rules).
  Map<String, dynamic> toMap() => {
        'name': name,
        'description': description,
        'phone': phone,
        'address': address,
        'city': city,
        'lat': lat,
        'lng': lng,
        'photos': photos,
        'hours': {for (final e in hours.entries) '${e.key}': e.value.toMap()},
        'breaks': [for (final b in breaks) b.toMap()],
        'daysOff': daysOff,
        'blocks': [for (final b in blocks) b.toMap()],
        'slotStep': slotStep,
        'autoAccept': autoAccept,
      };
}

class Service {
  Service({this.id = '', required this.name, required this.price, required this.duration});
  final String id, name;
  final int price, duration;
  Map<String, dynamic> toMap() => {'name': name, 'price': price, 'duration': duration};
  factory Service.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) =>
      Service(id: d.id, name: d['name'] ?? '', price: _i(d['price']), duration: _i(d['duration'], 30));
}

class Staff {
  Staff(this.id, this.name);
  final String id, name;
  factory Staff.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) => Staff(d.id, d['name'] ?? '');
}

class Review {
  Review(this.name, this.rating, this.comment);
  final String name, comment;
  final int rating;
  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) =>
      Review(d['customerName'] ?? '', _i(d['rating']), d['comment'] ?? '');
}

class Appointment {
  Appointment(this.id, Map<String, dynamic> m)
      : shopId = m['shopId'] ?? '',
        shopName = m['shopName'] ?? '',
        ownerId = m['ownerId'] ?? '',
        staffId = m['staffId'] ?? '',
        staffName = m['staffName'] ?? '',
        customerId = m['customerId'] ?? '',
        customerName = m['customerName'] ?? '',
        customerPhone = m['customerPhone'] ?? '',
        serviceId = m['serviceId'] ?? '',
        serviceName = m['serviceName'] ?? '',
        price = _i(m['priceDzd']),
        duration = _i(m['durationMin']),
        date = m['date'] ?? '',
        startMin = _i(m['startMin']),
        step = _i(m['step'], 30),
        cells = _i(m['cells'], 1),
        startAt = (m['startAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        status = m['status'] ?? 'pending',
        reviewed = m['reviewed'] == true;

  final String id, shopId, shopName, ownerId, staffId, staffName, customerId, customerName, customerPhone;
  final String serviceId, serviceName, date, status;
  final int price, duration, startMin, step, cells;
  final DateTime startAt;
  final bool reviewed;

  factory Appointment.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) => Appointment(d.id, d.data()!);
  bool get active => status == 'pending' || status == 'confirmed';
  DateTime get endAt => startAt.add(Duration(minutes: duration));
  bool get isPast => !active || endAt.isBefore(DateTime.now());
  List<String> get lockIds => [for (var i = 0; i < cells; i++) lockId(staffId, date, startMin + i * step)];
}
