import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Language: 'darija' | 'ar' | 'fr'. Darija and Arabic both render RTL.
class SettingsController extends ChangeNotifier {
  SettingsController._(this._p)
      : lang = _p.getString('lang') ?? (PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'darija'),
        themeMode = ThemeMode.values[_p.getInt('theme') ?? 0],
        onboarded = _p.getBool('onboarded') ?? false;

  final SharedPreferences _p;
  String lang;
  ThemeMode themeMode;
  bool onboarded;

  static Future<SettingsController> load() async => SettingsController._(await SharedPreferences.getInstance());

  Locale get locale => lang == 'fr' ? const Locale('fr') : const Locale('ar');

  void setLang(String v) {
    lang = v;
    _p.setString('lang', v);
    notifyListeners();
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _p.setInt('theme', m.index);
    notifyListeners();
  }

  void finishOnboarding() {
    onboarded = true;
    _p.setBool('onboarded', true);
    notifyListeners();
  }
}
