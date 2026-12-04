import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'messenger/backend.dart';
import 'messenger/controller.dart';
import 'messenger/messenger.dart';
import 'messenger/settings.dart';
import 'notifications.dart';
import 'screens/home.dart';
import 'screens/welcome.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installMessengerErrorWidget();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await loadThemeMode();
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  await Reminders.instance.init();
  await MsSettings.instance.load();
  MsController.install(MsController(SupabaseBackend(Supabase.instance.client), systemNotifier: Reminders.instance.showMessage));
  Reminders.instance.onTap = _onNotificationTap;
  runApp(RememberApp(store: AppStore()));
  final launch = Reminders.instance.launchPayload;
  if (launch != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationTap(launch));
}

void _onNotificationTap(String? payload) {
  if (payload != null && payload.startsWith('remsg:')) openChatFromAnywhere(payload.substring(6));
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
          navigatorKey: rootNavigatorKey,
          builder: (context, child) {
            Widget c = OfflineBanner(child: child ?? const SizedBox.shrink());
            if (MsController.hasInstance)
              c = MsScope(
                controller: MsController.instance,
                child: MsBannerHost(child: c),
              );
            return c;
          },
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
      if (s.session == null && had) {
        context.storeRead.stop();
        if (MsController.hasInstance) MsController.instance.stop();
      }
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
      if (MsController.hasInstance && !store.demo) {
        // мессенджер стартует вместе с приложением, чтобы уведомления работали везде
        MsController.instance.start();
        var wasOnline = store.online;
        store.addListener(() {
          if (store.online && !wasOnline) MsController.instance.onConnectivityRestored();
          wasOnline = store.online;
        });
      }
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
