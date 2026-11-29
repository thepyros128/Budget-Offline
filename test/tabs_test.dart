import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:budget_mobile/texts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test.dart' show FakeRemote;

String cid(BudgetStore s, String name) => s.categories().firstWhere((c) => c.name == name).id;

BudgetStore fresh() => BudgetStore()
  ..ensureDefaults()
  ..ensureDefaultTabs();

void main() {
  test('first month = November 2026', () {
    expect((firstYear, firstMonth), (2026, 11));
  });

  test('default tabs, only once', () {
    final s = fresh();
    expect(s.tabs().map((t) => (t.name, t.kind)), [for (final d in defaultTabs) (d.$2, d.$3)]);
    expect(s.ensureDefaultTabs(), isFalse);
    s.deleteTab(s.tabs().first.id);
    expect(s.ensureDefaultTabs(), isFalse); // a deleted tab does not come back
    expect(s.tabs().length, 1);
  });

  test('savings: transferred amounts and running total', () {
    final s = fresh();
    final sav = s.mainSavingsTab()!;
    s.setAmount('2026-11', cid(s, 'משכורת 1'), 1000000);
    s.setAmount('2026-11', cid(s, 'שכירות'), 400000); // יתרה 6000
    s.setSavingsAmount(sav, '2026-11', 150000);
    s.setTabStart(sav, 2000000);
    var (rows, tot) = s.savingsTable(sav, (2027, 1));
    expect(rows.map((r) => r.ym), ['2026-11', '2026-12', '2027-01']);
    expect(rows.map((r) => r.cumulative), [2150000, 2150000, 2150000]);
    expect(tot.saved, 150000);
    s.setTabIncludeAvailable(sav, true);
    (rows, tot) = s.savingsTable(sav, (2026, 11));
    expect(tot.cumulative, 2000000 + 600000 + 150000);
    s.setSavingsAmount(sav, '2026-11', null);
    expect(s.savingsAmounts(sav), isEmpty);
    // tab rows never count in the month's budget
    expect(s.totals('2026-11').expenses, 400000);
    expect(s.itemCount('2026-11', cid(s, 'שכירות')), 0);
  });

  test('list: start − expenses + income', () {
    final s = fresh();
    final lst = s.tabs()[1].id;
    s.setTabStart(lst, 5000000);
    final a = s.addListRow(lst, 1250000, date: '2026-11-20', note: 'ספה');
    s.addListRow(lst, 450050, note: 'שולחן');
    s.addListRow(lst, 100000, date: '2026-11-25', note: 'החזר', isIn: true);
    var sum = s.listSummary(lst);
    expect((sum.start, sum.inn, sum.out, sum.balance), (5000000, 100000, 1700050, 3399950));
    s.updateListRow(a, 1000000, date: '2026-11-20', note: 'ספה');
    expect(s.listSummary(lst).balance, 3649950);
    expect(s.listRows(lst).map((r) => r.note), ['ספה', 'החזר', 'שולחן']);
    s.deleteListRow(a);
    expect(s.listSummary(lst).out, 450050);
  });

  test('add, rename, move, delete', () {
    final s = fresh();
    final id = s.addTab('חופשה', 'list');
    s.renameTab(id, 'חופשה באילת');
    expect(s.tab(id)!.name, 'חופשה באילת');
    expect(s.moveTab(id, -1), isTrue);
    expect(s.tabs()[1].id, id);
    s.addListRow(id, 100);
    s.deleteTab(id);
    expect(s.tab(id), isNull);
    expect(s.tabRowCount(id), 0);
    expect(() => s.addTab('x', 'autre'), throwsArgumentError);
  });

  test('dates', () {
    expect(parseDate('15/03/2027'), '2027-03-15');
    expect(parseDate('5.3.27'), '2027-03-05');
    expect(parseDate('15/3', defaultYear: 2026), '2026-03-15');
    expect(parseDate('  '), isNull);
    for (final bad in ['31/02/2027', 'abc', '1/2/3/4']) {
      expect(() => parseDate(bad), throwsFormatException);
    }
    expect(showDate('2027-03-15'), '15/03/2027');
  });

  test('tabs synced between two phones', () async {
    final remote = FakeRemote();
    final a = BudgetStore(), b = BudgetStore();
    final sa = SyncEngine(a, remote), sb = SyncEngine(b, remote);
    await sa.syncNow();
    await sb.syncNow();
    expect(a.tabs().length, 2);
    expect(b.tabs().length, 2); // no duplicates
    final sav = a.mainSavingsTab()!;
    a.setSavingsAmount(sav, '2026-12', 300000);
    final lst = b.tabs()[1].id;
    b.addListRow(lst, 99900, note: 'מנורה');
    b.renameTab(lst, 'רהיטים');
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(b.savingsAmounts(sav)['2026-12'], 300000);
    expect(a.listSummary(lst).out, 99900);
    expect(a.tab(lst)!.name, 'רהיטים');
    // deletion propagated, and not recreated by the other device
    a.deleteTab(lst);
    await sa.syncNow();
    await sb.syncNow();
    await sb.syncNow();
    expect(b.tab(lst), isNull);
    expect(b.tabs().length, 1);
  });

  test('drag and drop: categories and tabs', () {
    final s = fresh();
    final names = () => s.categories(kind: 'expense').map((c) => c.name).toList();
    final before = names();
    s.reorderCategory('expense', 0, 5); // שכירות moves down to 6th position
    expect(names()[5], before[0]);
    expect(names()[0], before[1]);
    s.reorderCategory('expense', names().length - 1, 0); // the last one moves up to the top
    expect(names()[0], before.last);
    s.reorderCategory('expense', 2, 99); // beyond the end: goes to the end
    expect(names().last, isNot(before.last));
    final a = s.addTab('א', 'list');
    s.reorderTab(2, 0);
    expect(s.tabs().first.id, a);
  });
}
