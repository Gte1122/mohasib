import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'prefs.dart';
import 'ui.dart';
import 'widgets.dart';

/// The chosen way of locking: 'bio', 'pin', or empty when none was chosen yet.
/// Locks switched on before the choice existed keep using the fingerprint.
String get lockMethod {
  final m = Prefs.s('lockMethod');
  if (m.isNotEmpty) return m;
  return const ['lockBio', ..._oldLocks].any(Prefs.b) ? 'bio' : '';
}

const _oldLocks = ['lockProducts', 'lockAddParty', 'lockClients', 'lockEmployees', 'lockSuppliers', 'lockReports', 'lockSaleView', 'lockSaleDelete', 'lockBuyView', 'lockBuyDelete', 'lockSettings'];

/// The finer locks start as the broad lock that covered them before, once.
Future<void> migrateLocks() async {
  if (Prefs.b('locksV2')) return;
  const covered = {
    'lockAddParty': ['lockClients', 'lockSuppliers'],
    'lockClients': ['lockClientDelete', 'lockVoucherEdit'],
    'lockSuppliers': ['lockSupplierDelete', 'lockVoucherEdit'],
    'lockEmployees': ['lockEmployeeDelete', 'lockExpenseDelete'],
    'lockProducts': ['lockItemDelete'],
    'lockSaleDelete': ['lockSaleEdit'],
    'lockBuyDelete': ['lockBuyEdit'],
  };
  // read every old value first: «lockClients» is both a source and a target
  final on = [for (final e in covered.entries) if (Prefs.b(e.key)) ...e.value];
  for (final k in on) {
    await Prefs.setB(k, true);
  }
  await Prefs.setB('locksV2', true);
}

/// Asks for the lock code, or the fingerprint (or device PIN). A device with no
/// screen lock at all passes, otherwise the owner could never get back in.
Future<bool>? _asking;

Future<bool> unlock(BuildContext context) => _asking ??= _unlock(context).whenComplete(() => _asking = null);

Future<bool> _unlock(BuildContext context) async {
  final pin = Prefs.s('lockPin');
  if (lockMethod == 'pin' && pin.isNotEmpty) {
    final code = TextEditingController();
    if (!await navyDialog(context, 'أدخل رمز القفل', ok: 'متابعة', cancel: 'إلغاء', content: WField(c: code, hint: 'رمز القفل', number: true, center: true, autofocus: true))) return false;
    if (code.text.trim() == pin) return true;
    if (context.mounted) blockToast(context, 'رمز القفل غير صحيح');
    return false;
  }
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) {
      if (context.mounted) toast(context, 'لا يوجد قفل شاشة في الجهاز، القفل لن يعمل');
      return true;
    }
    return await auth.authenticate(localizedReason: 'أكد هويتك للمتابعة', options: const AuthenticationOptions(stickyAuth: false));
  } catch (_) {
    if (context.mounted) blockToast(context, 'خطأ أثناء استخدام البصمة');
    return false;
  }
}

/// True when [key] is not locked, or the user passed the check.
const _lockPerms = {
  'lockSaleView': 'عرض فواتير المبيعات',
  'lockBuyView': 'عرض فواتير المشتريات',
  'lockSaleDelete': 'حذف فاتورة مبيعات',
  'lockBuyDelete': 'حذف فاتورة مشتريات',
  'lockSettings': 'عرض الإعدادات',
  'lockReports': 'عرض التقارير',
  'lockEmployees': 'إضافة / تعديل الموظفين',
  'lockProducts': 'إضافة / تعديل الأصناف',
  'lockClients': 'إضافة / تعديل العملاء',
  'lockSuppliers': 'إضافة / تعديل الموردين',
};

/// Whether the employee assigned as current user has [perm]; anyone else has all.
bool can(String perm) => Prefs.i('currentEmp', 0) == 0 || Prefs.s('currentEmpPerms').split('|').contains(perm);

Future<bool> allowed(BuildContext context, String perm) async {
  if (can(perm)) return true;
  blockToast(context, 'لا تملك صلاحية: $perm');
  return false;
}

Future<bool> guard(BuildContext context, String key) async {
  await migrateLocks();
  if (!context.mounted) return false;
  final perm = _lockPerms[key];
  if (perm != null && !await allowed(context, perm)) return false;
  return !Prefs.b(key) || (context.mounted && await unlock(context));
}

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
