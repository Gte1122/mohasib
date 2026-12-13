import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'prefs.dart';
import 'widgets.dart';

/// Asks for the fingerprint (or the device PIN). A device with no screen lock
/// at all passes, otherwise the owner could never get back in.
Future<bool> unlock(BuildContext context) async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) {
      if (context.mounted) toast(context, 'لا يوجد قفل شاشة في الجهاز، القفل لن يعمل');
      return true;
    }
    return await auth.authenticate(localizedReason: 'أكد هويتك للمتابعة', options: const AuthenticationOptions(stickyAuth: true));
  } catch (_) {
    if (context.mounted) toast(context, 'تعذر التحقق من البصمة');
    return false;
  }
}

/// True when [key] is not locked, or the user passed the check.
Future<bool> guard(BuildContext context, String key) async => !Prefs.b(key) || await unlock(context);

/// Start screen while "دخول النظام بالبصمة" is on.
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool open = !Prefs.b('lockBio');

  @override
  void initState() {
    super.initState();
    if (!open) WidgetsBinding.instance.addPostFrameCallback((_) => ask());
  }

  Future<void> ask() async {
    final ok = await unlock(context);
    if (ok && mounted) setState(() => open = true);
  }

  @override
  Widget build(BuildContext context) => open
      ? widget.child
      : Scaffold(body: Center(child: IconButton(iconSize: 72, icon: const Icon(Icons.fingerprint), onPressed: ask)));
}
