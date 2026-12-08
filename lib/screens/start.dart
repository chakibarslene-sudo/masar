import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/settings.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/db.dart';
import '../ui/widgets.dart';
import 'auth.dart';
import 'barber/barber_shell.dart';
import 'customer/customer_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashState();
}

class _SplashState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.green,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PoleMark(size: 120, spin: _c),
            const SizedBox(height: 22),
            const Text('دورك', style: TextStyle(color: Colors.white, fontSize: 46, fontWeight: FontWeight.w800)),
            const Text('Dourak', style: TextStyle(color: Colors.white70, fontSize: 16, letterSpacing: 3)),
            const SizedBox(height: 18),
            Text(context.t('tagline'), style: const TextStyle(color: Colors.white)),
          ]),
        ),
      );
}

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _pc = PageController();
  int _i = 0;
  static const _icons = [Icons.location_on_rounded, Icons.event_available_rounded, Icons.notifications_active_rounded];

  @override
  Widget build(BuildContext context) {
    final s = context.read<SettingsController>();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Expanded(child: LangPicker()),
              TextButton(onPressed: s.finishOnboarding, child: Text(context.t('skip'))),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: 3,
              onPageChanged: (v) => setState(() => _i = v),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 140,
                    height: 140,
                    decoration: const BoxDecoration(color: C.green, shape: BoxShape.circle),
                    child: Icon(_icons[i], size: 64, color: Colors.white),
                  ),
                  const SizedBox(height: 32),
                  Text(context.t('onb${i + 1}_t'),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text(context.t('onb${i + 1}_d'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.6)),
                ]),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < 3; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: k == _i ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(color: k == _i ? C.green : Colors.grey.shade400, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              onPressed: () => _i == 2
                  ? s.finishOnboarding()
                  : _pc.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
              child: Text(context.t(_i == 2 ? 'start' : 'next')),
            ),
          ),
        ]),
      ),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  static bool _splashShown = false; // survives the rebuild caused by a language change
  bool _splash = !_splashShown;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), () {
      _splashShown = true;
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_splash) return const SplashScreen();
    if (!context.watch<SettingsController>().onboarded) return const Onboarding();
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (c, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const SplashScreen();
        final u = snap.data;
        return u == null ? const AuthScreen() : Gate(key: ValueKey(u.uid), uid: u.uid);
      },
    );
  }
}

/// Routes a signed-in user by role.
class Gate extends StatefulWidget {
  const Gate({super.key, required this.uid});
  final String uid;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _s = Db.i.userDoc(widget.uid);
  bool _tokenSaved = false;

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _s,
        builder: (c, snap) {
          final d = snap.data;
          if (d == null) return const Scaffold(body: Loading());
          if (!d.exists) {
            // Offline on a fresh install: the cache is empty, do not mistake it for a new user.
            if (d.metadata.isFromCache) {
              return Scaffold(body: Stack(children: [const Loading(), Align(alignment: Alignment.bottomCenter, child: Padding(padding: const EdgeInsets.all(32), child: Text(context.t('offline_wait'), textAlign: TextAlign.center)))]));
            }
            return ProfileSetup();
          }
          if (!_tokenSaved) {
            _tokenSaved = true;
            Db.i.saveFcmToken();
          }
          final data = d.data()!;
          if (data['role'] == 'barber') {
            if (data['barberStatus'] != 'approved') {
              return const _BarberPendingScreen();
            }
            return const BarberShell();
          }
          return const CustomerShell();
        },
      );
}


class _BarberPendingScreen extends StatelessWidget {
  const _BarberPendingScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.hourglass_top_rounded, size: 64),
                  const SizedBox(height: 20),
                  const Text(
                    'طلبك قيد المراجعة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'تم إنشاء حساب الحلاق بنجاح. ستتمكن من استعمال التطبيق بعد موافقة الإدارة.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('تسجيل الخروج'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
