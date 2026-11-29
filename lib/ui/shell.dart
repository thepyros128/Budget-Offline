import 'package:flutter/material.dart';

import '../auth.dart';
import '../config.dart';
import '../store.dart';
import '../sync.dart';
import '../texts.dart';
import 'annual_page.dart';
import 'categories_page.dart';
import 'charts_page.dart';
import 'month_page.dart';
import 'tabs_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Thème choisi sur cet appareil (clair / sombre), retenu dans les préférences locales.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController(this.store) : super(store.local['theme'] == 'dark' ? ThemeMode.dark : ThemeMode.light);
  final BudgetStore store;

  void toggle() {
    value = value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    store.setLocal('theme', value == ThemeMode.dark ? 'dark' : 'light');
  }
}

/// Écran principal : barre du haut + quatre onglets en bas
/// (תצוגה חודשית, סיכום שנתי, גרפים, לשוניות).
class Shell extends StatefulWidget {
  const Shell({super.key, required this.store, required this.sync, this.auth, required this.theme});
  final BudgetStore store;
  final SyncEngine sync;
  final AuthService? auth;
  final ThemeController theme;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final sel = MonthSelection();
  int _index = 0;

  BudgetStore get store => widget.store;

  @override
  void dispose() {
    sel.dispose();
    super.dispose();
  }

  String _syncText() {
    final s = widget.sync;
    switch (s.state) {
      case SyncState.localOnly:
        return t('s_local');
      case SyncState.syncing:
        return t('s_syncing');
      case SyncState.offline:
        return t('s_offline');
      case SyncState.denied:
        return t('s_denied');
      case SyncState.error:
        return '${t('s_error')}: ${s.lastError ?? ''}';
      case SyncState.idle:
        if (s.hasPending) return t('s_pending');
        final last = s.lastSuccess;
        return last == null
            ? t('s_ok')
            : '${t('s_ok')} – ${t('s_last')}${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';
    }
  }

  Widget _syncIcon(Pal p) {
    final s = widget.sync;
    IconData icon;
    Color? color;
    switch (s.state) {
      case SyncState.localOnly:
        icon = Icons.phone_android;
      case SyncState.syncing:
        icon = Icons.sync;
      case SyncState.offline:
        icon = Icons.cloud_off;
        color = Colors.orange;
      case SyncState.denied:
      case SyncState.error:
        icon = Icons.error_outline;
        color = p.red;
      case SyncState.idle:
        icon = s.hasPending ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined;
    }
    return IconButton(
      icon: Icon(icon, color: color),
      tooltip: _syncText(),
      onPressed: () async {
        await widget.sync.syncNow();
        if (mounted) toast(context, _syncText());
      },
    );
  }

  Future<void> _menu(String key) async {
    FocusScope.of(context).unfocus();
    switch (key) {
      case 'categories':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => CategoriesPage(store: store)));
      case 'tabs':
        setState(() => _index = 3);
      case 'new_tab':
        final id = await newTabDialog(context, store);
        if (id != null && mounted) openTab(context, store, id);
      case 'logout':
        if (await confirm(context, '${t('m_logout')}?')) {
          widget.sync.stop();
          await widget.auth?.signOut();
        }
      case 'about':
        await info(context, offlineBuild ? t('about_offline') : '${t('about')}\n\n${widget.auth?.email ?? ''}',
            title: appName);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, widget.sync, widget.theme]),
      builder: (context, _) {
        final p = pal(context);
        final titles = [store.label('tab_month'), store.label('tab_annual'), store.label('tab_charts'), t('nav_tabs')];
        final dark = widget.theme.value == ThemeMode.dark;
        return Scaffold(
          appBar: AppBar(
            title: HText(_index == 0 ? appName : titles[_index]),
            actions: [
              if (!offlineBuild) _syncIcon(p),
              IconButton(
                tooltip: dark ? t('theme_light') : t('theme_dark'),
                icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: widget.theme.toggle,
              ),
              PopupMenuButton<String>(
                onSelected: _menu,
                itemBuilder: (c) => [
                  for (final (k, label) in [
                    ('categories', t('m_categories')),
                    ('tabs', t('m_tabs')),
                    ('new_tab', t('tab_new')),
                    if (widget.auth != null) ('logout', t('m_logout')),
                    ('about', t('m_about')),
                  ])
                    PopupMenuItem(value: k, child: HText(label)),
                ],
              ),
            ],
          ),
          // Sur un grand écran (PC), le contenu reste centré avec une largeur confortable.
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: IndexedStack(index: _index, children: [
                MonthView(store: store, sel: sel),
                AnnualView(store: store),
                ChartsView(store: store, sel: sel),
                TabsView(store: store),
              ]),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) {
              FocusScope.of(context).unfocus();
              setState(() => _index = i);
            },
            destinations: [
              NavigationDestination(
                  icon: const Icon(Icons.calendar_month_outlined),
                  selectedIcon: const Icon(Icons.calendar_month),
                  label: titles[0]),
              NavigationDestination(
                  icon: const Icon(Icons.summarize_outlined), selectedIcon: const Icon(Icons.summarize), label: titles[1]),
              NavigationDestination(
                  icon: const Icon(Icons.insert_chart_outlined),
                  selectedIcon: const Icon(Icons.insert_chart),
                  label: titles[2]),
              NavigationDestination(
                  icon: const Icon(Icons.folder_copy_outlined),
                  selectedIcon: const Icon(Icons.folder_copy),
                  label: titles[3]),
            ],
          ),
        );
      },
    );
  }
}
