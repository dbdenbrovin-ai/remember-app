import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'welcome.dart';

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
          setState(() => _error = 'Ник @$nick уже занят — придумайте другой');
          return;
        }
        final colors = RC.listColors;
        final res = await sb.auth.signUp(
          email: _email.text.trim(),
          password: _pass.text,
          data: {
            'nickname': nick,
            'display_name': _name.text.trim(),
            'avatar_color': colors[nick.hashCode.abs() % colors.length],
          },
        );
        if (res.session == null) {
          // Включено подтверждение e-mail в Supabase
          try {
            await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
          } catch (_) {
            if (!mounted) return;
            await showDialog(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Подтвердите почту ✉️'),
                content: Text('Мы отправили письмо на ${_email.text.trim()}. Откройте ссылку из письма, '
                    'затем вернитесь и нажмите «Войти».'),
                actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Понятно'))],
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
      setState(() => _error = _authError(e.message));
    } catch (e) {
      setState(() => _error = AppStore.humanError(e.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _authError(String m) {
    final l = m.toLowerCase();
    if (l.contains('invalid login')) return 'Неверная почта или пароль';
    if (l.contains('already registered') || l.contains('already been registered')) return 'Эта почта уже зарегистрирована — войдите';
    if (l.contains('email not confirmed')) return 'Почта не подтверждена — откройте ссылку из письма';
    if (l.contains('password')) return 'Пароль слишком простой (минимум 6 символов)';
    if (l.contains('rate limit')) return 'Слишком много попыток, подождите минуту';
    if (l.contains('invalid') && l.contains('email')) return 'Некорректный e-mail';
    return m;
  }

  Future<void> _forgot() async {
    final e = _email.text.trim();
    if (!e.contains('@')) {
      setState(() => _error = 'Введите e-mail, чтобы восстановить пароль');
      return;
    }
    try {
      await sb.auth.resetPasswordForEmail(e);
      if (mounted) context.toast('Письмо для сброса пароля отправлено на $e');
    } catch (err) {
      setState(() => _error = err.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final nickSuffix = _nickFree == null
        ? null
        : Icon(_nickFree! ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: _nickFree! ? const Color(0xFF34C77B) : RC.danger);
    return Scaffold(
      body: GradientScaffoldBody(
        child: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                Align(alignment: Alignment.centerLeft,
                    child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded))),
                const SizedBox(height: 8),
                const Center(child: AppLogo(size: 76)),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(register ? 'Создать аккаунт' : 'С возвращением!', key: ValueKey(register),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: context.ink)),
                ),
                const SizedBox(height: 6),
                Text(register ? 'Пара секунд — и можно планировать вместе' : 'Войдите, чтобы увидеть свои списки',
                    textAlign: TextAlign.center, style: TextStyle(color: context.muted, fontSize: 15)),
                const SizedBox(height: 26),
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  child: register
                      ? Column(children: [
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(hintText: 'Имя', prefixIcon: Icon(Icons.person_outline_rounded)),
                            validator: (v) => (v ?? '').trim().isEmpty ? 'Как вас зовут?' : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nick,
                            onChanged: _checkNick,
                            autocorrect: false,
                            decoration: InputDecoration(
                                hintText: 'Никнейм (для друзей)', prefixIcon: const Icon(Icons.alternate_email_rounded),
                                suffixIcon: nickSuffix,
                                helperText: 'Латиница, цифры, _ и . — по нему вас найдут друзья', helperMaxLines: 2),
                            validator: (v) => RegExp(r'^[A-Za-z0-9_.]{3,24}$').hasMatch((v ?? '').trim())
                                ? (_nickFree == false ? 'Этот ник занят' : null)
                                : '3–24 символа: латиница, цифры, _ и .',
                          ),
                          const SizedBox(height: 12),
                        ])
                      : const SizedBox(width: double.infinity),
                ),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: 'E-mail', prefixIcon: Icon(Icons.mail_outline_rounded)),
                  validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : 'Введите корректный e-mail',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pass,
                  obscureText: _hide,
                  decoration: InputDecoration(
                    hintText: 'Пароль',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                        onPressed: () => setState(() => _hide = !_hide),
                        icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
                  ),
                  validator: (v) => (v ?? '').length < 6 ? 'Минимум 6 символов' : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                if (!register)
                  Align(alignment: Alignment.centerRight,
                      child: TextButton(onPressed: _forgot, child: const Text('Забыли пароль?'))),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _error == null
                      ? const SizedBox(height: 16)
                      : Container(
                          margin: const EdgeInsets.only(top: 12, bottom: 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: RC.danger.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                          child: Row(children: [
                            const Icon(Icons.error_outline_rounded, color: RC.danger),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_error!, style: const TextStyle(color: RC.danger, fontWeight: FontWeight.w600))),
                          ]),
                        ),
                ),
                const SizedBox(height: 12),
                GradientButton(label: register ? 'Создать аккаунт' : 'Войти', loading: _busy, onPressed: _submit),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() {
                    register = !register;
                    _error = null;
                  }),
                  child: Text(register ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Создать',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
