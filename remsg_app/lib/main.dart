import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth.dart';
import 'config.dart';
import 'contacts.dart';
import 'messenger/backend.dart';
import 'messenger/controller.dart';
import 'messenger/messenger.dart';
import 'messenger/settings.dart';
import 'messenger/ui/device_gate.dart';
import 'notifications.dart';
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
  runApp(RemsgApp(store: ContactsStore()));
  final launch = Reminders.instance.launchPayload;
  if (launch != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationTap(launch));
}

void _onNotificationTap(String? payload) {
  if (payload != null && payload.startsWith('remsg:')) openChatFromAnywhere(payload.substring(6));
}

/// Самостоятельное приложение REMsg.
class RemsgApp extends StatelessWidget {
  const RemsgApp({super.key, required this.store, this.home});
  final ContactsStore store;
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
            Widget c = MsThemed(child: child ?? const SizedBox.shrink());
            if (MsController.hasInstance) {
              c = MsScope(controller: MsController.instance, child: MsBannerHost(child: c));
            }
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

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _sub;
  Session? _session;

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
        context.storeRead.clear();
        if (MsController.hasInstance) MsController.instance.stop();
      }
    });
    WidgetsBinding.instance.addObserver(this);
  }

  void _start() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.storeRead.load());
      Reminders.instance.requestPermission();
      // мессенджер запускается внутри DeviceGate — после подтверждения устройства (REMsg 1.2.0)
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Вернулись в приложение — переподключаем realtime, если связь пропадала.
    if (state == AppLifecycleState.resumed && _session != null && MsController.hasInstance && DeviceGate.trusted.value) {
      MsController.instance.onConnectivityRestored();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _session == null
          ? const WelcomeScreen(key: ValueKey('w'))
          : DeviceGate(key: ValueKey('gate-${_session!.user.id}'), userId: _session!.user.id, child: const MessengerEntry(key: ValueKey('m'))),
    );
  }
}
