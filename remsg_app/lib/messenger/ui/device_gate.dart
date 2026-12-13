// REMsg 1.2.0: подтверждение входа на новом устройстве.
// После пароля: код из чата с официальным ботом @remsg на другом устройстве,
// либо (если других устройств нет) — контрольный вопрос прямо на экране.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../device_identity.dart';
import '../backend.dart';
import '../controller.dart';
import '../theme.dart';
import 'common.dart';
import 'security_screens.dart' show securityQuestionSuggestions;

/// Выход: сеанс устройства отзывается на сервере (best effort), затем signOut.
Future<void> remsgSignOut() async {
  try {
    if (MsController.hasInstance) {
      final d = await DeviceIdentity.load();
      await MsController.instance.backend.revokeDeviceSession(d.id).timeout(const Duration(seconds: 4));
    }
  } catch (_) {}
  try {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith('remsg_trusted_')).toList()) {
      await p.remove(k);
    }
  } catch (_) {}
  DeviceGate.trusted.value = false;
  await Supabase.instance.client.auth.signOut();
}

enum _GateMode { checking, code, question, setup, offline }

class DeviceGate extends StatefulWidget {
  const DeviceGate({super.key, required this.userId, required this.child, this.backend, this.onSignOut});
  final String userId;
  final Widget child;

  /// Для тестов; по умолчанию — бэкенд установленного MsController.
  final MsBackend? backend;
  final Future<void> Function()? onSignOut;

  /// Устройство подтверждено — можно запускать мессенджер/переподключаться.
  static final trusted = ValueNotifier<bool>(false);

  @override
  State<DeviceGate> createState() => _DeviceGateState();
}

class _DeviceGateState extends State<DeviceGate> {
  _GateMode _mode = _GateMode.checking;
  DeviceLoginResult? _r;
  DeviceIdentity? _d;
  String? _error;
  bool _busy = false;
  int _resendIn = 0;
  Timer? _timer;
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _answer = TextEditingController();
  final _q = TextEditingController();
  final _a1 = TextEditingController();
  final _a2 = TextEditingController();

  MsBackend get _be => widget.backend ?? MsController.instance.backend;
  String get _flagKey => 'remsg_trusted_${widget.userId}';

  @override
  void initState() {
    super.initState();
    DeviceGate.trusted.value = false;
    for (final c in [_q, _a1, _a2, _answer]) {
      c.addListener(() => setState(() {}));
    }
    _check();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_code, _answer, _q, _a1, _a2]) {
      c.dispose();
    }
    _codeFocus.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn = (_resendIn - 1).clamp(0, 60));
      if (_resendIn == 0) t.cancel();
    });
  }

  Future<void> _trust() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_flagKey, true);
    } catch (_) {}
    if (!mounted) return;
    DeviceGate.trusted.value = true;
    setState(() => _mode = _GateMode.checking);
    setState(() => _r = const DeviceLoginResult());
  }

  Future<void> _check({bool resend = false}) async {
    setState(() {
      _error = null;
      if (!resend) _mode = _GateMode.checking;
    });
    try {
      final d = _d ??= await DeviceIdentity.load();
      final r = await _be.beginDeviceLogin(d.id, d.name, d.platform);
      if (!mounted) return;
      if (r.trusted) {
        await _trust();
        return;
      }
      _r = r;
      if (r.status == 'setup_security_question') {
        setState(() => _mode = _GateMode.setup);
      } else if (r.status == 'question_required') {
        // других устройств нет — код прийти некуда, спрашиваем контрольный вопрос на экране
        setState(() => _mode = _GateMode.question);
      } else {
        if (_mode != _GateMode.question) setState(() => _mode = _GateMode.code);
        _startTimer();
        if (resend) context.msToast(tr('Новый код отправлен в @remsg', 'A new code was sent to @remsg'), icon: Icons.sms_rounded);
      }
    } catch (e) {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (p.getBool(_flagKey) == true) {
        await _trust();
        return;
      }
      setState(() {
        _mode = _GateMode.offline;
        _error = errorText(e);
      });
    }
  }

  Future<void> _verifyCode() async {
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 5 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = _d!;
      final r = await _be.verifyLoginCode(d.id, code, d.name, d.platform);
      if (!mounted) return;
      if (r.ok) {
        HapticFeedback.lightImpact();
        await _trust();
        return;
      }
      HapticFeedback.heavyImpact();
      _code.clear();
      setState(
        () => _error = switch (r.error) {
          'code_expired' => tr('Код устарел — запросите новый', 'The code expired — request a new one'),
          'too_many_attempts' => tr('Слишком много попыток — запросите новый код', 'Too many attempts — request a new code'),
          _ => r.attemptsLeft != null ? tr('Неверный код. Осталось попыток: ${r.attemptsLeft}', 'Wrong code. Attempts left: ${r.attemptsLeft}') : tr('Неверный код', 'Wrong code'),
        },
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyAnswer() async {
    if (_answer.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = _d!;
      final r = await _be.verifySecurityQuestion(d.id, _answer.text.trim(), d.name, d.platform);
      if (!mounted) return;
      if (r.ok) {
        await _trust();
        return;
      }
      HapticFeedback.heavyImpact();
      setState(
        () => _error = switch (r.error) {
          'locked' => tr('Слишком много попыток. Попробуйте через 15 минут', 'Too many attempts. Try again in 15 minutes'),
          'no_security_question' => tr('Контрольный вопрос не задан — войдите по коду', 'No security question — use a code'),
          _ => r.attemptsLeft != null ? tr('Неверный ответ. Осталось попыток: ${r.attemptsLeft}', 'Wrong answer. Attempts left: ${r.attemptsLeft}') : tr('Неверный ответ', 'Wrong answer'),
        },
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _setupValid => _q.text.trim().length >= 3 && _a1.text.trim().length >= 2 && _a1.text.trim().toLowerCase() == _a2.text.trim().toLowerCase();

  Future<void> _saveSetup() async {
    if (!_setupValid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _be.setSecurityQuestion(_q.text.trim(), _a1.text.trim(), _d!.id);
      if (!mounted) return;
      if (!r.ok) {
        setState(() => _error = errorText(r.error ?? 'error'));
        return;
      }
      context.msToast(tr('Контрольный вопрос сохранён', 'Security question saved'), icon: Icons.verified_user_rounded);
      await _trust();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final f = widget.onSignOut;
    if (f != null) {
      await f();
    } else {
      await remsgSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (DeviceGate.trusted.value && _r != null && _r!.trusted) return widget.child;
    final p = context.pal;
    final Widget body = switch (_mode) {
      _GateMode.checking => Center(
        key: const ValueKey('gate-checking'),
        child: CircularProgressIndicator(color: p.accent),
      ),
      _GateMode.code => _codeView(p),
      _GateMode.question => _questionView(p),
      _GateMode.setup => _setupView(p),
      _GateMode.offline => _offlineView(p),
    };
    return Scaffold(
      backgroundColor: p.bg,
      resizeToAvoidBottomInset: true,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(p.bg, p.accent, p.dark ? .18 : .12)!, p.bg, Color.lerp(p.bg, const Color(0xFFAF52DE), p.dark ? .14 : .08)!]),
        ),
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (w, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(a),
                child: w,
              ),
            ),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _frame(MsPalette p, {required Key key, required IconData icon, required String title, required String text, required List<Widget> children}) => ListView(
    key: key,
    padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
    children: [
      Center(
        child: SlideFadeIn(
          child: GlassBox(circle: true, width: 104, height: 104, child: Icon(icon, size: 48, color: p.accent)),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        title,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: p.ink, height: 1.15),
      ),
      const SizedBox(height: 10),
      Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15.5, color: p.muted, height: 1.4),
      ),
      const SizedBox(height: 22),
      ...children,
      const SizedBox(height: 14),
      Center(
        child: TextButton(
          key: const ValueKey('gate-signout'),
          onPressed: _signOut,
          child: Text(
            tr('Выйти из аккаунта', 'Sign out'),
            style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    ],
  );

  Widget _errorLine(MsPalette p) => AnimatedSize(
    duration: const Duration(milliseconds: 200),
    child: _error == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              key: const ValueKey('gate-error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.danger, fontWeight: FontWeight.w700),
            ),
          ),
  );

  Widget _primary(MsPalette p, String label, VoidCallback? onTap, {Key? key}) => SizedBox(
    height: 52,
    child: FilledButton(
      key: key,
      style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder()),
      onPressed: _busy ? null : onTap,
      child: _busy ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: p.onAccent)) : Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
    ),
  );

  Widget _codeView(MsPalette p) {
    final digits = _code.text;
    return _frame(
      p,
      key: const ValueKey('gate-code'),
      icon: Icons.shield_rounded,
      title: tr('Введите код', 'Enter the code'),
      text: tr('Мы отправили 5-значный код в чат с официальным ботом @remsg на ваших других устройствах.', 'We sent a 5-digit code to the official @remsg bot chat on your other devices.'),
      children: [
        GestureDetector(
          onTap: () => _codeFocus.requestFocus(),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: 0,
                child: TextField(
                  key: const ValueKey('gate-code-field'),
                  controller: _code,
                  focusNode: _codeFocus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 5,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) {
                    setState(() => _error = null);
                    if (v.length == 5) _verifyCode();
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 5; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      width: 52,
                      height: 62,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      child: GlassBox(
                        radius: 18,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                            child: Text(
                              i < digits.length ? digits[i] : '',
                              key: ValueKey('$i-${i < digits.length ? digits[i] : ''}'),
                              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: _error != null ? p.danger : p.ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        _errorLine(p),
        const SizedBox(height: 18),
        _primary(p, tr('Войти', 'Sign in'), digits.length == 5 ? _verifyCode : null, key: const ValueKey('gate-code-submit')),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            key: const ValueKey('gate-resend'),
            onPressed: _resendIn > 0 || _busy ? null : () => _check(resend: true),
            child: Text(
              _resendIn > 0 ? tr('Отправить код снова через $_resendIn с', 'Resend in $_resendIn s') : tr('Отправить код снова', 'Resend code'),
              style: TextStyle(color: _resendIn > 0 ? p.muted : p.accent, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (_r?.hasSecurityQuestion == true)
          Center(
            child: TextButton(
              key: const ValueKey('gate-use-question'),
              onPressed: () => setState(() {
                _mode = _GateMode.question;
                _error = null;
              }),
              child: Text(
                tr('Нет доступа к устройствам? Войти по контрольному вопросу', 'No access to your devices? Use the security question'),
                textAlign: TextAlign.center,
                style: TextStyle(color: p.accent, fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }

  Widget _questionView(MsPalette p) => _frame(
    p,
    key: const ValueKey('gate-question'),
    icon: Icons.quiz_rounded,
    title: tr('Контрольный вопрос', 'Security question'),
    text: _r?.status == 'question_required' ? tr('Других активных устройств нет, поэтому код прийти некуда. Ответьте на контрольный вопрос — регистр букв не важен.', 'No other active devices to receive a code. Answer your security question.') : tr('Ответьте на вопрос, который вы задали раньше. Регистр букв не важен.', 'Answer the question you set earlier. Case does not matter.'),
    children: [
      GlassBox(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Text(
          _r?.securityQuestion ?? '—',
          key: const ValueKey('gate-question-text'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
        ),
      ),
      const SizedBox(height: 12),
      _field(p, _answer, tr('Ваш ответ', 'Your answer'), key: const ValueKey('gate-answer'), obscure: true, onSubmit: _verifyAnswer),
      _errorLine(p),
      const SizedBox(height: 18),
      _primary(p, tr('Войти', 'Sign in'), _answer.text.trim().isEmpty ? null : _verifyAnswer, key: const ValueKey('gate-answer-submit')),
      const SizedBox(height: 6),
      if (_r?.status != 'question_required')
        Center(
          child: TextButton(
            key: const ValueKey('gate-back-to-code'),
            onPressed: () => setState(() {
              _mode = _GateMode.code;
              _error = null;
            }),
            child: Text(
              tr('Ввести код из @remsg', 'Enter the code from @remsg'),
              style: TextStyle(color: p.accent, fontWeight: FontWeight.w700),
            ),
          ),
        ),
    ],
  );

  Widget _setupView(MsPalette p) => _frame(
    p,
    key: const ValueKey('gate-setup'),
    icon: Icons.verified_user_rounded,
    title: tr('Защитите вход', 'Protect your sign-in'),
    text: tr('У вас нет других активных устройств — задайте контрольный вопрос, чтобы позже можно было войти без кода', 'You have no other active devices — set a security question so you can sign in without a code later'),
    children: [
      _field(p, _q, tr('Вопрос', 'Question'), key: const ValueKey('gate-setup-question')),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final s in securityQuestionSuggestions)
            PressScale(
              scale: .94,
              onTap: () => _q.text = s,
              child: GlassBox(
                radius: 16,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Text(
                  s,
                  style: TextStyle(fontSize: 13, color: p.accent, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _field(p, _a1, tr('Ответ', 'Answer'), key: const ValueKey('gate-setup-answer'), obscure: true),
      const SizedBox(height: 10),
      _field(p, _a2, tr('Повторите ответ', 'Repeat answer'), key: const ValueKey('gate-setup-answer2'), obscure: true, onSubmit: _saveSetup),
      if (_a2.text.isNotEmpty && _a1.text.trim().toLowerCase() != _a2.text.trim().toLowerCase())
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            tr('Ответы не совпадают', 'Answers do not match'),
            textAlign: TextAlign.center,
            style: TextStyle(color: p.danger, fontSize: 13),
          ),
        ),
      _errorLine(p),
      const SizedBox(height: 18),
      _primary(p, tr('Сохранить и продолжить', 'Save and continue'), _setupValid ? _saveSetup : null, key: const ValueKey('gate-setup-save')),
    ],
  );

  Widget _offlineView(MsPalette p) => _frame(
    p,
    key: const ValueKey('gate-offline'),
    icon: Icons.cloud_off_rounded,
    title: tr('Нет соединения', 'No connection'),
    text: tr('Не удалось проверить устройство. Проверьте интернет и попробуйте ещё раз.', 'Could not verify this device. Check your connection and retry.'),
    children: [
      _errorLine(p),
      const SizedBox(height: 12),
      _primary(p, tr('Повторить', 'Retry'), _check, key: const ValueKey('gate-retry')),
    ],
  );

  Widget _field(MsPalette p, TextEditingController c, String hint, {Key? key, bool obscure = false, VoidCallback? onSubmit}) => GlassBox(
    radius: 20,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: TextField(
      key: key,
      controller: c,
      obscureText: obscure,
      maxLength: 120,
      onSubmitted: onSubmit == null ? null : (_) => onSubmit(),
      style: TextStyle(fontSize: 16.5, color: p.ink),
      decoration: InputDecoration(hintText: hint, counterText: '', filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 15)),
    ),
  );
}
