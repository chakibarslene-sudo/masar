import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../ui/widgets.dart';
import 'booking.dart';

class ShopDetailsScreen extends StatefulWidget {
  const ShopDetailsScreen({super.key, required this.shop, this.km});
  final Shop shop;
  final double? km;
  @override
  State<ShopDetailsScreen> createState() => _ShopDetailsState();
}

class _ShopDetailsState extends State<ShopDetailsScreen> {
  late final _svc = Db.i.services(widget.shop.id);
  late final _rev = Db.i.reviews(widget.shop.id);

  void _book([Service? s]) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => BookingScreen(shop: widget.shop, service: s)));

  Widget _hero(Shop s) => s.photos.isEmpty
      ? Container(color: C.green, child: const Center(child: PoleMark(size: 90)))
      : PageView(children: [
          for (final u in s.photos) CachedNetworkImage(imageUrl: u, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: C.green)),
        ]);

  @override
  Widget build(BuildContext context) {
    final s = widget.shop;
    final lang = context.lang;
    final today = s.hours[DateTime.now().weekday];
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: FilledButton(onPressed: _book, child: Text(context.t('book')))),
      ),
      body: CustomScrollView(slivers: [
        SliverAppBar(pinned: true, expandedHeight: 240, flexibleSpace: FlexibleSpaceBar(background: _hero(s))),
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Text(s.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.star_rounded, size: 20, color: Color(0xFFE0A100)),
                Text(' ${s.ratingCount == 0 ? '—' : s.rating.toStringAsFixed(1)} (${s.ratingCount})'),
                const SizedBox(width: 14),
                Flexible(child: Text([s.city, s.address, if (widget.km != null) '${widget.km!.toStringAsFixed(1)} km'].where((e) => e.isNotEmpty).join(' • '), style: TextStyle(color: Theme.of(context).hintColor))),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                if (s.lat != null && s.lng != null)
                  Expanded(child: OutlinedButton.icon(onPressed: () => openDirections(s.lat!, s.lng!), icon: const Icon(Icons.directions_rounded), label: Text(context.t('directions')))),
                if (s.lat != null && s.phone.isNotEmpty) const SizedBox(width: 10),
                if (s.phone.isNotEmpty)
                  Expanded(child: OutlinedButton.icon(onPressed: () => openUrl('tel:${s.phone}'), icon: const Icon(Icons.call_rounded), label: Text(context.t('call')))),
              ]),
              if (s.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(s.description, style: const TextStyle(height: 1.6))),
              sectionTitle(context, context.t('services')),
              Live<List<Service>>(_svc, (c, l) {
                if (l.isEmpty) return Empty(c.t('no_services'));
                return Column(children: [
                  for (final v in l)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Box(
                        onTap: () => _book(v),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(v.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${v.duration} ${c.t('min')}', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12.5)),
                          ])),
                          Text(dzd(v.price, lang), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                ]);
              }),
              sectionTitle(context, context.t('hours')),
              Box(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(today == null || today.closed ? context.t('closed') : '${context.t('today')}: ${hhmm(today.open)} – ${hhmm(today.close)}'),
                  children: [
                    for (final d in [6, 7, 1, 2, 3, 4, 5])
                      ListTile(
                        dense: true,
                        title: Text(fmtDate(DateTime(2024, 1, d), lang, 'EEEE')),
                        trailing: Text(s.hours[d]!.closed ? context.t('closed') : '${hhmm(s.hours[d]!.open)} – ${hhmm(s.hours[d]!.close)}'),
                      ),
                  ],
                ),
              ),
              if (s.lat != null && s.lng != null) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 170,
                    child: GoogleMap(
                      initialCameraPosition: CameraPosition(target: LatLng(s.lat!, s.lng!), zoom: 15),
                      markers: {Marker(markerId: MarkerId(s.id), position: LatLng(s.lat!, s.lng!))},
                      liteModeEnabled: true,
                      zoomControlsEnabled: false,
                      myLocationButtonEnabled: false,
                      onTap: (_) => openDirections(s.lat!, s.lng!),
                    ),
                  ),
                ),
              ],
              sectionTitle(context, context.t('reviews')),
              Live<List<Review>>(_rev, (c, l) {
                if (l.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(c.t('no_reviews'), style: TextStyle(color: Theme.of(c).hintColor)));
                return Column(children: [
                  for (final r in l)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Box(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                            for (var k = 0; k < r.rating; k++) const Icon(Icons.star_rounded, size: 16, color: Color(0xFFE0A100)),
                          ]),
                          if (r.comment.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.comment)),
                        ]),
                      ),
                    ),
                ]);
              }),
              const SizedBox(height: 12),
            ]),
          ),
        ),
      ]),
    );
  }
}
