// Первый запуск REMsg: «Давайте настроим всё для вас».
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart' show hexColor;
import '../backend.dart';
import '../settings.dart';
import '../theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'common.dart';
import 'media.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with TickerProviderStateMixin {
  int _step = 0; // 0 — выбор, 1 — свой профиль
  bool _fromAccount = true;
  bool _accepted = false;
  bool _busy = false;
  final _name = TextEditingController();
  final _bio = TextEditingController();
  String? _avatarUrl;
  String _color = '#3390EC';
  String _accent = MsSettings.instance.accent;
  bool _uploading = false;
  late final _float = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _float.dispose();
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  AccountBasics? get _r => context.msRead.account;

  Future<void> _finish() async {
    if (!_accepted) {
      context.msToast(tr('Примите условия использования REMsg', 'Please accept the REMsg terms'));
      return;
    }
    setState(() => _busy = true);
    try {
      final ms = context.msRead;
      await MsSettings.instance.update((s) => s.accent = _accent);
      await ms.completeOnboarding(
        fromAccount: _fromAccount,
        name: _name.text,
        avatarUrl: _avatarUrl,
        avatarColor: _color,
        bio: _bio.text.trim(),
        accent: _accent,
      );
    } catch (e) {
      if (mounted) context.msToast(errorText(e), icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAvatar() async {
    final ms = context.msRead;
    final jpeg = await pickAvatar(context);
    if (jpeg == null) return;
    setState(() => _uploading = true);
    try {
      final url = await ms.uploadImage(jpeg);
      setState(() => _avatarUrl = url);
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => _step = 0);
      },
      child: Scaffold(
        backgroundColor: p.groupedBg,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(.06, 0), end: Offset.zero).animate(a), child: child)),
            child: _step == 0 ? _choose(p) : _custom(p),
          ),
        ),
      ),
    );
  }

  Widget _choose(MsPalette p) {
    final r = _r;
    return ListView(key: const ValueKey('choose'), padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      Align(alignment: Alignment.centerRight, child: TextButton.icon(key: const ValueKey('remsg-onboarding-logout'), onPressed: () => Supabase.instance.client.auth.signOut(), icon: Icon(Icons.logout_rounded, color: p.muted, size: 18), label: Text(tr('Выйти', 'Sign out'), style: TextStyle(color: p.muted)))),
      SizedBox(height: 170, child: AnimatedBuilder(animation: _float, builder: (context, _) => CustomPaint(painter: _HeroPainter(_float.value, p.accent, p.dark), child: const SizedBox.expand()))),
      const SizedBox(height: 10),
      Text(tr('Давайте настроим всё для вас', "Let's set everything up for you"), textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: p.ink, height: 1.15)),
      const SizedBox(height: 10),
      Text(tr('REMsg — быстрый и простой мессенджер. Выберите, каким будет ваш профиль в чатах.', 'REMsg is a fast and simple messenger. Choose how your chat profile should look.'),
          textAlign: TextAlign.center, style: TextStyle(fontSize: 15.5, color: p.muted, height: 1.35)),
      const SizedBox(height: 22),
      _OptionCard(
        selected: _fromAccount,
        onTap: () => setState(() => _fromAccount = true),
        leading: MsAvatar(name: r?.displayName ?? '?', url: r?.avatarUrl, color: r?.avatarColor ?? '#5B6CF0', size: 52),
        title: tr('Данные аккаунта', 'Use account details'),
        subtitle: tr('Имя из регистрации: ${r?.displayName ?? ''}', 'Name from sign-up: ${r?.displayName ?? ''}'),
        badge: r?.verified == true,
      ),
      const SizedBox(height: 12),
      _OptionCard(
        selected: !_fromAccount,
        onTap: () => setState(() => _fromAccount = false),
        leading: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent, Color.lerp(p.accent, Colors.pinkAccent, .55)!])),
          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 26),
        ),
        title: tr('Создать уникальный профиль', 'Create a unique profile'),
        subtitle: tr('Отдельные имя, фото, описание и цвет — только для мессенджера', 'Separate name, photo, bio and color — just for the messenger'),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(Icons.alternate_email_rounded, color: p.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: tr('Ваш username: ', 'Your username: ')),
              TextSpan(text: '@${r?.nickname ?? ''}', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
              TextSpan(text: tr('\nОн задаётся при регистрации и не меняется.', '\nIt is set at sign-up and cannot be changed.')),
            ]), style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.35)),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      _Terms(accepted: _accepted, onChanged: (v) => setState(() => _accepted = v)),
      const SizedBox(height: 14),
      _BigButton(
        busy: _busy,
        label: _fromAccount ? tr('Начать общение', 'Start messaging') : tr('Продолжить', 'Continue'),
        onTap: () {
          if (_fromAccount) {
            _finish();
          } else {
            if (_name.text.isEmpty) _name.text = r?.displayName ?? '';
            setState(() => _step = 1);
          }
        },
      ),
    ]);
  }

  Widget _custom(MsPalette p) {
    final r = _r;
    final accent = hexColor(_accent);
    return ListView(key: const ValueKey('custom'), padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => setState(() => _step = 0), icon: Icon(Icons.arrow_back_rounded, color: p.ink))),
      Text(tr('Ваш профиль в REMsg', 'Your REMsg profile'), textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: p.ink)),
      const SizedBox(height: 18),
      // живое превью профиля
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 190,
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(accent, Colors.white, .15)!, Color.lerp(accent, Colors.black, .25)!])),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            GestureDetector(
              onTap: _pickAvatar,
              child: Stack(alignment: Alignment.center, children: [
                MsAvatar(name: _name.text.isEmpty ? '?' : _name.text, url: _avatarUrl, color: _color, size: 92),
                if (_uploading) const CircularProgressIndicator(color: Colors.white),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .2), blurRadius: 6)]),
                    child: Icon(Icons.photo_camera_rounded, size: 18, color: accent),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            NameLine(name: _name.text.isEmpty ? tr('Ваше имя', 'Your name') : _name.text, verified: r?.verified == true, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
            Text('@${r?.nickname ?? ''}', style: TextStyle(color: Colors.white.withValues(alpha: .8))),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      TextField(controller: _name, maxLength: 64, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: tr('Имя в мессенджере', 'Display name'), counterText: '')),
      const SizedBox(height: 12),
      TextField(controller: _bio, maxLength: 300, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('О себе', 'Bio'), hintText: tr('Пара слов о вас', 'A few words about you'))),
      const SizedBox(height: 6),
      Text(tr('Цвет аватара', 'Avatar color'), style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
      const SizedBox(height: 8),
      _ColorRow(value: _color, onChanged: (c) => setState(() => _color = c)),
      const SizedBox(height: 14),
      Text(tr('Цвет профиля и акцент', 'Profile color & accent'), style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
      const SizedBox(height: 8),
      _ColorRow(value: _accent, onChanged: (c) => setState(() => _accent = c)),
      const SizedBox(height: 22),
      _BigButton(busy: _busy, label: tr('Готово', 'Done'), onTap: _finish),
    ]);
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.selected, required this.onTap, required this.leading, required this.title, required this.subtitle, this.badge = false});
  final bool selected, badge;
  final VoidCallback onTap;
  final Widget leading;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? p.accent : Colors.transparent, width: 2),
        boxShadow: [if (selected) BoxShadow(color: p.accent.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  badge
                      ? NameLine(name: title, verified: true, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: p.ink))
                      : Text(title, maxLines: 2, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: p.ink, height: 1.2)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.3)),
                ]),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 24,
                height: 24,
                decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? p.accent : Colors.transparent, border: Border.all(color: selected ? p.accent : p.muted, width: 2)),
                child: selected ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Terms extends StatelessWidget {
  const _Terms({required this.accepted, required this.onChanged});
  final bool accepted;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(!accepted),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Checkbox(value: accepted, onChanged: (v) => onChanged(v == true)),
          Expanded(
            child: GestureDetector(
              onLongPress: () => showDialog<void>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(tr('Условия REMsg', 'REMsg terms')),
                  content: Text(tr(
                      'Вы отвечаете за то, что отправляете: без угроз, травли, спама и незаконного контента. Сообщения хранятся на сервере REMsg (Supabase) и доступны участникам чата. Сквозного шифрования в бета-версии нет — не отправляйте пароли и платёжные данные. Это тестовая функция: возможны ошибки.',
                      'You are responsible for what you send: no threats, harassment, spam or illegal content. Messages are stored on the REMsg server (Supabase) and visible to chat members. The beta has no end-to-end encryption — do not send passwords or payment data. This is a test feature.')),
                  actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
                ),
              ),
              child: Text(tr('Я принимаю условия REMsg (удерживайте, чтобы прочитать)', 'I accept the REMsg terms (long-press to read)'), style: TextStyle(fontSize: 13.5, color: p.muted)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap, this.busy = false});
  final String label;
  final VoidCallback onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 54,
      child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: p.accent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        onPressed: busy ? null : onTap,
        child: busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
            : Text(label, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final c in accentPresets)
          GestureDetector(
            onTap: () => onChanged(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: hexColor(c),
                shape: BoxShape.circle,
                border: Border.all(color: c == value ? context.pal.ink : Colors.transparent, width: 2.5),
              ),
              child: c == value ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
            ),
          ),
      ]);
}

/// Анимированная иллюстрация: облачка сообщений вокруг круга.
class _HeroPainter extends CustomPainter {
  _HeroPainter(this.t, this.accent, this.dark);
  final double t;
  final Color accent;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.height * .36;
    canvas.drawCircle(c, r * 1.55, Paint()..color = accent.withValues(alpha: .08));
    canvas.drawCircle(c, r * 1.2, Paint()..color = accent.withValues(alpha: .12));
    canvas.drawCircle(c, r, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(accent, Colors.white, .25)!, accent]).createShader(Rect.fromCircle(center: c, radius: r)));
    // самолётик Telegram-подобный
    final plane = Path()
      ..moveTo(c.dx - r * .5, c.dy + r * .02)
      ..lineTo(c.dx + r * .5, c.dy - r * .38)
      ..lineTo(c.dx + r * .22, c.dy + r * .45)
      ..lineTo(c.dx - r * .02, c.dy + r * .16)
      ..close();
    canvas.drawPath(plane, Paint()..color = Colors.white);
    canvas.drawPath(Path()..moveTo(c.dx - r * .02, c.dy + r * .16)..lineTo(c.dx + r * .5, c.dy - r * .38)..lineTo(c.dx + r * .05, c.dy + r * .38)..close(), Paint()..color = Colors.white.withValues(alpha: .75));
    final bubbles = [(-1.55, '💬'), (-.3, '❤️'), (.9, '🎉'), (2.2, '👍'), (3.2, '✨')];
    for (var i = 0; i < bubbles.length; i++) {
      final a = bubbles[i].$1 + math.sin((t + i / 5) * 2 * math.pi) * .08;
      final o = c + Offset(math.cos(a) * r * 1.75, math.sin(a) * r * 1.05 + math.sin((t * 2 + i) * math.pi) * 4);
      final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 40, height: 32), const Radius.circular(14));
      canvas.drawRRect(rr.shift(const Offset(0, 3)), Paint()..color = Colors.black.withValues(alpha: .06));
      canvas.drawRRect(rr, Paint()..color = dark ? const Color(0xFF232E3C) : Colors.white);
      final tp = TextPainter(text: TextSpan(text: bubbles[i].$2, style: const TextStyle(fontSize: 17)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _HeroPainter old) => old.t != t || old.accent != accent;
}
