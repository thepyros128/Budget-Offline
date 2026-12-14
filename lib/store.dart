/// Budget data, kept on the device and synchronized.
///
/// All data is stored as "documents" grouped by collection:
///   categories/{id}   name, kind ('income'|'expense'), order, archived, deleted
///   entries/{ym_cat}  ym, categoryId, agorot (or null), deleted
///   items/{id}        ym, categoryId, day, note, agorot, deleted   (purchases of the מחשבון)
///   settings/labels   custom names of the titles and totals
///   settings/store_*  stores of the מחשבון (type='shop_store' : name, order, deleted) —
///                     list shared with the "קניות לבית" app
///   settings/tab_*    extra tabs: type='tab', name, kind ('savings'|'list'),
///                     order, start, includeAvailable, deleted
///   items/{id}        with tabId (instead of categoryId): rows of the tabs
///                     ('list': date, note, agorot, dir, imageId; 'savings': ym, agorot;
///                      id = '<tab>_<month>', one row per month)
///   settings/tabimg_* receipt / invoice attached to a list row, either a photo
///                     (type='tab_image', data = small JPEG in base64) or a PDF
///                     (type='tab_file', name, mime, size, parts = number of
///                     documents tabimg_*_p0.._pN with type='tab_part', data = a
///                     piece of the file in base64, so that each document stays
///                     under Firestore's 1 MB limit), deleted
/// (The tabs reuse the existing collections: nothing to change in the
///  Firestore rules.)
/// A deletion is a document marked deleted=true, so that the other
/// devices learn about it. Every local change is put in the "send
/// queue" (outbox) until the server has received it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'texts.dart';

const collections = ['categories', 'entries', 'items', 'settings'];

typedef Doc = Map<String, dynamic>;

String newId() {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final r = Random.secure();
  return List.generate(20, (_) => chars[r.nextInt(chars.length)]).join();
}

String ymKey(int year, int month) => '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

(int, int) addMonths(int year, int month, int delta) {
  final idx = year * 12 + (month - 1) + delta;
  return (idx ~/ 12, idx % 12 + 1);
}

class Category {
  final String id;
  final String name;
  final String kind;
  final int order;
  final bool archived;
  const Category(this.id, this.name, this.kind, this.order, this.archived);
  bool get isIncome => kind == 'income';
}

class Item {
  final String id;
  final String ym;
  final String categoryId;
  final int? day;
  final String note;
  final int agorot;
  /// Store (חנות); same "store" field as the "קניות לבית" app.
  final String store;
  /// Purchase sent by the "קניות לבית" app.
  final bool fromCourses;
  const Item(this.id, this.ym, this.categoryId, this.day, this.note, this.agorot,
      {this.store = '', this.fromCourses = false});

  /// Text to display: the shopping app appends "– store" at the end of the note,
  /// and since the store is displayed separately, we do not repeat it.
  String get displayNote {
    if (store.isNotEmpty && note.endsWith(' – $store')) return note.substring(0, note.length - store.length - 3);
    return note;
  }
}

int ymIndex(int year, int month) => year * 12 + month - 1;

(int, int) ymParse(String ym) => (int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)));

/// "15/03/2027", "15.3.27", "15/3" -> '2027-03-15'; empty -> null; otherwise FormatException.
String? parseDate(String text, {int? defaultYear}) {
  final s = text.trim();
  if (s.isEmpty) return null;
  final parts = s.split(RegExp(r'[./-]')).where((p) => p.isNotEmpty).toList();
  if (parts.length < 2 || parts.length > 3 || parts.any((p) => int.tryParse(p) == null)) {
    throw FormatException(s);
  }
  final d = int.parse(parts[0]), m = int.parse(parts[1]);
  var y = parts.length == 3 ? int.parse(parts[2]) : (defaultYear ?? DateTime.now().year);
  if (y < 100) y += 2000;
  final dt = DateTime(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d || m < 1 || m > 12) throw FormatException(s);
  return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

String showDate(String? iso) {
  if (iso == null || iso.length < 10) return '';
  return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
}

class TabInfo {
  final String id;
  final String name;
  final String kind;
  final int order;
  final int? start;
  final bool includeAvailable;
  const TabInfo(this.id, this.name, this.kind, this.order, this.start, this.includeAvailable);
  bool get isSavings => kind == 'savings';
}

class TabRow {
  final String id;
  final String? date;
  final String note;
  final int agorot;
  final bool isIn;
  /// Photo of the receipt / invoice (settings/tabimg_*), or null.
  final String? imageId;
  const TabRow(this.id, this.date, this.note, this.agorot, this.isIn, [this.imageId]);
}

class SavingsRow {
  final int year;
  final int month;
  final int available;
  final int? saved;
  final int total;
  final int cumulative;
  const SavingsRow(this.year, this.month, this.available, this.saved, this.total, this.cumulative);
  String get ym => ymKey(year, month);
}

class SavingsTotals {
  final int start;
  final int available;
  final int saved;
  final int total;
  final int cumulative;
  const SavingsTotals(this.start, this.available, this.saved, this.total, this.cumulative);
}

class ListSummary {
  final int start;
  final int inn;
  final int out;
  const ListSummary(this.start, this.inn, this.out);
  int get balance => start + inn - out;
}

class MonthTotals {
  final int income;
  final int expenses;
  const MonthTotals(this.income, this.expenses);
  int get available => income - expenses;
}

class BudgetStore extends ChangeNotifier {
  BudgetStore({this.file});

  /// Local backup file (null = in memory, for tests).
  final File? file;

  final Map<String, Map<String, Doc>> docs = {for (final c in collections) c: {}};
  /// Local writes not yet confirmed by the server: "collection/id" -> document.
  final Map<String, Doc> outbox = {};
  /// Last server modification date seen, per collection (ISO 8601).
  final Map<String, String> cursors = {};
  bool initialSyncDone = false;

  /// Preferences specific to this device (never synchronized): theme, etc.
  final Map<String, dynamic> local = {};

  /// Called after every local change (sync uses it).
  VoidCallback? onLocalWrite;

  // ------------------------------------------------------------ persistence
  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final d = data['docs'] as Map<String, dynamic>? ?? {};
      for (final c in collections) {
        final m = d[c] as Map<String, dynamic>? ?? {};
        docs[c] = m.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)));
      }
      final o = data['outbox'] as Map<String, dynamic>? ?? {};
      outbox
        ..clear()
        ..addAll(o.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map))));
      final cur = data['cursors'] as Map<String, dynamic>? ?? {};
      cursors
        ..clear()
        ..addAll(cur.map((k, v) => MapEntry(k, v as String)));
      initialSyncDone = data['initialSyncDone'] as bool? ?? false;
      final loc = data['local'] as Map<String, dynamic>? ?? {};
      local
        ..clear()
        ..addAll(loc);
    } catch (_) {
      // Unreadable file: set it aside and start over from the server data.
      try {
        await f.rename('${f.path}.illisible-${DateTime.now().millisecondsSinceEpoch}');
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void>? _saving;
  bool _saveAgain = false;

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    if (_saving != null) {
      _saveAgain = true;
      return _saving;
    }
    _saving = () async {
      do {
        _saveAgain = false;
        final data = jsonEncode({
          'version': 1,
          'docs': docs,
          'outbox': outbox,
          'cursors': cursors,
          'initialSyncDone': initialSyncDone,
          'local': local,
        });
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(data, flush: true);
        await tmp.rename(f.path);
      } while (_saveAgain);
    }();
    try {
      await _saving;
    } finally {
      _saving = null;
    }
  }

  /// Local preference (e.g. theme): saved on the device only.
  void setLocal(String key, Object? value) {
    if (value == null) {
      local.remove(key);
    } else {
      local[key] = value;
    }
    notifyListeners();
    save();
  }

  /// Replaces all data (import from the old offline PC software).
  /// Nothing is put in the send queue: this version does not synchronize.
  void replaceAllLocal(Map<String, Map<String, Doc>> data) {
    for (final c in collections) {
      docs[c] = {for (final e in (data[c] ?? const <String, Doc>{}).entries) e.key: Map<String, dynamic>.from(e.value)};
    }
    outbox.clear();
    notifyListeners();
    save();
  }

  // ------------------------------------------------------- basic writes
  void _put(String col, String id, Doc fields, {bool notify = true}) {
    final doc = Map<String, dynamic>.from(fields)..remove('updatedAt');
    final previous = docs[col]![id];
    if (previous != null && previous['updatedAt'] != null) doc['updatedAt'] = previous['updatedAt'];
    docs[col]![id] = doc;
    final out = Map<String, dynamic>.from(fields)..remove('updatedAt');
    outbox['$col/$id'] = out;
    if (notify) _changed();
  }

  /// After a series of writes made with notify: false.
  void notifyChanged() => _changed();

  void _changed() {
    notifyListeners();
    save();
    onLocalWrite?.call();
  }

  /// Document received from the server. Ignored if a local change is pending.
  void applyRemote(String col, String id, Doc fields) {
    if (outbox.containsKey('$col/$id')) return;
    docs[col]![id] = Map<String, dynamic>.from(fields);
  }

  /// The server received these writes: remove them from the queue, unless they
  /// have changed again in the meantime.
  void acknowledge(Map<String, Doc> sent) {
    sent.forEach((path, doc) {
      if (mapEquals(outbox[path], doc)) outbox.remove(path);
    });
  }

  void afterSync() {
    notifyListeners();
    save();
  }

  // ------------------------------------------------------------ categories
  Iterable<MapEntry<String, Doc>> _live(String col) =>
      docs[col]!.entries.where((e) => e.value['deleted'] != true);

  List<Category> categories({String? kind, bool includeArchived = true}) {
    final list = <Category>[];
    for (final e in _live('categories')) {
      final d = e.value;
      if (kind != null && d['kind'] != kind) continue;
      if (!includeArchived && d['archived'] == true) continue;
      list.add(Category(e.key, (d['name'] ?? '') as String, (d['kind'] ?? 'expense') as String,
          (d['order'] as num?)?.toInt() ?? 0, d['archived'] == true));
    }
    list.sort((a, b) {
      if (a.kind != b.kind) return a.kind == 'income' ? -1 : 1;
      final c = a.order.compareTo(b.order);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  Category? categoryById(String id) {
    for (final c in categories()) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool nameExists(String name, {String? exceptId}) =>
      categories().any((c) => c.name == name.trim() && c.id != exceptId);

  bool get hasCategories => _live('categories').isNotEmpty;

  /// Starting categories (fixed ids, so no duplicates between devices).
  void ensureDefaults() {
    if (hasCategories) return;
    var i = 0;
    for (final (id, name) in defaultIncomes) {
      _put('categories', id, {'name': name, 'kind': 'income', 'order': i++, 'archived': false, 'deleted': false},
          notify: false);
    }
    i = 0;
    for (final name in defaultExpenses) {
      final id = 'def_exp_${(i + 1).toString().padLeft(2, '0')}';
      _put('categories', id, {'name': name, 'kind': 'expense', 'order': i++, 'archived': false, 'deleted': false},
          notify: false);
    }
    _changed();
  }

  String addCategory(String name, String kind) {
    final same = categories(kind: kind);
    final order = same.isEmpty ? 0 : same.map((c) => c.order).reduce(max) + 1;
    final id = newId();
    _put('categories', id, {'name': name.trim(), 'kind': kind, 'order': order, 'archived': false, 'deleted': false});
    return id;
  }

  void _updateCategory(String id, Doc changes, {bool notify = true}) {
    final d = Map<String, dynamic>.from(docs['categories']![id] ?? {});
    d.addAll(changes);
    _put('categories', id, d, notify: notify);
  }

  void renameCategory(String id, String name) => _updateCategory(id, {'name': name.trim()});

  void setArchived(String id, bool archived) => _updateCategory(id, {'archived': archived});

  bool moveCategory(String id, int delta) {
    final cat = categoryById(id);
    if (cat == null) return false;
    final list = categories(kind: cat.kind);
    final i = list.indexWhere((c) => c.id == id);
    final j = i + delta;
    if (j < 0 || j >= list.length) return false;
    final ids = list.map((c) => c.id).toList();
    final tmp = ids[i];
    ids[i] = ids[j];
    ids[j] = tmp;
    for (var k = 0; k < ids.length; k++) {
      if (list.firstWhere((c) => c.id == ids[k]).order != k) {
        _updateCategory(ids[k], {'order': k}, notify: false);
      }
    }
    _changed();
    return true;
  }

  /// Drag and drop: moves a category from position [from] to [to] in its list
  /// (income or expenses). [to] is the desired final position.
  void reorderCategory(String kind, int from, int to) {
    final list = categories(kind: kind);
    if (from < 0 || from >= list.length) return;
    to = to.clamp(0, list.length - 1);
    if (from == to) return;
    final ids = list.map((c) => c.id).toList();
    ids.insert(to, ids.removeAt(from));
    for (var k = 0; k < ids.length; k++) {
      if (list.firstWhere((c) => c.id == ids[k]).order != k) _updateCategory(ids[k], {'order': k}, notify: false);
    }
    _changed();
  }

  /// Permanent deletion of the category and all its amounts (on all devices).
  void deleteCategory(String id) {
    for (final e in _live('entries').toList()) {
      if (e.value['categoryId'] == id) _put('entries', e.key, {...e.value, 'deleted': true}, notify: false);
    }
    for (final e in _live('items').toList()) {
      if (e.value['categoryId'] == id) _put('items', e.key, {...e.value, 'deleted': true}, notify: false);
    }
    _updateCategory(id, {'deleted': true}, notify: false);
    _changed();
  }

  int usage(String categoryId) =>
      _live('entries').where((e) => e.value['categoryId'] == categoryId && e.value['agorot'] != null).length +
      _live('items').where((e) => e.value['categoryId'] == categoryId).length;

  // ------------------------------------------------------------- labels
  String label(String key) {
    final d = docs['settings']!['labels'];
    final v = d?[key];
    return (v is String && v.trim().isNotEmpty) ? v : (kTexts[key] ?? key);
  }

  void setLabel(String key, String value) {
    final d = Map<String, dynamic>.from(docs['settings']!['labels'] ?? {'deleted': false});
    d[key] = value.trim();
    _put('settings', 'labels', d);
  }

  // -------------------------------------------------------------- amounts
  static String entryId(String ym, String categoryId) => '${ym}_$categoryId';

  List<Item> items(String ym, String categoryId) {
    final list = <Item>[];
    for (final e in _live('items')) {
      final d = e.value;
      if (d['ym'] == ym && d['categoryId'] == categoryId) {
        list.add(Item(e.key, ym, categoryId, (d['day'] as num?)?.toInt(), (d['note'] ?? '') as String,
            (d['agorot'] as num).toInt(),
            store: ((d['store'] ?? '') as String).trim(), fromCourses: d['source'] == 'courses'));
      }
    }
    list.sort((a, b) {
      if (a.day == null && b.day != null) return 1;
      if (a.day != null && b.day == null) return -1;
      final c = (a.day ?? 0).compareTo(b.day ?? 0);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  int itemCount(String ym, String categoryId) =>
      _live('items').where((e) => e.value['ym'] == ym && e.value['categoryId'] == categoryId).length;

  int? _entryAmount(String ym, String categoryId) {
    final d = docs['entries']![entryId(ym, categoryId)];
    if (d == null || d['deleted'] == true) return null;
    return (d['agorot'] as num?)?.toInt();
  }

  /// Displayed amount: sum of the purchases if there are any, otherwise the entered amount.
  int? amount(String ym, String categoryId) {
    final its = items(ym, categoryId);
    if (its.isNotEmpty) return its.fold<int>(0, (s, i) => s + i.agorot);
    return _entryAmount(ym, categoryId);
  }

  /// Input in the cell (category without detailed purchases).
  void setAmount(String ym, String categoryId, int? agorot) {
    if (_entryAmount(ym, categoryId) == agorot && docs['entries']!.containsKey(entryId(ym, categoryId))) return;
    _put('entries', entryId(ym, categoryId),
        {'ym': ym, 'categoryId': categoryId, 'agorot': agorot, 'deleted': false});
  }

  /// Overall amount that replaces the purchase details (copy, import).
  void setAmountDirect(String ym, String categoryId, int? agorot, {bool notify = true}) {
    for (final it in items(ym, categoryId)) {
      // keep the whole document (store, "קניות לבית" origin...): only "deleted" changes
      _put('items', it.id, {...docs['items']![it.id]!, 'deleted': true}, notify: false);
    }
    _put('entries', entryId(ym, categoryId), {'ym': ym, 'categoryId': categoryId, 'agorot': agorot, 'deleted': false},
        notify: notify);
  }

  /// Trash button: clears at once the amount of a cell and the מחשבון details.
  /// Returns what is needed to undo (see [restoreAmount]).
  (int?, List<Item>) clearAmount(String ym, String categoryId) {
    final snap = (_entryAmount(ym, categoryId), items(ym, categoryId));
    setAmountDirect(ym, categoryId, null);
    return snap;
  }

  /// Undoes [clearAmount]: restores the amount and purchases as they were.
  void restoreAmount(String ym, String categoryId, (int?, List<Item>) snap) {
    final (entry, its) = snap;
    _put('entries', entryId(ym, categoryId), {'ym': ym, 'categoryId': categoryId, 'agorot': entry, 'deleted': false},
        notify: false);
    for (final it in its) {
      // take the document back as is (store, "קניות לבית" origin, ...)
      final d = docs['items']![it.id] ??
          {'ym': ym, 'categoryId': categoryId, 'day': it.day, 'note': it.note, 'agorot': it.agorot, 'store': it.store};
      _put('items', it.id, {...d, 'deleted': false}, notify: false);
    }
    _changed();
  }

  /// When opening the מחשבון: an already entered amount becomes the first row.
  void prepareCalculator(String ym, String categoryId) {
    if (itemCount(ym, categoryId) > 0) return;
    final existing = _entryAmount(ym, categoryId);
    if (existing == null) return;
    _put('items', newId(), {'ym': ym, 'categoryId': categoryId, 'day': null, 'note': t('c_previous'),
      'agorot': existing, 'deleted': false}, notify: false);
    _put('entries', entryId(ym, categoryId), {'ym': ym, 'categoryId': categoryId, 'agorot': null, 'deleted': false},
        notify: false);
    _changed();
  }

  String addItem(String ym, String categoryId, int agorot, {int? day, String note = '', String store = ''}) {
    final id = newId();
    _put('items', id, {'ym': ym, 'categoryId': categoryId, 'day': day, 'note': note.trim(),
      'agorot': agorot, 'store': store.trim(), 'deleted': false});
    return id;
  }

  void updateItem(String id, int agorot, {int? day, String note = '', String? store}) {
    final d = docs['items']![id];
    if (d == null) return;
    _put('items', id, {...d, 'agorot': agorot, 'day': day, 'note': note.trim(), if (store != null) 'store': store.trim()});
  }

  // ---------------------------------------------------------- stores
  /// The "קניות" category (by its original id, or by its name):
  /// it is the only one whose מחשבון is organized by store.
  bool isShoppingCategory(Category c) => c.id == 'def_exp_05' || c.name.trim() == 'קניות';

  /// List of saved stores (in the chosen order).
  List<String> savedStores() {
    final list = [
      for (final e in docs['settings']!.entries)
        if (e.value['type'] == 'shop_store' && e.value['deleted'] != true)
          ((e.value['order'] as num?)?.toInt() ?? 0, e.key, ((e.value['name'] ?? '') as String).trim())
    ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    final seen = <String>{};
    return [for (final (_, _, n) in list) if (n.isNotEmpty && seen.add(n)) n];
  }

  String? _storeDocId(String name) {
    for (final e in docs['settings']!.entries) {
      if (e.value['type'] == 'shop_store' && e.value['deleted'] != true &&
          ((e.value['name'] ?? '') as String).trim() == name.trim()) {
        return e.key;
      }
    }
    return null;
  }

  /// Adds a store to the list (no duplicates). Returns false if it already existed.
  bool addStore(String name) {
    final n = name.trim();
    if (n.isEmpty || _storeDocId(n) != null) return false;
    final order = savedStores().length;
    _put('settings', 'store_${newId()}', {'type': 'shop_store', 'name': n, 'order': order, 'deleted': false});
    return true;
  }

  /// Renames a store everywhere: the list, the budget purchases (all months)
  /// and the products of "קניות לבית".
  void renameStore(String oldName, String newName) {
    final o = oldName.trim(), n = newName.trim();
    if (n.isEmpty || o == n) return;
    final id = _storeDocId(o);
    if (id != null) {
      if (_storeDocId(n) != null) {
        _put('settings', id, {...docs['settings']![id]!, 'deleted': true}, notify: false);
      } else {
        _put('settings', id, {...docs['settings']![id]!, 'name': n}, notify: false);
      }
    } else if (_storeDocId(n) == null) {
      _put('settings', 'store_${newId()}', {'type': 'shop_store', 'name': n, 'order': savedStores().length,
        'deleted': false}, notify: false);
    }
    for (final e in _live('items').toList()) {
      if (((e.value['store'] ?? '') as String).trim() == o) {
        final d = {...e.value, 'store': n};
        final note = (d['note'] ?? '') as String;
        if (note.endsWith(' – $o')) d['note'] = '${note.substring(0, note.length - o.length)}$n';
        _put('items', e.key, d, notify: false);
      }
    }
    for (final e in docs['settings']!.entries.toList()) {
      if (e.value['type'] == 'shop_product' && ((e.value['store'] ?? '') as String).trim() == o) {
        _put('settings', e.key, {...e.value, 'store': n}, notify: false);
      }
    }
    _changed();
  }

  /// Removes a store from the list (purchases already made keep their store).
  void removeStore(String name) {
    final id = _storeDocId(name);
    if (id != null) _put('settings', id, {...docs['settings']![id]!, 'deleted': true});
  }

  void reorderStore(int from, int to) {
    final names = savedStores();
    if (from < 0 || from >= names.length) return;
    to = to.clamp(0, names.length - 1);
    if (from == to) return;
    names.insert(to, names.removeAt(from));
    for (var k = 0; k < names.length; k++) {
      final id = _storeDocId(names[k]);
      if (id != null) _put('settings', id, {...docs['settings']![id]!, 'order': k}, notify: false);
    }
    _changed();
  }

  /// Stores to display for a cell: the saved list, then those that have
  /// purchases this month without being in the list (e.g. added from "קניות לבית").
  List<String> storesFor(String ym, String categoryId) {
    final list = savedStores();
    for (final it in items(ym, categoryId)) {
      if (it.store.isNotEmpty && !list.contains(it.store)) list.add(it.store);
    }
    return list;
  }

  /// Purchases of a store for a cell ('' = purchases without a store).
  List<Item> storeItems(String ym, String categoryId, String store) =>
      items(ym, categoryId).where((i) => i.store == store.trim()).toList();

  /// Known stores, from most used to least used: those of the budget purchases
  /// and those of the "קניות לבית" app (products). A new name typed
  /// anywhere therefore appears everywhere, with no setup.
  List<String> knownStores() {
    final count = <String, int>{};
    void see(Object? s) {
      final v = (s is String ? s : '').trim();
      if (v.isNotEmpty) count[v] = (count[v] ?? 0) + 1;
    }

    for (final e in _live('items')) {
      see(e.value['store']);
    }
    for (final d in docs['settings']!.values) {
      if (d['type'] == 'shop_product') see(d['store']);
    }
    final used = count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
    final saved = savedStores();
    return [...saved, ...used.where((s) => !saved.contains(s))];
  }

  /// Total per store for a cell (month + category); '' = no store.
  List<(String, int)> storeTotals(String ym, String categoryId) {
    final sums = <String, int>{};
    for (final it in items(ym, categoryId)) {
      sums[it.store] = (sums[it.store] ?? 0) + it.agorot;
    }
    return sums.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  }

  void deleteItem(String id) {
    final d = docs['items']![id];
    if (d == null) return;
    _put('items', id, {...d, 'deleted': true});
  }

  // ------------------------------------------------- extra tabs
  Iterable<MapEntry<String, Doc>> _tabDocs({bool includeDeleted = false}) => docs['settings']!.entries
      .where((e) => e.value['type'] == 'tab' && (includeDeleted || e.value['deleted'] != true));

  bool get hasTabDocs => _tabDocs(includeDeleted: true).isNotEmpty;

  List<TabInfo> tabs() {
    final list = [
      for (final e in _tabDocs())
        TabInfo(
            e.key,
            (e.value['name'] ?? '') as String,
            e.value['kind'] == 'savings' ? 'savings' : 'list',
            (e.value['order'] as num?)?.toInt() ?? 0,
            (e.value['start'] as num?)?.toInt(),
            e.value['includeAvailable'] == true)
    ];
    list.sort((a, b) {
      final c = a.order.compareTo(b.order);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  TabInfo? tab(String id) {
    for (final t in tabs()) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Starting tabs, only if no tab has ever existed (even a deleted one).
  bool ensureDefaultTabs() {
    if (hasTabDocs) return false;
    var i = 0;
    for (final (id, name, kind) in defaultTabs) {
      _put('settings', id, {'type': 'tab', 'name': name, 'kind': kind, 'order': i++, 'start': null,
        'includeAvailable': false, 'deleted': false}, notify: false);
    }
    _changed();
    return true;
  }

  String addTab(String name, String kind) {
    if (kind != 'savings' && kind != 'list') throw ArgumentError(kind);
    final all = tabs();
    final order = all.isEmpty ? 0 : all.map((t) => t.order).reduce(max) + 1;
    final id = 'tab_${newId()}';
    _put('settings', id, {'type': 'tab', 'name': name.trim(), 'kind': kind, 'order': order, 'start': null,
      'includeAvailable': false, 'deleted': false});
    return id;
  }

  void _updateTab(String id, Doc changes, {bool notify = true}) {
    final d = Map<String, dynamic>.from(docs['settings']![id] ?? {});
    d.addAll(changes);
    _put('settings', id, d, notify: notify);
  }

  void renameTab(String id, String name) => _updateTab(id, {'name': name.trim()});
  void setTabStart(String id, int? agorot) => _updateTab(id, {'start': agorot});
  void setTabIncludeAvailable(String id, bool v) => _updateTab(id, {'includeAvailable': v});

  bool moveTab(String id, int delta) {
    final list = tabs();
    final i = list.indexWhere((t) => t.id == id);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return false;
    final ids = list.map((t) => t.id).toList();
    final tmp = ids[i];
    ids[i] = ids[j];
    ids[j] = tmp;
    for (var k = 0; k < ids.length; k++) {
      if (list.firstWhere((t) => t.id == ids[k]).order != k) _updateTab(ids[k], {'order': k}, notify: false);
    }
    _changed();
    return true;
  }

  /// Drag and drop of the tabs: from position [from] to [to].
  void reorderTab(int from, int to) {
    final list = tabs();
    if (from < 0 || from >= list.length) return;
    to = to.clamp(0, list.length - 1);
    if (from == to) return;
    final ids = list.map((t) => t.id).toList();
    ids.insert(to, ids.removeAt(from));
    for (var k = 0; k < ids.length; k++) {
      if (list.firstWhere((t) => t.id == ids[k]).order != k) _updateTab(ids[k], {'order': k}, notify: false);
    }
    _changed();
  }

  Iterable<MapEntry<String, Doc>> _tabRows(String tabId) => _live('items').where((e) => e.value['tabId'] == tabId);

  int tabRowCount(String tabId) => _tabRows(tabId).length;

  void deleteTab(String id) {
    for (final e in _tabRows(id).toList()) {
      _put('items', e.key, {...e.value, 'deleted': true}, notify: false);
    }
    _updateTab(id, {'deleted': true}, notify: false);
    _changed();
  }

  // "list" tab
  List<TabRow> listRows(String tabId) {
    final list = [
      for (final e in _tabRows(tabId))
        if (e.value['ym'] == null)
          TabRow(e.key, e.value['date'] as String?, (e.value['note'] ?? '') as String,
              (e.value['agorot'] as num).toInt(), e.value['dir'] == 'in', e.value['imageId'] as String?)
    ];
    list.sort((a, b) {
      if (a.date == null && b.date != null) return 1;
      if (a.date != null && b.date == null) return -1;
      final c = (a.date ?? '').compareTo(b.date ?? '');
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  String addListRow(String tabId, int agorot, {String? date, String note = '', bool isIn = false, String? imageId}) {
    final id = newId();
    _put('items', id, {'tabId': tabId, 'date': date, 'note': note.trim(), 'agorot': agorot,
      'dir': isIn ? 'in' : 'out', 'imageId': imageId, 'deleted': false});
    return id;
  }

  /// [imageId] is the row's photo after the edit (null = no photo); a replaced or
  /// removed photo is marked deleted.
  void updateListRow(String id, int agorot,
      {String? date, String note = '', bool isIn = false, String? imageId}) {
    final d = docs['items']![id];
    if (d == null) return;
    final old = d['imageId'] as String?;
    if (old != null && old != imageId) _deleteImage(old);
    _put('items', id,
        {...d, 'agorot': agorot, 'date': date, 'note': note.trim(), 'dir': isIn ? 'in' : 'out', 'imageId': imageId});
  }

  void deleteListRow(String id) {
    final d = docs['items']![id];
    if (d == null) return;
    final img = d['imageId'] as String?;
    if (img != null) _deleteImage(img);
    _put('items', id, {...d, 'deleted': true});
  }

  // ------------------------------------------- photos of receipts / invoices
  final Map<String, Uint8List> _imageCache = {};
  final Map<String, Attachment> _fileCache = {};

  /// Largest PDF accepted, and size of each stored piece (raw bytes; in base64
  /// a piece is about 930 KB, under the 1 MB limit of a Firestore document).
  static const maxFileBytes = 5 * 1024 * 1024;
  static const filePartBytes = 700 * 1024;

  /// Saves a receipt / invoice (photo or PDF) and returns its id.
  String putAttachment(Attachment a) => a.isPdf ? putFile(a.bytes, a.name) : putImage(a.bytes);

  /// Saves a PDF in pieces and returns its id.
  String putFile(Uint8List bytes, String name) {
    if (bytes.length > maxFileBytes) throw ArgumentError('file too big');
    final id = 'tabimg_${newId()}';
    final parts = (bytes.length / filePartBytes).ceil().clamp(1, 1 << 20);
    for (var i = 0; i < parts; i++) {
      final end = (i + 1) * filePartBytes > bytes.length ? bytes.length : (i + 1) * filePartBytes;
      _put('settings', '${id}_p$i',
          {'type': 'tab_part', 'data': base64Encode(bytes.sublist(i * filePartBytes, end)), 'deleted': false},
          notify: false);
    }
    _put('settings', id,
        {'type': 'tab_file', 'name': name, 'mime': 'application/pdf', 'size': bytes.length, 'parts': parts, 'deleted': false});
    _fileCache[id] = Attachment.pdf(bytes, name);
    return id;
  }

  /// The receipt / invoice attached to a row (photo or PDF), or null if none, deleted,
  /// or not completely received yet from the other phone.
  Attachment? attachment(String? id) {
    if (id == null) return null;
    final d = docs['settings']![id];
    if (d == null || d['deleted'] == true) return null;
    if (d['type'] == 'tab_image') {
      final b = imageBytes(id);
      return b == null ? null : Attachment.image(b);
    }
    if (d['type'] != 'tab_file') return null;
    final cached = _fileCache[id];
    if (cached != null) return cached;
    final parts = (d['parts'] as num?)?.toInt() ?? 0;
    final out = <int>[];
    try {
      for (var i = 0; i < parts; i++) {
        final p = docs['settings']!['${id}_p$i'];
        if (p == null || p['deleted'] == true) return null;
        out.addAll(base64Decode((p['data'] ?? '') as String));
      }
    } catch (_) {
      return null;
    }
    final bytes = Uint8List.fromList(out);
    if (bytes.isEmpty || (d['size'] is num && bytes.length != (d['size'] as num).toInt())) return null;
    return _fileCache[id] = Attachment.pdf(bytes, (d['name'] ?? 'invoice.pdf') as String);
  }

  /// Saves a photo (JPEG, already reduced) and returns its id.
  String putImage(Uint8List jpeg) {
    final id = 'tabimg_${newId()}';
    _imageCache[id] = jpeg;
    _put('settings', id, {'type': 'tab_image', 'data': base64Encode(jpeg), 'deleted': false});
    return id;
  }

  /// The photo's bytes (null if none, deleted, or not received yet).
  Uint8List? imageBytes(String? id) {
    if (id == null) return null;
    final d = docs['settings']![id];
    if (d == null || d['deleted'] == true || d['type'] != 'tab_image') return null;
    final cached = _imageCache[id];
    if (cached != null) return cached;
    try {
      return _imageCache[id] = base64Decode((d['data'] ?? '') as String);
    } catch (_) {
      return null;
    }
  }

  void _deleteImage(String id) {
    final d = docs['settings']![id];
    if (d == null || d['deleted'] == true) return;
    _imageCache.remove(id);
    _fileCache.remove(id);
    if (d['type'] == 'tab_file') {
      final parts = (d['parts'] as num?)?.toInt() ?? 0;
      for (var i = 0; i < parts; i++) {
        _put('settings', '${id}_p$i', {'type': 'tab_part', 'data': '', 'deleted': true}, notify: false);
      }
      _put('settings', id, {...d, 'deleted': true}, notify: false);
      return;
    }
    // the photo itself is no longer needed: keep only the tombstone
    _put('settings', id, {'type': 'tab_image', 'data': '', 'deleted': true}, notify: false);
  }

  ListSummary listSummary(String tabId) {
    var inn = 0, out = 0;
    for (final r in listRows(tabId)) {
      if (r.isIn) {
        inn += r.agorot;
      } else {
        out += r.agorot;
      }
    }
    return ListSummary(tab(tabId)?.start ?? 0, inn, out);
  }

  // "savings" tab: one transferred amount per month
  Map<String, int> savingsAmounts(String tabId) => {
        for (final e in _tabRows(tabId))
          if (e.value['ym'] != null) e.value['ym'] as String: (e.value['agorot'] as num).toInt()
      };

  void setSavingsAmount(String tabId, String ym, int? agorot) {
    final id = '${tabId}_$ym';
    final cur = docs['items']![id];
    if (agorot == null) {
      if (cur != null && cur['deleted'] != true) _put('items', id, {...cur, 'deleted': true});
      return;
    }
    _put('items', id, {'tabId': tabId, 'ym': ym, 'agorot': agorot, 'dir': 'in', 'deleted': false});
  }

  /// Savings tab that gets the "העברה לחיסכון" button (the first one).
  String? mainSavingsTab({bool create = true}) {
    for (final t in tabs()) {
      if (t.isSavings) return t.id;
    }
    return create ? addTab(defaultTabs.first.$2, 'savings') : null;
  }

  /// Displayed months: from the first month to the later of [until] and the
  /// last month that contains data.
  List<(int, int)> savingsMonths(String tabId, (int, int) until) {
    var last = ymIndex(until.$1, until.$2);
    final first = ymIndex(firstYear, firstMonth);
    void see(Object? ym) {
      if (ym is String && ym.length >= 7) {
        final (y, m) = ymParse(ym);
        last = max(last, ymIndex(y, m));
      }
    }

    for (final e in _live('entries')) {
      if (e.value['agorot'] != null) see(e.value['ym']);
    }
    for (final e in _live('items')) {
      if (e.value['tabId'] == null || e.value['tabId'] == tabId) see(e.value['ym']);
    }
    last = max(last, first);
    return [for (var i = first; i <= last; i++) (i ~/ 12, i % 12 + 1)];
  }

  (List<SavingsRow>, SavingsTotals) savingsTable(String tabId, (int, int) until) {
    final t = tab(tabId);
    final saved = savingsAmounts(tabId);
    final start = t?.start ?? 0;
    final inc = t?.includeAvailable ?? false;
    var cumulative = start, ta = 0, ts = 0, tt = 0;
    final rows = <SavingsRow>[];
    for (final (y, m) in savingsMonths(tabId, until)) {
      final ym = ymKey(y, m);
      final available = inc ? totals(ym).available : 0;
      final s = saved[ym];
      final total = available + (s ?? 0);
      cumulative += total;
      rows.add(SavingsRow(y, m, available, s, total, cumulative));
      ta += available;
      ts += s ?? 0;
      tt += total;
    }
    return (rows, SavingsTotals(start, ta, ts, tt, cumulative));
  }

  // --------------------------------------------------------------- totals
  Map<String, int> monthValues(String ym) {
    final out = <String, int>{};
    for (final c in categories()) {
      final a = amount(ym, c.id);
      if (a != null) out[c.id] = a;
    }
    return out;
  }

  MonthTotals totals(String ym) {
    var inc = 0, exp = 0;
    final cats = {for (final c in categories()) c.id: c};
    monthValues(ym).forEach((id, a) {
      if (cats[id]!.isIncome) {
        inc += a;
      } else {
        exp += a;
      }
    });
    return MonthTotals(inc, exp);
  }
}

/// A receipt / invoice attached to a row of a tab: a photo (JPEG) or a PDF.
class Attachment {
  final bool isPdf;
  final Uint8List bytes;
  final String name;
  const Attachment.image(this.bytes)
      : isPdf = false,
        name = 'receipt.jpg';
  const Attachment.pdf(this.bytes, this.name) : isPdf = true;
}
