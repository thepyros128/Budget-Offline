import 'package:flutter/material.dart';

import '../store.dart';
import '../texts.dart';
import 'theme.dart';
import 'widgets.dart';

/// Gestion des revenus, des dépenses, et des noms des titres / lignes de total.
class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key, required this.store});
  final BudgetStore store;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: HText(t('k_title')),
          bottom: TabBar(tabs: [
            Tab(child: HText(t('k_incomes'))),
            Tab(child: HText(t('k_expenses'))),
            Tab(child: HText(t('k_labels'))),
          ]),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => TabBarView(children: [
            _KindList(store: store, kind: 'income'),
            _KindList(store: store, kind: 'expense'),
            _LabelsList(store: store),
          ]),
        ),
      ),
    );
  }
}

class _KindList extends StatelessWidget {
  const _KindList({required this.store, required this.kind});
  final BudgetStore store;
  final String kind;

  Future<void> _add(BuildContext context) async {
    final name = await askText(context, t('k_new'));
    if (name == null || !context.mounted) return;
    if (name.isEmpty) return info(context, t('k_empty'));
    if (store.nameExists(name)) return info(context, t('k_exists'));
    store.addCategory(name, kind);
  }

  Future<void> _action(BuildContext context, Category c, String action) async {
    switch (action) {
      case 'rename':
        final name = await askText(context, t('k_rename'), initial: c.name);
        if (name == null || name == c.name || !context.mounted) return;
        if (name.isEmpty) return info(context, t('k_empty'));
        if (store.nameExists(name, exceptId: c.id)) return info(context, t('k_exists'));
        store.renameCategory(c.id, name);
      case 'up':
        store.moveCategory(c.id, -1);
      case 'down':
        store.moveCategory(c.id, 1);
      case 'archive':
        store.setArchived(c.id, !c.archived);
      case 'delete':
        final word = await askText(context, t('k_delete'), message: t('k_delete_confirm', {'n': c.name}));
        if (word == null || !context.mounted) return;
        if (word != t('k_delete_word')) return info(context, t('k_delete_wrong'));
        store.deleteCategory(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = store.categories(kind: kind);
    final p = pal(context);
    return ReorderableListView.builder(
      padding: const EdgeInsets.all(12),
      buildDefaultDragHandles: false,
      header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Note(t('k_archive_info')),
        Note(t('k_drag_hint')),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
              onPressed: () => _add(context), icon: const Icon(Icons.add), label: HText(t('k_add'))),
        ),
        const SizedBox(height: 8),
      ]),
      itemCount: cats.length,
      // to = position d'insertion (avant suppression) : on la convertit en position finale
      onReorder: (from, to) => store.reorderCategory(kind, from, to > from ? to - 1 : to),
      itemBuilder: (context, i) {
        final c = cats[i];
        // appui long n'importe où sur la ligne (doigt ou souris) ; la poignée ⠿ glisse tout de suite
        return ReorderableDelayedDragStartListener(
          key: ValueKey(c.id),
          index: i,
          child: Card(
          child: ListTile(
            contentPadding: const EdgeInsets.only(left: 4, right: 4),
            leading: ReorderableDragStartListener(
              index: i,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(Icons.drag_indicator, color: p.muted),
              ),
            ),
            title: HText(c.name + (c.archived ? t('archived_suffix') : ''),
                style: c.archived ? TextStyle(color: p.muted) : null),
            onTap: () => _action(context, c, 'rename'),
            trailing: PopupMenuButton<String>(
              onSelected: (a) => _action(context, c, a),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'rename', child: HText(t('k_rename'))),
                PopupMenuItem(value: 'up', child: HText(t('k_up'))),
                PopupMenuItem(value: 'down', child: HText(t('k_down'))),
                PopupMenuItem(value: 'archive', child: HText(c.archived ? t('k_unarchive') : t('k_archive'))),
                PopupMenuItem(value: 'delete', child: HText(t('k_delete'), style: TextStyle(color: p.red))),
              ],
            ),
          ),
        ),
        );
      },
    );
  }
}

class _LabelsList extends StatelessWidget {
  const _LabelsList({required this.store});
  final BudgetStore store;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final key in labelKeys)
          Card(
            child: ListTile(
              title: HText(store.label(key)),
              subtitle: HText(t('k_label_hint', {'d': t(key)}), style: TextStyle(fontSize: 12, color: pal(context).muted)),
              trailing: const Icon(Icons.edit),
              onTap: () async {
                final v = await askText(context, t('k_rename'), initial: store.label(key));
                if (v != null) store.setLabel(key, v);
              },
            ),
          ),
      ],
    );
  }
}
