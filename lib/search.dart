/// Search: the matching rule used by every search bar, and the search through
/// all the months and all the tabs.
library;

import 'money.dart';
import 'store.dart';
import 'texts.dart';

/// Lower case, the same quote signs (״ / ", ׳ / '), no extra spaces.
String normalizeSearch(String s) => s
    .toLowerCase()
    .replaceAll('״', '"')
    .replaceAll('׳', "'")
    .replaceAll('”', '"')
    .replaceAll('“', '"')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The ways an amount can be typed: 1590.00, 1590, 1,590.00, 15.9 …
List<String> amountForms(int agorot) {
  final abs = agorot.abs();
  final whole = abs ~/ 100;
  final cents = abs % 100;
  final plain = formatPlain(abs);
  return [
    plain,
    formatAmount(abs, symbol: false),
    if (cents == 0) '$whole',
    if (cents % 10 == 0) '$whole.${cents ~/ 10}',
  ];
}

/// A word of the query that looks like an amount (digits, with . , ₪ - allowed).
final _amountWord = RegExp(r'^-?[0-9][0-9.,]*$');

/// True if every word of [query] is found in one of the [texts], or (for a word
/// that is a number) in one of the [amounts]. An empty query matches everything.
bool matchesQuery(String query, Iterable<String> texts, [Iterable<int?> amounts = const []]) {
  final q = normalizeSearch(query.replaceAll('₪', ' '));
  if (q.isEmpty) return true;
  final hay = normalizeSearch(texts.join(' | '));
  final forms = [for (final a in amounts) if (a != null) ...amountForms(a)];
  for (final w in q.split(' ')) {
    if (hay.contains(w)) continue;
    if (_amountWord.hasMatch(w)) {
      final n = w.replaceAll('-', '');
      final nc = n.replaceAll(',', '');
      if (forms.any((f) => f.startsWith(n) || f.replaceAll(',', '').startsWith(nc))) continue;
    }
    return false;
  }
  return true;
}

/// What a result points to.
enum HitKind { purchase, amount, tabRow, savings }

class SearchHit {
  final HitKind kind;
  final String ym; // month of the result ('' for a list row without a date)
  final String? date; // date of a list row (YYYY-MM-DD)
  final String categoryId; // purchase / amount
  final String tabId; // list row / savings
  final String place; // category or tab name
  final String store;
  final String text;
  final int agorot;
  const SearchHit({
    required this.kind,
    required this.ym,
    this.date,
    this.categoryId = '',
    this.tabId = '',
    required this.place,
    this.store = '',
    this.text = '',
    required this.agorot,
  });

  /// For sorting: most recent first.
  String get sortKey => date ?? (ym.isEmpty ? '' : '$ym-99');
}

/// Searches every month and every tab: purchases of the calculators (with their
/// store), amounts of the categories, rows of the list tabs, savings of each month.
List<SearchHit> searchAll(BudgetStore s, String query) {
  if (normalizeSearch(query).isEmpty) return const [];
  final cats = {for (final c in s.categories()) c.id: c};
  final tabs = {for (final t in s.tabs()) t.id: t};
  final hits = <SearchHit>[];
  final withItems = <String>{};
  for (final e in s.docs['items']!.entries) {
    final d = e.value;
    if (d['deleted'] == true) continue;
    final a = (d['agorot'] as num?)?.toInt();
    if (a == null) continue;
    final catId = d['categoryId'];
    final tabId = d['tabId'];
    if (catId is String) {
      final c = cats[catId];
      if (c == null) continue;
      final ym = (d['ym'] ?? '') as String;
      withItems.add('${ym}_$catId');
      final store = ((d['store'] ?? '') as String).trim();
      var note = (d['note'] ?? '') as String;
      if (store.isNotEmpty && note.endsWith(' – $store')) note = note.substring(0, note.length - store.length - 3);
      if (matchesQuery(query, [note, store, c.name], [a])) {
        hits.add(SearchHit(
            kind: HitKind.purchase, ym: ym, categoryId: catId, place: c.name, store: store, text: note, agorot: a));
      }
    } else if (tabId is String) {
      final tb = tabs[tabId];
      if (tb == null) continue;
      final ym = d['ym'];
      if (tb.isSavings && ym is String) {
        if (matchesQuery(query, [tb.name, monthLabelOf(ym)], [a])) {
          hits.add(SearchHit(kind: HitKind.savings, ym: ym, tabId: tabId, place: tb.name, agorot: a));
        }
      } else if (!tb.isSavings) {
        final note = (d['note'] ?? '') as String;
        final date = d['date'] as String?;
        if (matchesQuery(query, [note, tb.name], [a])) {
          hits.add(SearchHit(
              kind: HitKind.tabRow,
              ym: date != null && date.length >= 7 ? date.substring(0, 7) : '',
              date: date,
              tabId: tabId,
              place: tb.name,
              text: note,
              agorot: d['dir'] == 'in' ? a : -a));
        }
      }
    }
  }
  // amounts typed directly (categories without purchases): found by amount or category name
  for (final e in s.docs['entries']!.entries) {
    final d = e.value;
    if (d['deleted'] == true) continue;
    final a = (d['agorot'] as num?)?.toInt();
    final catId = d['categoryId'] as String?;
    final ym = (d['ym'] ?? '') as String;
    final c = cats[catId];
    if (a == null || c == null || withItems.contains('${ym}_$catId')) continue;
    if (matchesQuery(query, [c.name], [a])) {
      hits.add(SearchHit(kind: HitKind.amount, ym: ym, categoryId: c.id, place: c.name, agorot: a));
    }
  }
  hits.sort((x, y) => y.sortKey.compareTo(x.sortKey));
  return hits;
}

/// "YYYY-MM" -> month label as shown in the app.
String monthLabelOf(String ym) {
  final p = ym.split('-');
  if (p.length != 2) return ym;
  final y = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  return y == null || m == null ? ym : monthLabel(y, m);
}
