import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/notifications.dart';
import '../../ui/widgets.dart';
import 'schedule.dart';
import 'shop_settings.dart';

class BarberShell extends StatefulWidget {
  const BarberShell({super.key});
  @override
  State<BarberShell> createState() => _BarberShellState();
}

class _BarberShellState extends State<BarberShell> {
  late final Stream<Shop?> _shop = Db.i.shop(Db.i.uid);
  StreamSubscription? _sub;
  Set<String>? _seen;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    final from = dateKey(t), to = dateKey(DateTime(t.year, t.month, t.day + 60));
    // Alert the barber when a new booking arrives while the app is running.
    _sub = Db.i.shopAppointments(from, to).listen((l) {
      final cur = {for (final a in l.where((a) => a.active)) a.id: a};
      if (_seen != null && mounted) {
        for (final e in cur.entries.where((e) => !_seen!.contains(e.key))) {
          Notifs.i.show(context.t('new_booking'), '${e.value.customerName} • ${hhmm(e.value.startMin)}');
        }
      }
      _seen = cur.keys.toSet();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Live<Shop?>(_shop, (c, shop) {
        if (shop == null) return const ShopSettingsScreen(shop: null); // first run: create the shop
        return Scaffold(
          body: IndexedStack(index: _i, children: [
            DashboardTab(shop: shop),
            const BarberApptsTab(),
            ScheduleScreen(shop: shop),
            ShopSettingsScreen(shop: shop),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: (v) => setState(() => _i = v),
            destinations: [
              NavigationDestination(icon: const Icon(Icons.dashboard_rounded), label: c.t('dashboard')),
              NavigationDestination(icon: const Icon(Icons.event_note_rounded), label: c.t('appts')),
              NavigationDestination(icon: const Icon(Icons.schedule_rounded), label: c.t('schedule')),
              NavigationDestination(icon: const Icon(Icons.storefront_rounded), label: c.t('settings')),
            ],
          ),
        );
      });
}

List<Widget> barberActions(BuildContext c, Appointment a) {
  Future<void> run(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (c.mounted) toast(c, errText(c, e));
    }
  }

  final small = FilledButton.styleFrom(minimumSize: const Size(90, 40));
  final call = IconButton(onPressed: () => openUrl('tel:${a.customerPhone}'), icon: const Icon(Icons.call_rounded));
  if (a.status == 'pending' && !a.isPast) {
    return [
      FilledButton(style: small, onPressed: () => run(() => Db.i.setStatus(a.id, 'confirmed')), child: Text(c.t('accept'))),
      TextButton(onPressed: () => run(() => Db.i.closeAppt(a, 'rejected')), child: Text(c.t('reject'))),
      call,
    ];
  }
  if (a.status == 'confirmed') {
    if (a.startAt.isBefore(DateTime.now())) {
      return [
        FilledButton(style: small, onPressed: () => run(() => Db.i.setStatus(a.id, 'completed')), child: Text(c.t('mark_done'))),
        TextButton(onPressed: () => run(() => Db.i.setStatus(a.id, 'no_show')), child: Text(c.t('mark_noshow'))),
      ];
    }
    return [
      TextButton(
        onPressed: () async {
          if (await confirmDialog(c, c.t('cancel_q'))) run(() => Db.i.closeAppt(a, 'cancelled'));
        },
        child: Text(c.t('cancel')),
      ),
      call,
    ];
  }
  return const [];
}

/// Daily / weekly / monthly schedule with live numbers.
class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key, required this.shop});
  final Shop shop;
  @override
  State<DashboardTab> createState() => _DashboardState();
}

class _DashboardState extends State<DashboardTab> {
  String _mode = 'day';
  late DateTime _anchor = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  Stream<List<Appointment>>? _s;
  String? _key;

  (DateTime, DateTime) _range() {
    final d = _anchor;
    switch (_mode) {
      case 'week': // Algerian week starts on Saturday
        final s = DateTime(d.year, d.month, d.day - (d.weekday + 1) % 7);
        return (s, DateTime(s.year, s.month, s.day + 6));
      case 'month':
        return (DateTime(d.year, d.month, 1), DateTime(d.year, d.month + 1, 0));
      default:
        return (d, d);
    }
  }

  void _shift(int dir) => setState(() {
        final d = _anchor;
        _anchor = switch (_mode) {
          'week' => DateTime(d.year, d.month, d.day + 7 * dir),
          'month' => DateTime(d.year, d.month + dir, 1),
          _ => DateTime(d.year, d.month, d.day + dir),
        };
      });

  Widget _stat(String label, String value) => Expanded(
        child: Box(
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final (from, to) = _range();
    final k = '$_mode${dateKey(from)}${dateKey(to)}';
    if (k != _key) {
      _key = k;
      _s = Db.i.shopAppointments(dateKey(from), dateKey(to));
    }
    final lang = context.lang;
    final label = _mode == 'day'
        ? fmtDate(from, lang, 'EEEE d MMMM')
        : _mode == 'month'
            ? fmtDate(from, lang, 'MMMM yyyy')
            : '${fmtDate(from, lang, 'd MMM')} – ${fmtDate(to, lang, 'd MMM')}';
    return Scaffold(
      appBar: AppBar(title: Text(widget.shop.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [for (final m in ['day', 'week', 'month']) ButtonSegment(value: m, label: Text(context.t(m)))],
          selected: {_mode},
          onSelectionChanged: (v) => setState(() => _mode = v.first),
        ),
        Row(children: [
          IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        Live<List<Appointment>>(_s!, (c, all) {
          final l = all.where((a) => a.status != 'cancelled' && a.status != 'rejected').toList();
          final revenue = l.where((a) => a.status == 'confirmed' || a.status == 'completed').fold<int>(0, (s, a) => s + a.price);
          final byDate = <String, List<Appointment>>{};
          for (final a in l) {
            byDate.putIfAbsent(a.date, () => []).add(a);
          }
          final keys = byDate.keys.toList()..sort();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _stat(c.t('bookings'), '${l.length}'),
              const SizedBox(width: 8),
              _stat(c.t('st_pending'), '${l.where((a) => a.status == 'pending').length}'),
              const SizedBox(width: 8),
              _stat(c.t('revenue'), dzd(revenue, lang)),
            ]),
            const SizedBox(height: 8),
            if (l.isEmpty) SizedBox(height: 220, child: Empty(c.t('no_appts'))),
            for (final key in keys) ...[
              if (_mode != 'day') sectionTitle(c, fmtDate(parseKey(key), lang, 'EEEE d MMMM')),
              for (final a in byDate[key]!)
                Padding(padding: const EdgeInsets.only(top: 10), child: ApptTile(a, forShop: true, actions: barberActions(c, a))),
            ],
          ]);
        }),
      ]),
    );
  }
}

/// Manage: new requests, confirmed bookings, and the customer list.
class BarberApptsTab extends StatefulWidget {
  const BarberApptsTab({super.key});
  @override
  State<BarberApptsTab> createState() => _BarberApptsState();
}

class _BarberApptsState extends State<BarberApptsTab> {
  late final Stream<List<Appointment>> _s = () {
    final t = DateTime.now();
    return Db.i.shopAppointments(dateKey(DateTime(t.year, t.month, t.day - 90)), dateKey(DateTime(t.year, t.month, t.day + 90)));
  }();

  Widget _tiles(BuildContext c, List<Appointment> l) => l.isEmpty
      ? Empty(c.t('no_appts'))
      : ListView(padding: const EdgeInsets.all(16), children: [
          for (final a in l) Padding(padding: const EdgeInsets.only(bottom: 12), child: ApptTile(a, forShop: true, actions: barberActions(c, a))),
        ]);

  Widget _customers(BuildContext c, List<Appointment> l) {
    final by = <String, List<Appointment>>{};
    for (final a in l.where((a) => a.status == 'confirmed' || a.status == 'completed' || a.status == 'no_show')) {
      by.putIfAbsent(a.customerId, () => []).add(a);
    }
    if (by.isEmpty) return Empty(c.t('no_appts'), icon: Icons.people_outline_rounded);
    final rows = by.values.toList()..sort((a, b) => b.length.compareTo(a.length));
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Box(
            child: Row(children: [
              CircleAvatar(backgroundColor: C.green, child: Text(r.first.customerName.isEmpty ? '?' : r.first.customerName[0], style: const TextStyle(color: Colors.white))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.first.customerName, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${r.length} ${c.t('visits')}', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12.5)),
                ]),
              ),
              IconButton(onPressed: () => openUrl('tel:${r.first.customerPhone}'), icon: const Icon(Icons.call_rounded)),
            ]),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(context.t('appts')),
            bottom: TabBar(tabs: [Tab(text: context.t('pending_req')), Tab(text: context.t('upcoming')), Tab(text: context.t('customers'))]),
          ),
          body: Live<List<Appointment>>(_s, (c, l) => TabBarView(children: [
                _tiles(c, l.where((a) => a.status == 'pending' && !a.isPast).toList()),
                _tiles(c, l.where((a) => a.status == 'confirmed').toList()),
                _customers(c, l),
              ])),
        ),
      );
}
