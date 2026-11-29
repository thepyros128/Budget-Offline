/// Reprise des données de l'ancien logiciel PC hors ligne (Python, budget.db)
/// au premier lancement de la nouvelle version PC hors ligne.
///
/// L'ancienne base n'est jamais modifiée ni supprimée : elle reste en sauvegarde
/// dans %LOCALAPPDATA%\NihoulTaktziv.
library;

import 'dart:io';

import '../store.dart';
import '../texts.dart';
import 'sqlite_reader.dart';

/// Ancienne base, si elle existe.
File? findLegacyDb() {
  final base = Platform.environment['LOCALAPPDATA'];
  if (base == null || base.isEmpty) return null;
  final sep = Platform.pathSeparator;
  for (final folder in const ['NihoulTaktziv']) {
    final f = File('$base$sep$folder${sep}budget.db');
    if (f.existsSync()) return f;
  }
  return null;
}

bool _isTrue(Object? v) => v == 1 || v == true || v == '1';
int? _int(Object? v) => v is int ? v : (v is double ? v.round() : (v is String ? int.tryParse(v) : null));
String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');

/// Convertit le contenu de l'ancienne base en documents de la nouvelle application.
Map<String, Map<String, Doc>> convertLegacy(SqliteReader db) {
  final out = <String, Map<String, Doc>>{for (final c in collections) c: {}};

  // -------------------------------------------------------- catégories
  final catId = <int, String>{};
  final used = <String>{};
  final cats = db.rows('categories');
  final hasKind = db.tables['categories']?.columns.contains('kind') ?? false;
  final defaultExp = <String, String>{
    for (var i = 0; i < defaultExpenses.length; i++) defaultExpenses[i]: 'def_exp_${(i + 1).toString().padLeft(2, '0')}'
  };
  // Les deux premiers revenus d'origine (avec un code) deviennent def_inc_1 et def_inc_2.
  final incomeSlots = <int, String>{};
  final codedIncomes = cats.where((c) => c['kind'] == 'income' && c['code'] != null).toList()
    ..sort((a, b) => (_int(a['sort_order']) ?? 0).compareTo(_int(b['sort_order']) ?? 0));
  for (var i = 0; i < codedIncomes.length && i < 2; i++) {
    incomeSlots[_int(codedIncomes[i]['id']) ?? -1] = 'def_inc_${i + 1}';
  }
  for (final c in cats) {
    final oldId = _int(c['id']);
    if (oldId == null) continue;
    final name = _str(c['name']);
    final kind = _str(c['kind']).isEmpty ? 'expense' : _str(c['kind']);
    final code = c['code'];
    String id;
    if (code == 'shopping' || (kind == 'expense' && code == null && name.trim() == 'קניות' && !used.contains('def_exp_05'))) {
      id = 'def_exp_05';
    } else if (incomeSlots.containsKey(oldId)) {
      id = incomeSlots[oldId]!;
    } else if (kind == 'expense' && defaultExp.containsKey(name) && defaultExp[name] != 'def_exp_05') {
      id = defaultExp[name]!;
    } else {
      id = 'old_cat_$oldId';
    }
    if (used.contains(id)) id = 'old_cat_$oldId';
    used.add(id);
    catId[oldId] = id;
    out['categories']![id] = {
      'name': name,
      'kind': kind == 'income' ? 'income' : 'expense',
      'order': _int(c['sort_order']) ?? 0,
      'archived': _isTrue(c['archived']),
      'deleted': false,
    };
  }

  // Très ancienne base (avant les catégories « revenu ») : salaires dans la table incomes.
  if (!hasKind) {
    var i = 0;
    for (final (id, name) in const [('def_inc_1', 'משכורת 1'), ('def_inc_2', 'משכורת 2')]) {
      out['categories']![id] = {'name': name, 'kind': 'income', 'order': i++, 'archived': false, 'deleted': false};
    }
    // personnes dans l'ordre où elles apparaissent (la première = le premier salaire)
    final persons = <String>[];
    for (final r in db.rows('incomes')) {
      final p = _str(r['person']);
      if (!persons.contains(p)) persons.add(p);
    }
    for (final r in db.rows('incomes')) {
      final ym = _str(r['ym']);
      final a = _int(r['agorot']);
      final k = persons.indexOf(_str(r['person']));
      final cid = k == 0 ? 'def_inc_1' : (k == 1 ? 'def_inc_2' : null);
      if (cid == null || a == null || ym.isEmpty) continue;
      out['entries']!['${ym}_$cid'] = {'ym': ym, 'categoryId': cid, 'agorot': a, 'deleted': false};
    }
  }

  // -------------------------------------------------- achats (מחשבון)
  final withItems = <String>{};
  for (final r in db.rows('expense_items')) {
    final cid = catId[_int(r['category_id'])];
    final ym = _str(r['ym']);
    final a = _int(r['agorot']);
    if (cid == null || ym.isEmpty || a == null) continue;
    withItems.add('${ym}_$cid');
    out['items']!['old_item_${r['id']}'] = {
      'ym': ym,
      'categoryId': cid,
      'day': _int(r['day']),
      'note': _str(r['note']),
      'agorot': a,
      'store': _str(r['store']).trim(),
      'deleted': false,
    };
  }

  // ------------------------------------------ montants (hors détail d'achats)
  for (final r in db.rows('expenses')) {
    final cid = catId[_int(r['category_id'])];
    final ym = _str(r['ym']);
    final a = _int(r['agorot']);
    if (cid == null || ym.isEmpty || a == null) continue;
    final id = '${ym}_$cid';
    if (withItems.contains(id)) continue; // le montant = somme des achats
    out['entries']![id] = {'ym': ym, 'categoryId': cid, 'agorot': a, 'deleted': false};
  }

  // ------------------------------------------------------------ onglets
  final tabId = <int, String>{};
  final tabKind = <String, String>{};
  for (final t in db.rows('tabs')) {
    final oldId = _int(t['id']);
    if (oldId == null) continue;
    final id = 'tab_old_$oldId';
    final kind = t['kind'] == 'savings' ? 'savings' : 'list';
    tabId[oldId] = id;
    tabKind[id] = kind;
    out['settings']![id] = {
      'type': 'tab',
      'name': _str(t['name']),
      'kind': kind,
      'order': _int(t['sort_order']) ?? 0,
      'start': _int(t['start_agorot']),
      'includeAvailable': _isTrue(t['include_available']),
      'deleted': false,
    };
  }
  for (final r in db.rows('tab_rows')) {
    final tid = tabId[_int(r['tab_id'])];
    final a = _int(r['agorot']);
    if (tid == null || a == null) continue;
    final ym = r['ym'];
    if (tabKind[tid] == 'savings' && ym is String && ym.isNotEmpty) {
      out['items']!['${tid}_$ym'] = {'tabId': tid, 'ym': ym, 'agorot': a, 'dir': 'in', 'deleted': false};
    } else {
      final day = r['day'];
      out['items']!['old_row_${r['id']}'] = {
        'tabId': tid,
        'date': day is String && day.isNotEmpty ? day : null,
        'note': _str(r['note']),
        'agorot': a,
        'dir': r['direction'] == 'in' ? 'in' : 'out',
        'deleted': false,
      };
    }
  }

  // ------------------------------------------------------------ magasins
  for (final s in db.rows('stores')) {
    final name = _str(s['name']).trim();
    if (name.isEmpty) continue;
    out['settings']!['store_old_${s['id']}'] = {
      'type': 'shop_store',
      'name': name,
      'order': _int(s['sort_order']) ?? 0,
      'deleted': false,
    };
  }

  // ------------------------------------------------- libellés modifiables
  final labels = <String, dynamic>{};
  for (final m in db.rows('meta')) {
    final k = _str(m['key']);
    if (!k.startsWith('setting:label:')) continue;
    final key = k.substring('setting:label:'.length);
    final v = _str(m['value']).trim();
    if (labelKeys.contains(key) && v.isNotEmpty && v != kTexts[key]) labels[key] = v;
  }
  if (labels.isNotEmpty) out['settings']!['labels'] = {...labels, 'deleted': false};

  return out;
}

/// Thème choisi dans l'ancien logiciel ('light' / 'dark'), s'il y en a un.
String? legacyTheme(SqliteReader db) {
  for (final m in db.rows('meta')) {
    if (m['key'] == 'setting:theme') {
      final v = _str(m['value']);
      return v == 'dark' ? 'dark' : (v == 'light' ? 'light' : null);
    }
  }
  return null;
}

/// À appeler au démarrage de la version PC hors ligne, avant l'affichage.
/// Ne fait rien si c'est déjà fait, ou si l'application contient déjà des données.
Future<bool> importLegacyIfNeeded(BudgetStore store, {File? source}) async {
  if (store.local['legacyImport'] != null) return false;
  if (store.hasCategories) {
    store.setLocal('legacyImport', 'skipped');
    return false;
  }
  final f = source ?? findLegacyDb();
  if (f == null) {
    store.setLocal('legacyImport', 'none');
    return false;
  }
  try {
    final db = SqliteReader(await f.readAsBytes());
    final data = convertLegacy(db);
    if (data['categories']!.isEmpty) {
      store.setLocal('legacyImport', 'empty');
      return false;
    }
    store.replaceAllLocal(data);
    final theme = legacyTheme(db);
    if (theme != null) store.local['theme'] = theme;
    store.setLocal('legacyImport', 'done ${DateTime.now().toIso8601String()}');
    await store.save();
    return true;
  } catch (e) {
    store.setLocal('legacyImport', 'error: $e');
    return false;
  }
}
