import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'notifications.dart';
import 'screens/home.dart';
import 'screens/welcome.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await loadThemeMode();
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  await Reminders.instance.init();
  runApp(RememberApp(store: AppStore()));
}

class RememberApp extends StatelessWidget {
  const RememberApp({super.key, required this.store, this.home});
  final AppStore store;
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (context, mode, _) => MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: mode,
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => OfflineBanner(child: child ?? const SizedBox.shrink()),
          home: home ?? const AuthGate(),
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _sub;
  Session? _session;
  StreamSubscription<String>? _msgs;

  @override
  void initState() {
    super.initState();
    final auth = Supabase.instance.client.auth;
    _session = auth.currentSession;
    if (_session != null) _start();
    _sub = auth.onAuthStateChange.listen((s) {
      if (!mounted) return;
      final had = _session != null;
      setState(() => _session = s.session);
      if (s.session != null && !had) _start();
      if (s.session == null && had) context.storeRead.stop();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _msgs = context.storeRead.messages.listen((m) {
        if (mounted) context.toast(m);
      });
    });
  }

  void _start() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.storeRead;
      store.start();
      Reminders.instance.requestPermission();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _msgs?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _session == null ? const WelcomeScreen(key: ValueKey('w')) : const HomeShell(key: ValueKey('h')),
    );
  }
}
