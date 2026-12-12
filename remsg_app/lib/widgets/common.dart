import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../contacts.dart';

// ------------------------------------------------------------ scope
class AppScope extends InheritedNotifier<ContactsStore> {
  const AppScope({super.key, required ContactsStore store, required super.child}) : super(notifier: store);
  static ContactsStore of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static ContactsStore read(BuildContext c) => c.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension StoreCtx on BuildContext {
  ContactsStore get store => AppScope.of(this);
  ContactsStore get storeRead => AppScope.read(this);
  void toast(String m) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontWeight: FontWeight.w600))));
  }
}

final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
Future<void> loadThemeMode() async {
  final p = await SharedPreferences.getInstance();
  themeMode.value = ThemeMode.values[p.getInt('themeMode') ?? 0];
}

Future<void> saveThemeMode(ThemeMode m) async {
  themeMode.value = m;
  final p = await SharedPreferences.getInstance();
  await p.setInt('themeMode', m.index);
}

// ------------------------------------------------------------ buttons
class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, required this.onPressed, this.loading = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  static const gradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF5B3CF5), Color(0xFF2149E0)]);

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.6,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: const Color(0xFF3F3FE8).withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 7))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                      Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Логотип REMsg (иконка приложения).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.26),
          boxShadow: [BoxShadow(color: const Color(0xFF3F3FE8).withValues(alpha: 0.35), blurRadius: size * 0.3, offset: Offset(0, size * 0.1))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.26),
          child: Image.asset('assets/images/logo.png', width: size, height: size, fit: BoxFit.cover),
        ),
      );
}
