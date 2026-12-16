// Search bars and the search through all the months and tabs.
import 'package:budget_mobile/search.dart';
import 'package:budget_mobile/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matching: words, quote signs, amounts in several forms', () {
    expect(matchesQuery('', ['x']), isTrue);
    expect(matchesQuery('סופר אבי', ['סופר אבי בע"מ - מקרר']), isTrue);
    expect(matchesQuery('בע״מ מקרר', ['סופר אבי בע"מ - מקרר']), isTrue);
    expect(matchesQuery('מקרר תנור', ['סופר אבי - מקרר']), isFalse);
    expect(matchesQuery('Tal', ['רהיטי tal']), isTrue);
    expect(matchesQuery('7590', ['x'], [759000]), isTrue);
    expect(matchesQuery('7,590', ['x'], [759000]), isTrue);
    expect(matchesQuery('7590.00 ₪', ['x'], [759000]), isTrue);
    expect(matchesQuery('15.9', ['x'], [1590]), isTrue);
    expect(matchesQuery('15.90', ['x'], [1590]), isTrue);
    expect(matchesQuery('1590', ['x'], [1590]), isFalse); // 15.90 ₪ is not 1590 ₪
    expect(matchesQuery('800', ['x'], [-80000]), isTrue);
    expect(matchesQuery('מכונת 800', ['מכונת קפה'], [80000]), isTrue);
  });

  test('search through all months and tabs', () {
    final s = BudgetStore()
      ..ensureDefaults()
      ..ensureDefaultTabs();
    String id(String n) => s.categories().firstWhere((c) => c.name == n).id;
    final shop = id('קניות');
    s.addStore('אושר עד');
    s.addItem('2026-11', shop, 34050, day: 3, note: 'חלב', store: 'אושר עד');
    s.addItem('2027-01', shop, 12000, day: 8, note: 'ירקות', store: 'יוחננוף');
    s.setAmountDirect('2026-12', id('חשמל'), 30050);
    final lst = s.tabs().firstWhere((t) => t.kind == 'list').id;
    s.addListRow(lst, 759000, date: '2026-11-23', note: 'סופר אבי בע"מ - מקרר');
    s.addListRow(lst, 35000, date: '2026-12-01', note: 'הובלה מקרר');
    final sav = s.mainSavingsTab()!;
    s.setSavingsAmount(sav, '2026-12', 100000);

    var h = searchAll(s, 'מקרר');
    expect(h.length, 2);
    expect(h.first.text, 'הובלה מקרר'); // most recent first
    expect(h.first.kind, HitKind.tabRow);
    expect(h.first.agorot, -35000);

    h = searchAll(s, 'אושר');
    expect(h.single.kind, HitKind.purchase);
    expect(h.single.store, 'אושר עד');
    expect(h.single.ym, '2026-11');

    h = searchAll(s, '300.50');
    expect(h.single.kind, HitKind.amount);
    expect(h.single.place, 'חשמל');

    h = searchAll(s, '1000');
    expect(h.any((x) => x.kind == HitKind.savings && x.ym == '2026-12'), isTrue);

    // deleted rows are not found
    s.deleteListRow(s.listRows(lst).firstWhere((r) => r.note.contains('הובלה')).id);
    expect(searchAll(s, 'הובלה'), isEmpty);
    expect(searchAll(s, '   '), isEmpty);
  });
}
