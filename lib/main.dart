import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'data/notifications.dart';
import 'screens/start.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(); // reads android/app/google-services.json
  // Offline cache: lists and profiles still open with a weak connection.
  FirebaseFirestore.instance.settings =
      const Settings(persistenceEnabled: true, cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED);
  await initializeDateFormatting();
  final settings = await SettingsController.load();
  await Notifs.i.init();
  FirebaseMessaging.onMessage.listen((m) {
    final n = m.notification;
    if (n != null) Notifs.i.show(n.title ?? '', n.body ?? '');
  });
  runApp(ChangeNotifierProvider.value(value: settings, child: const DourakApp()));
}

class DourakApp extends StatelessWidget {
  const DourakApp({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    return MaterialApp(
      key: ValueKey(s.lang), // rebuild everything when the language changes
      title: 'Dourak',
      debugShowCheckedModeBanner: false,
      locale: s.locale, // 'ar' => RTL, 'fr' => LTR
      supportedLocales: const [Locale('ar'), Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: s.themeMode,
      home: const Root(),
    );
  }
}
