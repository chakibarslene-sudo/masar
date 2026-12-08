import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/slots.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../ui/widgets.dart';

/// Barber -> service -> day -> live slots -> atomic booking. Also used to reschedule ([replacing]).
class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.shop, this.service, this.replacing});
  final Shop shop;
  final Service? service;
  final Appointment? replacing;
  @override
  State<BookingScreen> createState() => _BookingState();
}

class _BookingState extends State<BookingScreen> {
  late final Stream<List<Service>> _svcS = Db.i.services(widget.shop.id);
  late final Stream<List<Staff>> _staffS = Db.i.staff(widget.shop.id);
  late final DateTime _today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  late DateTime _day = _today;
  Service? _svc;
  Staff? _staff;
  int? _slot;
  bool _busy = false;
  Stream<Set<int>>? _taken;
  String? _takenKey;

  @override
  void initState() {
    super.initState();
    _svc = widget.service;
    // First open day of the shop (so we never start on a closed day).
    for (var i = 0; i < 30; i++) {
      final d = DateTime(_today.year, _today.month, _today.day + i);
      if (widget.shop.openOn(d)) {
        _day = d;
        break;
      }
    }
  }

  Stream<Set<int>> _takenStream() {
    final k = '${_staff!.id}|${dateKey(_day)}';
    if (k != _takenKey) {
      _takenKey = k;
      _taken = Db.i.takenCells(_staff!.id, dateKey(_day)); // realtime: updates when anyone books
    }
    return _taken!;
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    try {
      final id = await Db.i.book(
        shop: widget.shop, staff: _staff!, svc: _svc!, day: _day, startMin: _slot!, replacing: widget.replacing);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ConfirmationScreen(id)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e is SlotTakenException) _slot = null;
      });
      toast(context, errText(context, e));
    }
  }

  Widget _dateStrip() => SizedBox(
        height: 86,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: 30,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (c, i) {
            final d = DateTime(_today.year, _today.month, _today.day + i);
            final open = widget.shop.openOn(d);
            final sel = dateKey(d) == dateKey(_day);
            final fg = sel ? Colors.white : (open ? null : Theme.of(c).disabledColor);
            return GestureDetector(
              onTap: open ? () => setState(() { _day = d; _slot = null; }) : null,
              child: Container(
                width: 60,
                decoration: BoxDecoration(
                  color: sel ? C.green : Theme.of(c).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: sel ? C.green : Theme.of(c).dividerColor),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(fmtDate(d, c.lang, 'EEE'), style: TextStyle(fontSize: 12, color: fg)),
                  Text('${d.day}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: fg)),
                  Text(fmtDate(d, c.lang, 'MMM'), style: TextStyle(fontSize: 11, color: fg)),
                ]),
              ),
            );
          },
        ),
      );

  Widget _slots() {
    if (_svc == null || _staff == null) return Empty(context.t('pick_service'), icon: Icons.content_cut_rounded);
    return Live<Set<int>>(_takenStream(), (c, taken) {
      final slots = buildSlots(shop: widget.shop, day: _day, durationMin: _svc!.duration, taken: taken);
      if (_slot != null && slots.any((s) => s.startMin == _slot && !s.free)) {
        // Someone just booked the slot we had selected.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _slot = null);
          if (mounted) toast(context, context.t('slot_taken'));
        });
      }
      if (!slots.any((s) => s.free)) return Empty(c.t('no_slots'));
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in slots)
          ChoiceChip(
            label: Text(hhmm(s.startMin), textDirection: TextDirection.ltr),
            selected: _slot == s.startMin,
            onSelected: s.free ? (_) => setState(() => _slot = s.startMin) : null,
          ),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final ready = _svc != null && _staff != null && _slot != null && !_busy;
    return Scaffold(
      appBar: AppBar(title: Text(widget.shop.name)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (ready)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${_svc!.name} • ${fmtDate(_day, lang)} • ${hhmm(_slot!)} • ${dzd(_svc!.price, lang)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            FilledButton(
              onPressed: ready ? _confirm : null,
              child: _busy ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : Text(context.t('confirm_book')),
            ),
          ]),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.t('pick_service'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Live<List<Service>>(_svcS, (c, l) {
          if (l.isEmpty) return Empty(c.t('no_services'));
          _svc ??= widget.replacing == null ? (l.length == 1 ? l.first : null) : l.where((s) => s.id == widget.replacing!.serviceId).firstOrNull;
          if (_svc != null) _svc = l.where((s) => s.id == _svc!.id).firstOrNull ?? _svc;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in l)
              ChoiceChip(
                label: Text('${s.name} • ${dzd(s.price, lang)} • ${s.duration}${c.t('min')}'),
                selected: _svc?.id == s.id,
                onSelected: (_) => setState(() { _svc = s; _slot = null; }),
              ),
          ]);
        }),
        sectionTitle(context, context.t('choose_barber')),
        Live<List<Staff>>(_staffS, (c, l) {
          _staff ??= l.isEmpty ? null : (l.where((s) => s.id == widget.replacing?.staffId).firstOrNull ?? l.first);
          return Wrap(spacing: 8, children: [
            for (final s in l)
              ChoiceChip(
                avatar: const Icon(Icons.content_cut_rounded, size: 16),
                label: Text(s.name),
                selected: _staff?.id == s.id,
                onSelected: (_) => setState(() { _staff = s; _slot = null; }),
              ),
          ]);
        }),
        sectionTitle(context, context.t('choose_date')),
        _dateStrip(),
        sectionTitle(context, context.t('choose_time')),
        _slots(),
      ]),
    );
  }
}

class ConfirmationScreen extends StatelessWidget {
  const ConfirmationScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Live<Appointment?>(Db.i.appointment(id), (c, a) {
            if (a == null) return Empty(c.t('err_generic'));
            final ok = a.status == 'confirmed';
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Spacer(),
                Icon(ok ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, size: 88, color: ok ? C.green : const Color(0xFFB7791F)),
                const SizedBox(height: 16),
                Text(c.t(ok ? 'booked_ok' : 'booked_pending'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 24),
                Box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.shopName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('${a.serviceName} • ${a.staffName}'),
                    Text('${fmtDate(parseKey(a.date), c.lang, 'EEEE d MMMM')} • ${hhmm(a.startMin)}'),
                    Text(dzd(a.price, c.lang), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (ok) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [const Icon(Icons.notifications_active_rounded, size: 18), const SizedBox(width: 6), Text(c.t('reminder_note'))])),
                  ]),
                ),
                const Spacer(),
                FilledButton(onPressed: () => Navigator.popUntil(c, (r) => r.isFirst), child: Text(c.t('done'))),
              ]),
            );
          }),
        ),
      );
}
