import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palette: zellige green (Algerian tilework), barber-pole red, cool chalk.
class C {
  static const green = Color(0xFF0E5A45);
  static const mint = Color(0xFF63C7A5);
  static const red = Color(0xFFC8372D);
  static const chalk = Color(0xFFF3F5F2);
  static const ink = Color(0xFF14201B);
  static const night = Color(0xFF0C1310);
  static const nightCard = Color(0xFF16221D);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: C.green, brightness: b).copyWith(
    primary: dark ? C.mint : C.green,
    onPrimary: dark ? C.night : Colors.white,
    secondary: C.red,
    surface: dark ? C.nightCard : Colors.white,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? C.night : C.chalk,
    textTheme: GoogleFonts.cairoTextTheme(base.textTheme),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: dark ? Colors.white : C.ink,
      titleTextStyle: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.w800, color: dark ? Colors.white : C.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
  );
}
