import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/notifications.dart';
import '../../ui/widgets.dart';
import '../profile.dart';
import 'my_appointments.dart';
import 'shop_details.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});
  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _i = 0;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    // Keep local reminders (1 h before) in sync with confirmed appointments.
    _sub = Db.i.myAppointments().listen((l) => Notifs.i.syncReminders(
        l, context.t('reminder_title'), (a) => '${a.shopName} • ${hhmm(a.startMin)}'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _i, children: const [HomeTab(), MyAppointmentsTab(), ProfileTab()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.content_cut_rounded), label: context.t('home')),
            NavigationDestination(icon: const Icon(Icons.event_note_rounded), label: context.t('appts')),
            NavigationDestination(icon: const Icon(Icons.person_rounded), label: context.t('profile')),
          ],
        ),
      );
}

/// Home + shop list: next appointment, search, filters (location, price, rating, availability today).
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late final Stream<List<Shop>> _shops = Db.i.shops();
  late final Stream<List<Appointment>> _appts = Db.i.myAppointments();
  String _q = '', _sort = 'nearest';
  bool _openToday = false, _cheap = false;
  Position? _pos;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 8)));
      if (mounted) setState(() => _pos = pos);
    } catch (_) {}
  }

  double? _km(Shop s) => (_pos == null || s.lat == null || s.lng == null)
      ? null
      : Geolocator.distanceBetween(_pos!.latitude, _pos!.longitude, s.lat!, s.lng!) / 1000;

  List<Shop> _apply(List<Shop> all) {
    final q = _q.trim().toLowerCase();
    var l = all.where((s) => q.isEmpty || '${s.name} ${s.city} ${s.address}'.toLowerCase().contains(q)).toList();
    if (_openToday) l = l.where((s) => s.openOn(DateTime.now())).toList();
    if (_cheap) l = l.where((s) => s.minPrice <= 1000).toList();
    switch (_sort) {
      case 'top_rated':
        l.sort((a, b) => b.rating.compareTo(a.rating));
      case 'cheapest':
        l.sort((a, b) => a.minPrice.compareTo(b.minPrice));
      default:
        l.sort((a, b) => (_km(a) ?? 1e9).compareTo(_km(b) ?? 1e9));
    }
    return l;
  }

  Widget _next() => StreamBuilder<List<Appointment>>(
        stream: _appts,
        builder: (c, s) {
          final next = (s.data ?? []).where((a) => !a.isPast).toList();
          if (next.isEmpty) return const SizedBox.shrink();
          final a = next.first;
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.green, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.schedule_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.t('next_appt'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('${a.shopName} • ${fmtDate(parseKey(a.date), c.lang)} • ${hhmm(a.startMin)}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ]),
            ),
          );
        },
      );

  Widget _chips() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final k in ['nearest', 'top_rated', 'cheapest'])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(label: Text(context.t(k)), selected: _sort == k, onSelected: (_) => setState(() => _sort = k)),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilterChip(label: Text(context.t('open_today')), selected: _openToday, onSelected: (v) => setState(() => _openToday = v)),
          ),
          FilterChip(label: Text(context.t('under_1000')), selected: _cheap, onSelected: (v) => setState(() => _cheap = v)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Row(children: [const PoleMark(size: 28), const SizedBox(width: 10), Text(context.t('home'))]),
          actions: [IconButton(icon: const Icon(Icons.my_location_rounded), onPressed: _locate)],
        ),
        body: Live<List<Shop>>(_shops, (c, all) {
          final shops = _apply(all);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: deco(context.t('search_hint'), icon: Icons.search_rounded),
            ),
            const SizedBox(height: 10),
            _chips(),
            _next(),
            const SizedBox(height: 14),
            if (shops.isEmpty) SizedBox(height: 240, child: Empty(context.t('no_results'), icon: Icons.search_off_rounded)),
            for (final s in shops)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: ShopCard(
                  shop: s,
                  km: _km(s),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShopDetailsScreen(shop: s, km: _km(s)))),
                ),
              ),
          ]);
        }),
      );
}
