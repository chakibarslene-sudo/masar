import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../data/db.dart';
import '../../ui/widgets.dart';
import 'booking.dart';

class MyAppointmentsTab extends StatefulWidget {
  const MyAppointmentsTab({super.key});
  @override
  State<MyAppointmentsTab> createState() => _MyApptState();
}

class _MyApptState extends State<MyAppointmentsTab> {
  late final Stream<List<Appointment>> _s = Db.i.myAppointments();

  Future<void> _cancel(Appointment a) async {
    if (!await confirmDialog(context, context.t('cancel_q'))) return;
    try {
      await Db.i.closeAppt(a, 'cancelled');
    } catch (e) {
      if (mounted) toast(context, errText(context, e));
    }
  }

  Future<void> _reschedule(Appointment a) async {
    try {
      final shop = await Db.i.shop(a.shopId).first;
      if (shop == null || !mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => BookingScreen(shop: shop, replacing: a)));
    } catch (e) {
      if (mounted) toast(context, errText(context, e));
    }
  }

  Future<void> _rate(Appointment a) async {
    var stars = 5;
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(a.shopName),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => set(() => stars = i),
                  icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFE0A100), size: 32),
                ),
            ]),
            TextField(controller: note, maxLines: 3, decoration: deco(context.t('review_hint'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.t('cancel'))),
            TextButton(onPressed: () => Navigator.pop(d, true), child: Text(context.t('send'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await Db.i.addReview(a, stars, note.text.trim(), a.customerName);
    } catch (e) {
      if (mounted) toast(context, errText(context, e));
    }
  }

  Widget _list(List<Appointment> l, bool upcoming) {
    if (l.isEmpty) return Empty(context.t('no_appts'));
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final a in l)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ApptTile(a, actions: [
            if (upcoming) ...[
              OutlinedButton(onPressed: () => _reschedule(a), child: Text(context.t('reschedule'))),
              TextButton(onPressed: () => _cancel(a), child: Text(context.t('cancel'))),
            ],
            if (!upcoming && a.status == 'completed' && !a.reviewed)
              FilledButton.tonal(style: FilledButton.styleFrom(minimumSize: const Size(100, 40)), onPressed: () => _rate(a), child: Text(context.t('rate'))),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(context.t('appts')),
            bottom: TabBar(tabs: [Tab(text: context.t('upcoming')), Tab(text: context.t('past'))]),
          ),
          body: Live<List<Appointment>>(_s, (c, l) {
            final up = l.where((a) => !a.isPast).toList();
            final past = l.where((a) => a.isPast).toList().reversed.toList();
            return TabBarView(children: [_list(up, true), _list(past, false)]);
          }),
        ),
      );
}
