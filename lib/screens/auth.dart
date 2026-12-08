import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/db.dart';
import '../ui/widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthState();
}

class _AuthState extends State<AuthScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _verId, _err;
  int? _token;
  bool _busy = false, _codeStep = false;

  String _msg(FirebaseAuthException e) => switch (e.code) {
        'invalid-phone-number' => context.t('phone_invalid'),
        'network-request-failed' => context.t('err_network'),
        'too-many-requests' => context.t('err_many'),
        'invalid-verification-code' => context.t('err_code'),
        _ => context.t('err_generic'),
      };

  Future<void> _send() async {
    final e164 = toE164(_phone.text);
    if (e164 == null) return setState(() => _err = context.t('phone_invalid'));
    setState(() {
      _busy = true;
      _err = null;
    });
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: e164,
      timeout: const Duration(seconds: 60),
      forceResendingToken: _token,
      verificationCompleted: (cred) async {
        try {
          await FirebaseAuth.instance.signInWithCredential(cred); // SMS auto-retrieval
        } catch (_) {}
      },
      verificationFailed: (e) => setState(() {
        _busy = false;
        _err = _msg(e);
      }),
      codeSent: (id, token) => setState(() {
        _verId = id;
        _token = token;
        _busy = false;
        _codeStep = true;
      }),
      codeAutoRetrievalTimeout: (id) => _verId = id,
    );
  }

  Future<void> _verify() async {
    if (_verId == null) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await FirebaseAuth.instance
          .signInWithCredential(PhoneAuthProvider.credential(verificationId: _verId!, smsCode: _code.text.trim()));
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _err = _msg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(28), children: [
            const SizedBox(height: 8),
            const Align(alignment: AlignmentDirectional.centerStart, child: LangPicker()),
            const SizedBox(height: 40),
            const Center(child: PoleMark(size: 84)),
            const SizedBox(height: 16),
            Center(child: Text(context.t('tagline'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            const SizedBox(height: 36),
            if (!_codeStep)
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: deco(context.t('phone'), icon: Icons.phone_rounded).copyWith(prefixText: '+213  ', hintText: '0555 12 34 56'),
              )
            else ...[
              Text(context.t('code_sent'), style: TextStyle(color: Theme.of(context).hintColor)),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                maxLength: 6,
                style: const TextStyle(fontSize: 24, letterSpacing: 8),
                decoration: deco(context.t('code')),
              ),
            ],
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err!, style: const TextStyle(color: C.red))),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : (_codeStep ? _verify : _send),
              child: _busy
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(context.t(_codeStep ? 'verify' : 'send_code')),
            ),
            if (_codeStep) TextButton(onPressed: _busy ? null : _send, child: Text(context.t('retry'))),
          ]),
        ),
      );
}

class ProfileSetup extends StatefulWidget {
  const ProfileSetup({super.key});
  @override
  State<ProfileSetup> createState() => _ProfileSetupState();
}

class _ProfileSetupState extends State<ProfileSetup> {
  final _name = TextEditingController();
  String _role = 'customer';
  bool _busy = false;

  Future<void> _go() async {
    if (_name.text.trim().isEmpty) return toast(context, context.t('name_req'));
    setState(() => _busy = true);
    try {
      await Db.i.createUser(_name.text.trim(), _role, context.lang);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errText(context, e));
      }
    }
  }

  Widget _role_(String role, IconData icon) {
    final sel = _role == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _role = role),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: sel ? C.green : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: sel ? C.green : Theme.of(context).dividerColor, width: 1.5),
          ),
          child: Column(children: [
            Icon(icon, size: 34, color: sel ? Colors.white : null),
            const SizedBox(height: 8),
            Text(context.t(role), style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Colors.white : null)),
            const SizedBox(height: 4),
            Text(context.t('${role}_d'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: sel ? Colors.white70 : null)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(28), children: [
            const SizedBox(height: 40),
            TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: deco(context.t('your_name'), icon: Icons.person_rounded)),
            const SizedBox(height: 28),
            Text(context.t('i_am'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _role_('customer', Icons.person_search_rounded),
              const SizedBox(width: 12),
              _role_('barber', Icons.content_cut_rounded),
            ]),
            const SizedBox(height: 32),
            FilledButton(onPressed: _busy ? null : _go, child: Text(context.t('cont'))),
          ]),
        ),
      );
}
