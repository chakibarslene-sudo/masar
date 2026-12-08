import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../core/settings.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/db.dart';
import '../ui/widgets.dart';

/// Account block shared by the customer profile tab and the barber settings screen.
class AccountSection extends StatelessWidget {
  const AccountSection({super.key});

  Future<void> _photo(BuildContext c) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 70);
    if (x == null) return;
    try {
      final url = await Db.i.uploadImage(File(x.path), 'users/${Db.i.uid}/avatar.jpg');
      await Db.i.updateUser({'photoUrl': url});
    } catch (e) {
      if (c.mounted) toast(c, errText(c, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    return Live<DocumentSnapshot<Map<String, dynamic>>>(Db.i.userDoc(Db.i.uid), (c, d) {
      final m = d.data() ?? {};
      final photo = m['photoUrl'] as String?;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Box(
          child: Row(children: [
            GestureDetector(
              onTap: () => _photo(c),
              child: CircleAvatar(
                radius: 32,
                backgroundColor: C.green,
                backgroundImage: photo == null ? null : CachedNetworkImageProvider(photo),
                child: photo == null ? const Icon(Icons.add_a_photo_rounded, color: Colors.white) : null,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m['name'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(m['phone'] ?? '', textDirection: TextDirection.ltr),
              ]),
            ),
            IconButton(
              icon: const Icon(Icons.edit_rounded),
              onPressed: () async {
                final v = await promptFields(c, c.t('edit'), [c.t('your_name')], initial: [m['name'] ?? '']);
                if (v != null && v[0].isNotEmpty) await Db.i.updateUser({'name': v[0]});
              },
            ),
          ]),
        ),
        sectionTitle(c, c.t('language')),
        const LangPicker(),
        sectionTitle(c, c.t('theme')),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: ThemeMode.system, label: Text(c.t('system'))),
            ButtonSegment(value: ThemeMode.light, label: Text(c.t('light'))),
            ButtonSegment(value: ThemeMode.dark, label: Text(c.t('dark'))),
          ],
          selected: {s.themeMode},
          onSelectionChanged: (v) => s.setTheme(v.first),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: C.red),
          onPressed: () => FirebaseAuth.instance.signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: Text(c.t('logout')),
        ),
      ]);
    });
  }
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.t('profile'))),
        body: ListView(padding: const EdgeInsets.all(16), children: const [AccountSection()]),
      );
}
