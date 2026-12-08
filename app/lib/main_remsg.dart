import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'messenger/backend.dart';
import 'messenger/controller.dart';
import 'messenger/messenger.dart';
import 'messenger/settings.dart';
import 'messenger/ui/standalone_auth.dart';
import 'notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installMessengerErrorWidget();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  await Reminders.instance.init();
  await MsSettings.instance.load();
  MsController.install(MsController(SupabaseBackend(Supabase.instance.client), systemNotifier: Reminders.instance.showMessage));
  Reminders.instance.onTap = (payload) {
    if (payload != null && payload.startsWith('remsg:')) openChatFromAnywhere(payload.substring(6));
  };
  runApp(const RemsgStandaloneApp());
}
class RemsgStandaloneApp extends StatelessWidget {
  const RemsgStandaloneApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'REMsg',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3390EC), brightness: Brightness.dark), scaffoldBackgroundColor: const Color(0xFF0E1621), cardColor: const Color(0xFF17212B)),
    navigatorKey: rootNavigatorKey,
    builder: (context, child) => MsScope(controller: MsController.instance, child: MsBannerHost(child: child ?? const SizedBox.shrink())),
    home: const _StandaloneGate(),
  );
}
class _StandaloneGate extends StatefulWidget {
  const _StandaloneGate();
  @override State<_StandaloneGate> createState() => _StandaloneGateState();
}
class _StandaloneGateState extends State<_StandaloneGate> {
  StreamSubscription<AuthState>? sub;
  Session? session;
  @override void initState() {
    super.initState();
    final auth = Supabase.instance.client.auth;
    session = auth.currentSession;
    if (session != null) _startMessenger();
    sub = auth.onAuthStateChange.listen((event) {
      if (!mounted) return;
      final was = session != null;
      setState(() => session = event.session);
      if (event.session != null && !was) _startMessenger();
      if (event.session == null && was) unawaited(MsController.instance.stop());
    });
  }
  void _startMessenger() {
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(MsController.instance.start()); });
  }
  @override void dispose() { sub?.cancel(); super.dispose(); }
  @override Widget build(BuildContext context) => session == null ? const RemsgAuthScreen() : const MessengerEntry();
}
