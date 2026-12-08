import 'format.dart';
import 'models.dart';

class Slot {
  const Slot(this.startMin, this.free);
  final int startMin;
  final bool free;
}

/// Pure function: all slots of [day] for a service of [durationMin].
/// [taken] = start minutes of slot cells already locked in Firestore (live stream).
/// A slot is free only if every cell it needs is untaken, it avoids breaks and
/// manual blocks, and (for today) it starts later than now + [leadMin].
List<Slot> buildSlots({
  required Shop shop,
  required DateTime day,
  required int durationMin,
  required Set<int> taken,
  DateTime? now,
  int leadMin = 20,
}) {
  final key = dateKey(day);
  final wd = shop.hours[day.weekday];
  if (wd == null || wd.closed || shop.daysOff.contains(key)) return const [];
  final n = now ?? DateTime.now();
  final isToday = dateKey(n) == key;
  final nowMin = n.hour * 60 + n.minute;
  final step = shop.slotStep;
  final cells = (durationMin / step).ceil();
  bool overlap(int a, int b, int c, int d) => a < d && c < b;

  final out = <Slot>[];
  for (var s = wd.open; s + durationMin <= wd.close; s += step) {
    var free = true;
    for (var i = 0; i < cells && free; i++) {
      if (taken.contains(s + i * step)) free = false;
    }
    if (free && shop.breaks.any((b) => overlap(s, s + durationMin, b.start, b.end))) free = false;
    if (free && shop.blocks.any((b) => b.date == key && overlap(s, s + durationMin, b.start, b.end))) free = false;
    if (free && isToday && s < nowMin + leadMin) free = false;
    out.add(Slot(s, free));
  }
  return out;
}
