/// Import of the data from the old offline PC software (Python, budget.db)
/// on the first launch of the new offline PC version.
///
/// The old database is never modified or deleted: it stays as a backup
/// in %LOCALAPPDATA%\NihoulTaktziv.
library;

import 'dart:io';

import '../store.dart';
import '../texts.dart';
import 'sqlite_reader.dart';

/// Old database, if it exists.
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

/// Converts the contents of the old database into documents of the new application.
Map<String, Map<String, Doc>> convertLegacy(SqliteReader db) {
  final out = <String, Map<String, Doc>>{for (final c in collections) c: {}};

  // -------------------------------------------------------- categories
  final catId = <int, String>{};
  final used = <String>{};
  final cats = db.rows('categories');
  final hasKind = db.tables['categories']?.columns.contains('kind') ?? false;
  final defaultExp = <String, String>{
    for (var i = 0; i < defaultExpenses.length; i++) defaultExpenses[i]: 'def_exp_${(i + 1).toString().padLeft(2, '0')}'
  };
  // The first two original incomes (with a code) become def_inc_1 and def_inc_2.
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

  // Very old database (before the "income" categories): salaries are in the incomes table.
  if (!hasKind) {
    var i = 0;
    for (final (id, name) in const [('def_inc_1', 'משכורת 1'), ('def_inc_2', 'משכורת 2')]) {
      out['categories']![id] = {'name': name, 'kind': 'income', 'order': i++, 'archived': false, 'deleted': false};
    }
    // people in the order they appear (the first = the first salary)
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

  // -------------------------------------------------- purchases (מחשבון)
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

  // ------------------------------------------ amounts (excluding purchase details)
  for (final r in db.rows('expenses')) {
    final cid = catId[_int(r['category_id'])];
    final ym = _str(r['ym']);
    final a = _int(r['agorot']);
    if (cid == null || ym.isEmpty || a == null) continue;
    final id = '${ym}_$cid';
    if (withItems.contains(id)) continue; // the amount = sum of the purchases
    out['entries']![id] = {'ym': ym, 'categoryId': cid, 'agorot': a, 'deleted': false};
  }

  // ------------------------------------------------------------ tabs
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

  // ------------------------------------------------------------ stores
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

  // ------------------------------------------------- editable labels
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

/// Theme chosen in the old software ('light' / 'dark'), if there is one.
String? legacyTheme(SqliteReader db) {
  for (final m in db.rows('meta')) {
    if (m['key'] == 'setting:theme') {
      final v = _str(m['value']);
      return v == 'dark' ? 'dark' : (v == 'light' ? 'light' : null);
    }
  }
  return null;
}

/// To be called at startup of the offline PC version, before the first display.
/// Does nothing if it has already been done, or if the app already contains data.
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
