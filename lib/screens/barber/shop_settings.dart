import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../ui/widgets.dart';
import '../profile.dart';

/// Shop profile, photos, services, barbers. With [shop] == null it creates the shop (first run).
class ShopSettingsScreen extends StatefulWidget {
  const ShopSettingsScreen({super.key, required this.shop});
  final Shop? shop;
  @override
  State<ShopSettingsScreen> createState() => _ShopSettingsState();
}

class _ShopSettingsState extends State<ShopSettingsScreen> {
  late final _name = TextEditingController(text: widget.shop?.name);
  late final _desc = TextEditingController(text: widget.shop?.description);
  late final _phone = TextEditingController(text: widget.shop?.phone);
  late final _addr = TextEditingController(text: widget.shop?.address);
  late final _city = TextEditingController(text: widget.shop?.city);
  late double? _lat = widget.shop?.lat, _lng = widget.shop?.lng;
  late bool _auto = widget.shop?.autoAccept ?? false;
  bool _busy = false;

  Future<void> _guard(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, errText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useLocation() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)));
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
      if (mounted) toast(context, context.t('location_set'));
    } catch (_) {
      if (mounted) toast(context, context.t('err_generic'));
    }
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return toast(context, context.t('name_req'));
    await _guard(() async {
      final me = await FirebaseFirestore.instance.collection('users').doc(Db.i.uid).get();
      await Db.i.createShop(
        Shop(id: Db.i.uid, ownerId: Db.i.uid, name: _name.text.trim(), phone: _phone.text.trim(), address: _addr.text.trim(), city: _city.text.trim(), lat: _lat, lng: _lng),
        me.data()?['name'] ?? _name.text.trim(),
      );
    });
  }

  Future<void> _save() => _guard(() async {
        await Db.i.updateShop({
          'name': _name.text.trim(),
          'description': _desc.text.trim(),
          'phone': _phone.text.trim(),
          'address': _addr.text.trim(),
          'city': _city.text.trim(),
          'lat': _lat,
          'lng': _lng,
          'autoAccept': _auto,
        });
        if (mounted) toast(context, context.t('saved'));
      });

  Future<void> _addPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 70); // small files for slow networks
    if (x == null) return;
    await _guard(() async {
      final url = await Db.i.uploadImage(File(x.path), 'shops/${Db.i.uid}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await Db.i.updateShop({'photos': FieldValue.arrayUnion([url])});
    });
  }

  Future<void> _removePhoto(String url) => _guard(() async {
        await Db.i.updateShop({'photos': FieldValue.arrayRemove([url])});
        await Db.i.deleteImage(url);
      });

  Future<void> _editService([Service? s]) async {
    final v = await promptFields(
      context,
      context.t('services'),
      [context.t('service_name'), context.t('price_dzd'), context.t('duration')],
      initial: s == null ? null : [s.name, '${s.price}', '${s.duration}'],
      kinds: const [TextInputType.text, TextInputType.number, TextInputType.number],
    );
    if (v == null) return;
    final price = int.tryParse(v[1]) ?? 0, dur = int.tryParse(v[2]) ?? 0;
    if (v[0].isEmpty || price <= 0 || dur < 15 || dur > 120) return toast(context, context.t('invalid'));
    await _guard(() => Db.i.saveService(Service(id: s?.id ?? '', name: v[0], price: price, duration: dur)));
  }

  Future<void> _addStaff() async {
    final v = await promptFields(context, context.t('barbers'), [context.t('barber_name')]);
    if (v == null || v[0].isEmpty) return;
    await _guard(() => Db.i.addStaff(v[0]));
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final lang = context.lang;
    final fields = <Widget>[
      TextField(controller: _name, decoration: deco(context.t('shop_name'), icon: Icons.storefront_rounded)),
      const SizedBox(height: 12),
      TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: deco(context.t('phone'), icon: Icons.phone_rounded)),
      const SizedBox(height: 12),
      TextField(controller: _city, decoration: deco(context.t('city'), icon: Icons.location_city_rounded)),
      const SizedBox(height: 12),
      TextField(controller: _addr, decoration: deco(context.t('address'), icon: Icons.signpost_rounded)),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _useLocation,
        icon: Icon(_lat == null ? Icons.my_location_rounded : Icons.check_circle_rounded),
        label: Text(context.t(_lat == null ? 'use_location' : 'location_set')),
      ),
    ];

    if (shop == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.t('create_shop'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ...fields,
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _create, child: Text(context.t('create_shop'))),
          const SizedBox(height: 24),
          const AccountSection(),
        ]),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.t('settings'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        if (!shop.isActive)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFB7791F).withOpacity(.15), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [const Icon(Icons.info_outline_rounded), const SizedBox(width: 10), Expanded(child: Text(context.t('needs_service')))]),
          ),
        ...fields,
        const SizedBox(height: 12),
        TextField(controller: _desc, maxLines: 3, decoration: deco(context.t('description'))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(context.t('auto_accept')), value: _auto, onChanged: (v) => setState(() => _auto = v)),
        FilledButton(onPressed: _busy ? null : _save, child: Text(context.t('save'))),
        sectionTitle(context, context.t('photos')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in shop.photos)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: CachedNetworkImage(imageUrl: u, width: 96, height: 96, fit: BoxFit.cover)),
              PositionedDirectional(top: 2, end: 2, child: GestureDetector(onTap: () => _removePhoto(u), child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)))),
            ]),
          if (shop.photos.length < 6)
            InkWell(
              onTap: _busy ? null : _addPhoto,
              child: Container(width: 96, height: 96, decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)), child: const Icon(Icons.add_a_photo_rounded)),
            ),
        ]),
        sectionTitle(context, context.t('services')),
        Live<List<Service>>(Db.i.services(Db.i.uid), (c, l) => Column(children: [
              for (final s in l)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Box(
                    onTap: () => _editService(s),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${dzd(s.price, lang)} • ${s.duration} ${c.t('min')}', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12.5)),
                      ])),
                      IconButton(icon: const Icon(Icons.delete_outline_rounded, color: C.red), onPressed: () async { if (await confirmDialog(c, c.t('delete'))) _guard(() => Db.i.deleteService(s.id)); }),
                    ]),
                  ),
                ),
              OutlinedButton.icon(onPressed: _editService, icon: const Icon(Icons.add), label: Text(c.t('add'))),
            ])),
        sectionTitle(context, context.t('barbers')),
        Live<List<Staff>>(Db.i.staff(Db.i.uid), (c, l) => Wrap(spacing: 8, children: [
              for (final s in l) InputChip(label: Text(s.name), onDeleted: l.length > 1 ? () => _guard(() => Db.i.deleteStaff(s.id)) : null),
              ActionChip(avatar: const Icon(Icons.add), label: Text(c.t('add')), onPressed: _addStaff),
            ])),
        const SizedBox(height: 28),
        const AccountSection(),
      ]),
    );
  }
}
