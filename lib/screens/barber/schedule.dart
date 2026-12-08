import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../data/db.dart';
import '../../ui/widgets.dart';

/// Working hours, days off, breaks and unavailable periods.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<ScheduleScreen> createState() => _ScheduleState();
}

class _ScheduleState extends State<ScheduleScreen> {
  late final Map<int, WorkDay> _hours = {
    for (final e in widget.shop.hours.entries) e.key: WorkDay(closed: e.value.closed, open: e.value.open, close: e.value.close)
  };
  late final List<Range> _breaks = [...widget.shop.breaks];
  late final List<String> _off = [...widget.shop.daysOff];
  late final List<Block> _blocks = [...widget.shop.blocks];
  late int _step = widget.shop.slotStep;
  bool _busy = false;

  Future<void> _addBreak() async {
    final a = await pickMinutes(context, 13 * 60);
    if (a == null || !mounted) return;
    final b = await pickMinutes(context, a + 60);
    if (b == null || b <= a) return;
    setState(() => _breaks.add(Range(a, b)));
  }

  Future<DateTime?> _pickDate() => showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );

  Future<void> _addOff() async {
    final d = await _pickDate();
    if (d != null && !_off.contains(dateKey(d))) setState(() => _off..add(dateKey(d))..sort());
  }

  Future<void> _addBlock() async {
    final d = await _pickDate();
    if (d == null || !mounted) return;
    final a = await pickMinutes(context, 9 * 60);
    if (a == null || !mounted) return;
    final b = await pickMinutes(context, a + 60);
    if (b == null || b <= a) return;
    setState(() => _blocks.add(Block(dateKey(d), a, b)));
  }

  Future<void> _save() async {
    if (_hours.values.any((h) => !h.closed && h.open >= h.close)) return toast(context, context.t('invalid'));
    setState(() => _busy = true);
    try {
      await Db.i.updateShop({
        'hours': {for (final e in _hours.entries) '${e.key}': e.value.toMap()},
        'breaks': [for (final b in _breaks) b.toMap()],
        'daysOff': _off,
        'blocks': [for (final b in _blocks) b.toMap()],
        'slotStep': _step,
      });
      if (mounted) toast(context, context.t('saved'));
    } catch (e) {
      if (mounted) toast(context, errText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _timeBtn(int v, ValueChanged<int> onPick, bool enabled) => TextButton(
        onPressed: enabled ? () async { final m = await pickMinutes(context, v); if (m != null) onPick(m); } : null,
        child: Text(hhmm(v), textDirection: TextDirection.ltr),
      );

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('schedule'))),
      bottomNavigationBar: SafeArea(
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: FilledButton(onPressed: _busy ? null : _save, child: Text(context.t('save')))),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Text(context.t('slot_step'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [ButtonSegment(value: 30, label: Text('30')), ButtonSegment(value: 45, label: Text('45')), ButtonSegment(value: 60, label: Text('60'))],
          selected: {_step},
          emptySelectionAllowed: true,
          onSelectionChanged: (v) => setState(() => _step = v.isEmpty ? 30 : v.first),
        ),
        sectionTitle(context, context.t('hours')),
        for (final d in [6, 7, 1, 2, 3, 4, 5])
          Row(children: [
            Switch(value: !_hours[d]!.closed, onChanged: (v) => setState(() => _hours[d]!.closed = !v)),
            Expanded(child: Text(fmtDate(DateTime(2024, 1, d), lang, 'EEEE'))),
            if (_hours[d]!.closed)
              Text(context.t('closed'), style: TextStyle(color: Theme.of(context).hintColor))
            else ...[
              _timeBtn(_hours[d]!.open, (m) => setState(() => _hours[d]!.open = m), true),
              const Text('–'),
              _timeBtn(_hours[d]!.close, (m) => setState(() => _hours[d]!.close = m), true),
            ],
          ]),
        sectionTitle(context, context.t('breaks')),
        Wrap(spacing: 8, children: [
          for (final b in _breaks)
            InputChip(label: Text('${hhmm(b.start)} – ${hhmm(b.end)}', textDirection: TextDirection.ltr), onDeleted: () => setState(() => _breaks.remove(b))),
          ActionChip(avatar: const Icon(Icons.add), label: Text(context.t('add')), onPressed: _addBreak),
        ]),
        sectionTitle(context, context.t('days_off')),
        Wrap(spacing: 8, children: [
          for (final k in _off) InputChip(label: Text(fmtDate(parseKey(k), lang, 'd MMM yyyy')), onDeleted: () => setState(() => _off.remove(k))),
          ActionChip(avatar: const Icon(Icons.add), label: Text(context.t('add')), onPressed: _addOff),
        ]),
        sectionTitle(context, context.t('blocks')),
        Wrap(spacing: 8, children: [
          for (final b in _blocks)
            InputChip(label: Text('${fmtDate(parseKey(b.date), lang, 'd MMM')} ${hhmm(b.start)}–${hhmm(b.end)}'), onDeleted: () => setState(() => _blocks.remove(b))),
          ActionChip(avatar: const Icon(Icons.add), label: Text(context.t('add')), onPressed: _addBlock),
        ]),
      ]),
    );
  }
}
