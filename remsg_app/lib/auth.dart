// Вход и регистрация REMsg (общий Supabase-проект, только publishable-ключ).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'messenger/ui/common.dart' show tr;
import 'widgets/common.dart';

const _tgBlue = Color(0xFF3390EC);
const _avatarColors = ['#3390EC', '#5B6CF0', '#9B6CF0', '#F06C9B', '#F28C6C', '#F2B84B', '#4FAE4E', '#3EBFA6', '#4BA8F2', '#E86C6C'];

/// Экран приветствия, как в Telegram: логотип, название и кнопка «Начать общение».
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          child: Column(children: [
            const Spacer(flex: 3),
            const AppLogo(size: 128),
            const SizedBox(height: 28),
            Text(AppConfig.appName, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: cs.onSurface)),
            const SizedBox(height: 10),
            Text(tr('Быстрый и простой мессенджер.\nЧаты, группы и каналы — без лишнего.', 'A fast and simple messenger.\nChats, groups and channels — nothing extra.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.4, color: cs.onSurfaceVariant)),
            const Spacer(flex: 4),
            GradientButton(
              key: const ValueKey('welcome-start'),
              label: tr('Начать общение', 'Start Messaging'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AuthScreen(register: true))),
            ),
            const SizedBox(height: 10),
            TextButton(
              key: const ValueKey('welcome-login'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AuthScreen(register: false))),
              child: Text(tr('У меня уже есть аккаунт', 'I already have an account'), style: const TextStyle(fontWeight: FontWeight.w800, color: _tgBlue)),
            ),
          ]),
        ),
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register});
  final bool register;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool register = widget.register;
  final _name = TextEditingController();
  final _nick = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _hide = true;
  bool? _nickFree;
  Timer? _nickTimer;
  String? _error;

  SupabaseClient get sb => Supabase.instance.client;

  @override
  void dispose() {
    _nickTimer?.cancel();
    _name.dispose();
    _nick.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _checkNick(String v) {
    _nickTimer?.cancel();
    setState(() => _nickFree = null);
    if (!RegExp(r'^[A-Za-z0-9_.]{3,24}$').hasMatch(v)) return;
    _nickTimer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final r = await sb.rpc('nickname_available', params: {'p_nick': v});
        if (mounted && _nick.text == v) setState(() => _nickFree = r == true);
      } catch (_) {}
    });
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (register) {
        final nick = _nick.text.trim();
        final free = await sb.rpc('nickname_available', params: {'p_nick': nick});
        if (free != true) {
          setState(() => _error = tr('Username @$nick уже занят — придумайте другой', 'Username @$nick is taken — try another one'));
          return;
        }
        final res = await sb.auth.signUp(
          email: _email.text.trim(),
          password: _pass.text,
          data: {
            'nickname': nick,
            'display_name': _name.text.trim(),
            'avatar_color': _avatarColors[nick.hashCode.abs() % _avatarColors.length],
          },
        );
        if (res.session == null) {
          try {
            await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
          } catch (_) {
            if (!mounted) return;
            await showDialog<void>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(tr('Подтвердите почту ✉️', 'Confirm your email ✉️')),
                content: Text(tr('Мы отправили письмо на ${_email.text.trim()}. Откройте ссылку из письма, затем вернитесь и нажмите «Войти».',
                    'We sent an email to ${_email.text.trim()}. Open the link, then come back and tap "Log in".')),
                actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Понятно', 'OK')))],
              ),
            );
            setState(() => register = false);
            return;
          }
        }
      } else {
        await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
      }
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      setState(() => _error = authErrorText(e.message));
    } catch (e) {
      setState(() => _error = tr('Не удалось подключиться. Проверьте интернет.', 'Could not connect. Check your connection.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final e = _email.text.trim();
    if (!e.contains('@')) {
      setState(() => _error = tr('Введите e-mail, чтобы восстановить пароль', 'Enter your email to reset the password'));
      return;
    }
    try {
      await sb.auth.resetPasswordForEmail(e);
      if (mounted) context.toast(tr('Письмо для сброса пароля отправлено на $e', 'Password reset email sent to $e'));
    } catch (err) {
      setState(() => _error = err.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final nickSuffix = _nickFree == null
        ? null
        : Icon(_nickFree! ? Icons.check_circle_rounded : Icons.cancel_rounded, color: _nickFree! ? const Color(0xFF34C77B) : cs.error);
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            children: [
              const Center(child: AppLogo(size: 72)),
              const SizedBox(height: 18),
              Text(register ? tr('Создать аккаунт', 'Create account') : tr('Вход в REMsg', 'Log in to REMsg'),
                  key: ValueKey(register), textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: cs.onSurface)),
              const SizedBox(height: 6),
              Text(register ? tr('Пара секунд — и можно общаться', 'A few seconds and you can start chatting') : tr('Введите почту и пароль', 'Enter your email and password'),
                  textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15)),
              const SizedBox(height: 24),
              if (register) ...[
                TextFormField(
                  key: const ValueKey('auth-name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(hintText: tr('Имя', 'Name'), prefixIcon: const Icon(Icons.person_outline_rounded)),
                  validator: (v) => (v ?? '').trim().isEmpty ? tr('Как вас зовут?', 'What is your name?') : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('auth-nick'),
                  controller: _nick,
                  onChanged: _checkNick,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: 'Username',
                    prefixIcon: const Icon(Icons.alternate_email_rounded),
                    suffixIcon: nickSuffix,
                    helperText: tr('Латиница, цифры, _ и . — по нему вас найдут друзья', 'Latin letters, digits, _ and . — friends will find you by it'),
                    helperMaxLines: 2,
                  ),
                  validator: (v) => RegExp(r'^[A-Za-z0-9_.]{3,24}$').hasMatch((v ?? '').trim())
                      ? (_nickFree == false ? tr('Этот username занят', 'This username is taken') : null)
                      : tr('3–24 символа: латиница, цифры, _ и .', '3–24 characters: latin, digits, _ and .'),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                key: const ValueKey('auth-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(hintText: 'E-mail', prefixIcon: Icon(Icons.mail_outline_rounded)),
                validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : tr('Введите корректный e-mail', 'Enter a valid email'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('auth-pass'),
                controller: _pass,
                obscureText: _hide,
                decoration: InputDecoration(
                  hintText: tr('Пароль', 'Password'),
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
                ),
                validator: (v) => (v ?? '').length < 6 ? tr('Минимум 6 символов', 'At least 6 characters') : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (!register)
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _forgot, child: Text(tr('Забыли пароль?', 'Forgot password?')))),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 4),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Icon(Icons.error_outline_rounded, color: cs.error),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: TextStyle(color: cs.error, fontWeight: FontWeight.w600))),
                  ]),
                ),
              const SizedBox(height: 16),
              GradientButton(key: const ValueKey('auth-submit'), label: register ? tr('Создать аккаунт', 'Create account') : tr('Войти', 'Log in'), loading: _busy, onPressed: _submit),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() {
                  register = !register;
                  _error = null;
                }),
                child: Text(register ? tr('Уже есть аккаунт? Войти', 'Have an account? Log in') : tr('Нет аккаунта? Создать', 'No account? Sign up'),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: _tgBlue)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String authErrorText(String m) {
  final l = m.toLowerCase();
  if (l.contains('invalid login')) return tr('Неверная почта или пароль', 'Wrong email or password');
  if (l.contains('already registered') || l.contains('already been registered')) return tr('Эта почта уже зарегистрирована — войдите', 'This email is already registered — log in');
  if (l.contains('email not confirmed')) return tr('Почта не подтверждена — откройте ссылку из письма', 'Email not confirmed — open the link from the email');
  if (l.contains('password')) return tr('Пароль слишком простой (минимум 6 символов)', 'Password is too weak (min 6 characters)');
  if (l.contains('rate limit')) return tr('Слишком много попыток, подождите минуту', 'Too many attempts, wait a minute');
  if (l.contains('invalid') && l.contains('email')) return tr('Некорректный e-mail', 'Invalid email');
  return m;
}
