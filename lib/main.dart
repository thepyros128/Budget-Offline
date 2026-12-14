import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'auth.dart';
import 'config.dart';
import 'firestore.dart';
import 'legacy/legacy_import.dart';
import 'store.dart';
import 'sync.dart';
import 'texts.dart';
import 'ui/login_page.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final sep = Platform.pathSeparator;
  final store = BudgetStore(file: File('${dir.path}${sep}budget.json'));
  await store.load();
  // Offline PC: one-time import of the data from the old (Python) software.
  if (offlineBuild && Platform.isWindows) await importLegacyIfNeeded(store);
  final auth = AuthService(apiKey: firebaseApiKey, file: File('${dir.path}${sep}auth.json'));
  await auth.load();
  // PDF viewer (receipts / invoices attached to the rows of the tabs)
  pdfrxFlutterInitialize();
  runApp(NihoulApp(store: store, auth: auth, theme: ThemeController(store)));
}

class NihoulApp extends StatelessWidget {
  const NihoulApp({super.key, required this.store, required this.auth, required this.theme});
  final BudgetStore store;
  final AuthService auth;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: theme,
        builder: (context, mode, _) => _app(mode),
      );

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('he'),
      supportedLocales: const [Locale('he'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Left-to-right layout (texts and amounts aligned left);
      // each Hebrew text keeps its own reading order (see HText).
      builder: (context, child) => Directionality(textDirection: TextDirection.ltr, child: child!),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      home: Root(store: store, auth: auth, theme: theme),
    );
  }
}

/// Chooses the screen: sign-in, address confirmation, or budget.
class Root extends StatelessWidget {
  const Root({super.key, required this.store, required this.auth, required this.theme});
  final BudgetStore store;
  final AuthService auth;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (!syncConfigured) return Home(key: const ValueKey('local'), store: store, auth: null, theme: theme);
        if (!auth.signedIn) return LoginPage(auth: auth);
        if (!auth.emailVerified) return VerifyPage(auth: auth);
        return Home(key: ValueKey(auth.email), store: store, auth: auth, theme: theme);
      },
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.store, required this.auth, required this.theme});
  final BudgetStore store;
  final AuthService? auth;
  final ThemeController theme;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late final SyncEngine sync;

  @override
  void initState() {
    super.initState();
    final a = widget.auth;
    sync = SyncEngine(
      widget.store,
      a == null
          ? null
          : FirestoreRest(projectId: firebaseProjectId, budgetId: budgetId, token: a.idToken),
    );
    sync.start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sync.syncNow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sync.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Shell(store: widget.store, sync: sync, auth: widget.auth, theme: widget.theme);
}
