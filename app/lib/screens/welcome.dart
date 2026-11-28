import 'package:material_ui/material_ui.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'auth.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 112});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.26),
          boxShadow: [BoxShadow(color: RC.primary.withValues(alpha: 0.35), blurRadius: size * 0.3, offset: Offset(0, size * 0.1))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.26),
          child: Image.asset('assets/images/logo.png', width: size, height: size, fit: BoxFit.cover),
        ),
      );
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _fade(double start, Widget child) {
    final a = CurvedAnimation(parent: _c, curve: Interval(start, (start + 0.5).clamp(0, 1), curve: Curves.easeOutCubic));
    return AnimatedBuilder(
      animation: a,
      builder: (_, ch) => Opacity(opacity: a.value, child: Transform.translate(offset: Offset(0, 24 * (1 - a.value)), child: ch)),
      child: child,
    );
  }

  void _open(bool register) => Navigator.of(context).push(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, a, __) => AuthScreen(register: register),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
            opacity: a,
            child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
                    .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                child: child)),
      ));

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Scaffold(
      body: GradientScaffoldBody(
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _fade(0.35, ShaderMask(
              shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.center,
                  colors: [Colors.transparent, Colors.black]).createShader(r),
              blendMode: BlendMode.dstIn,
              child: Opacity(
                opacity: context.isDark ? 0.85 : 1,
                child: Image.asset('assets/images/welcome.webp', height: h * 0.36, width: double.infinity, fit: BoxFit.cover,
                    alignment: const Alignment(0, 0.4)),
              ),
            )),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(children: [
                SizedBox(height: h * 0.07),
                _fade(0, const AppLogo(size: 116)),
                const SizedBox(height: 26),
                _fade(0.1, Text(AppConfig.appName,
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: context.ink, letterSpacing: -0.5))),
                const SizedBox(height: 6),
                _fade(0.15, Text('Ваши задачи. Вместе.',
                    style: TextStyle(fontSize: 18, color: context.muted, fontWeight: FontWeight.w600))),
                SizedBox(height: h * 0.06),
                _fade(0.25, GradientButton(label: 'Создать аккаунт', onPressed: () => _open(true))),
                const SizedBox(height: 10),
                _fade(0.3, TextButton(
                  onPressed: () => _open(false),
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: const Text('Войти в аккаунт',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: RC.primary)),
                )),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
