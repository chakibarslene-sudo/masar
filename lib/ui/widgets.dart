import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/settings.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/db.dart';

void toast(BuildContext c, String msg) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));

String errText(BuildContext c, Object e) {
  if (e is SlotTakenException) return c.t('slot_taken');
  if (e is FirebaseException && ['unavailable', 'network-request-failed', 'deadline-exceeded'].contains(e.code)) {
    return c.t('err_network');
  }
  return c.t('err_generic');
}

Future<void> openUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openDirections(double lat, double lng) =>
    openUrl('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

InputDecoration deco(String label, {IconData? icon}) => InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.icon = Icons.event_busy});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Theme.of(context).hintColor),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
          ]),
        ),
      );
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.error, {super.key});
  final Object error;
  @override
  Widget build(BuildContext context) => Empty(errText(context, error), icon: Icons.wifi_off);
}

/// Stream wrapper with loading + error states. Serves Firestore's offline cache first.
class Live<T> extends StatelessWidget {
  const Live(this.stream, this.builder, {super.key});
  final Stream<T> stream;
  final Widget Function(BuildContext, T) builder;
  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
        stream: stream,
        builder: (c, s) {
          if (s.hasError) return ErrorBox(s.error!);
          if (!s.hasData) return const Loading();
          return builder(c, s.data as T);
        },
      );
}

class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant.withOpacity(.6)),
          ),
          child: child,
        ),
      ),
    );
  }
}

Widget sectionTitle(BuildContext c, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(text, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    );

/// Brand mark: a barber pole.
class PoleMark extends StatelessWidget {
  const PoleMark({super.key, this.size = 96, this.spin});
  final double size;
  final Animation<double>? spin; // 0..1 loop: stripes climb the pole
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size * .46, height: size, child: CustomPaint(painter: _Pole(spin)));
}

class _Pole extends CustomPainter {
  _Pole(this.spin) : super(repaint: spin);
  final Animation<double>? spin;
  @override
  void paint(Canvas c, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width / 2));
    c.save();
    c.clipRRect(r);
    c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final p = Paint()..color = C.red;
    final w = s.width * .5;
    final shift = (spin?.value ?? 0) * w * 2;
    for (double y = -s.width * 2 + shift; y < s.height + s.width; y += w * 2) {
      c.drawPath(
          Path()
            ..moveTo(0, y)
            ..lineTo(s.width, y - s.width)
            ..lineTo(s.width, y - s.width + w)
            ..lineTo(0, y + w)
            ..close(),
          p);
    }
    c.restore();
    c.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * .07
          ..color = Colors.white);
  }

  @override
  bool shouldRepaint(_) => false;
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final col = switch (status) {
      'confirmed' => const Color(0xFF1B8A5A),
      'pending' => const Color(0xFFB7791F),
      'completed' => const Color(0xFF2F6FB5),
      _ => C.red,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: col.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
      child: Text(context.t('st_$status'), style: TextStyle(color: col, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class LangPicker extends StatelessWidget {
  const LangPicker({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'darija', label: Text('دارجة')),
        ButtonSegment(value: 'ar', label: Text('العربية')),
        ButtonSegment(value: 'fr', label: Text('Français')),
      ],
      selected: {s.lang},
      onSelectionChanged: (v) => s.setLang(v.first),
    );
  }
}

class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.shop, this.km, required this.onTap});
  final Shop shop;
  final double? km;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final cs = Theme.of(context).colorScheme;
    return Box(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: SizedBox(
            height: 150,
            width: double.infinity,
            child: shop.photos.isEmpty
                ? Container(color: C.green, child: const Center(child: PoleMark(size: 72)))
                : CachedNetworkImage(
                    imageUrl: shop.photos.first,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(color: cs.surfaceContainerHighest),
                    errorWidget: (_, __, ___) => Container(color: C.green, child: const Center(child: PoleMark(size: 72))),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(shop.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text([shop.city, if (km != null) '${km!.toStringAsFixed(1)} km'].where((e) => e.isNotEmpty).join(' • '),
                style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.star_rounded, size: 18, color: Color(0xFFE0A100)),
              Text(' ${shop.ratingCount == 0 ? '—' : shop.rating.toStringAsFixed(1)}  (${shop.ratingCount})'),
              const Spacer(),
              Text('${context.t('from')} ${dzd(shop.minPrice, lang)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class ApptTile extends StatelessWidget {
  const ApptTile(this.a, {super.key, this.forShop = false, this.actions = const []});
  final Appointment a;
  final bool forShop; // true: barber view (shows customer); false: customer view (shows shop)
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: C.green.withOpacity(.1), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(hhmm(a.startMin), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(fmtDate(parseKey(a.date), lang, 'd MMM'), style: const TextStyle(fontSize: 11)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(forShop ? a.customerName : a.shopName, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${a.serviceName} • ${a.staffName} • ${dzd(a.price, lang)}',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
            ]),
          ),
          StatusChip(a.status),
        ]),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 4, children: actions),
        ],
      ]),
    );
  }
}

Future<bool> confirmDialog(BuildContext c, String msg) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(c.t('no'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(c.t('yes'))),
        ],
      ),
    ) ??
    false;

Future<List<String>?> promptFields(BuildContext c, String title, List<String> labels,
    {List<String>? initial, List<TextInputType>? kinds}) {
  final ctrls = [for (var i = 0; i < labels.length; i++) TextEditingController(text: initial?[i] ?? '')];
  return showDialog<List<String>>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(controller: ctrls[i], keyboardType: kinds?[i], decoration: deco(labels[i])),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(c.t('cancel'))),
        TextButton(onPressed: () => Navigator.pop(d, [for (final x in ctrls) x.text.trim()]), child: Text(c.t('save'))),
      ],
    ),
  );
}

Future<int?> pickMinutes(BuildContext c, int initial) async {
  final t = await showTimePicker(
    context: c,
    initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    builder: (ctx, child) =>
        MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}
