import 'package:flutter_test/flutter_test.dart';
import 'package:dourak/core/models.dart';
import 'package:dourak/core/slots.dart';

void main() {
  final shop = Shop(id: 's', ownerId: 's', hours: {for (var i = 1; i <= 7; i++) i: WorkDay(open: 14 * 60, close: 16 * 60)});
  final day = DateTime(2030, 1, 7); // a Monday, far in the future

  test('a taken cell makes the slot unavailable, others stay free', () {
    final slots = buildSlots(shop: shop, day: day, durationMin: 30, taken: {14 * 60 + 30});
    expect(slots.map((s) => s.startMin), [840, 870, 900, 930]);
    expect(slots.firstWhere((s) => s.startMin == 870).free, false);
    expect(slots.where((s) => s.free).length, 3);
  });

  test('a 60 min service needs two consecutive free cells', () {
    final slots = buildSlots(shop: shop, day: day, durationMin: 60, taken: {900});
    expect(slots.firstWhere((s) => s.startMin == 840).free, true);
    expect(slots.firstWhere((s) => s.startMin == 870).free, false); // 14:30–15:30 overlaps taken 15:00
    expect(slots.firstWhere((s) => s.startMin == 900).free, false);
  });

  test('breaks and days off remove slots', () {
    shop.breaks = [const Range(870, 900)];
    expect(buildSlots(shop: shop, day: day, durationMin: 30, taken: {}).firstWhere((s) => s.startMin == 870).free, false);
    shop.daysOff = ['2030-01-07'];
    expect(buildSlots(shop: shop, day: day, durationMin: 30, taken: {}), isEmpty);
  });
}
