import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RemsgAuthScreen extends StatefulWidget {
  const RemsgAuthScreen({super.key});
  @override State<RemsgAuthScreen> createState() => _RemsgAuthScreenState();
}
class _RemsgAuthScreenState extends State<RemsgAuthScreen> {
  final email = TextEditingController(), password = TextEditingController();
  final name = TextEditingController(), nick = TextEditingController();
  bool register = false, busy = false, hide = true;
  String? error, info;

  Future<void> submit() async {
    if (busy) return;
    setState(() { busy = true; error = null; info = null; });
    final auth = Supabase.instance.client.auth;
    try {
      if (register) {
        final n = nick.text.trim().replaceFirst(RegExp(r'^@'), '');
        if (name.text.trim().isEmpty) throw Exception('Укажите имя');
        if (!RegExp(r'^[A-Za-z0-9_.]{3,24}$').hasMatch(n)) throw Exception('Ник: 3–24 символа, латиница, цифры, точка или подчёркивание');
        if (password.text.length < 8) throw Exception('Пароль должен содержать минимум 8 символов');
        final available = await Supabase.instance.client.rpc('nickname_available', params: {'p_nick': n});
        if (available != true) throw Exception('Ник @$n уже занят — выберите другой');
        final res = await auth.signUp(email: email.text.trim(), password: password.text,
          data: {'app_origin':'remsg','nickname':n,'display_name':name.text.trim(),'avatar_color':'#3390EC'});
        if (res.user?.identities?.isEmpty == true) {
          setState(() { register = false; info = 'Эта почта уже зарегистрирована. Войдите с прежним паролем — данные аккаунта сохранятся.'; });
        } else if (res.session == null) {
          setState(() { register = false; info = 'Подтвердите почту по ссылке из письма, затем войдите.'; });
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
      }
    } on AuthException catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override void dispose() { email.dispose(); password.dispose(); name.dispose(); nick.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480),
      child: Card(margin: const EdgeInsets.all(24), child: Padding(padding: const EdgeInsets.all(28),
        child: ListView(shrinkWrap: true, children: [
          const Icon(Icons.send_rounded, size: 54, color: Color(0xFF3390EC)),
          const SizedBox(height: 16),
          Text(register ? 'Создать аккаунт REMsg' : 'Войти в REMsg', textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(register ? 'Самостоятельный аккаунт мессенджера' : 'Войдите в REMsg или используйте аккаунт Remember!', textAlign: TextAlign.center),
          if (register) ...[
            const SizedBox(height: 20),
            TextField(controller: name, decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline), hintText: 'Имя')),
            const SizedBox(height: 12),
            TextField(controller: nick, autocorrect: false, decoration: const InputDecoration(prefixIcon: Icon(Icons.alternate_email), hintText: 'Уникальный ник')),
          ],
          const SizedBox(height: 12),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline), hintText: 'Электронная почта')),
          const SizedBox(height: 12),
          TextField(controller: password, obscureText: hide, onSubmitted: (_) => submit(), decoration: InputDecoration(prefixIcon: const Icon(Icons.lock_outline), hintText: 'Пароль', suffixIcon: IconButton(onPressed: () => setState(() => hide = !hide), icon: Icon(hide ? Icons.visibility : Icons.visibility_off)))),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
          if (info != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(info!, style: const TextStyle(color: Colors.green))),
          const SizedBox(height: 18),
          SizedBox(height: 48, child: FilledButton(onPressed: busy ? null : submit, child: busy ? const CircularProgressIndicator() : Text(register ? 'Зарегистрироваться' : 'Войти'))),
          TextButton(onPressed: busy ? null : () => setState(() { register = !register; error = null; info = null; }), child: Text(register ? 'Уже есть аккаунт? Войти' : 'Создать аккаунт')),
          const Text('Аккаунт Remember! доступен для входа с прежней почтой и паролем. Профиль можно перенести после входа.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
      )),
    )),
  );
}
