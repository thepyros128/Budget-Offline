import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/texts.dart';
import 'package:flutter_test/flutter_test.dart';

BudgetStore fresh() => BudgetStore()..ensureDefaults();

String id(BudgetStore s, String name) => s.categories().firstWhere((c) => c.name == name).id;

void main() {
  const ym = '2026-12';

  test('default categories', () {
    final s = fresh();
    expect(s.categories(kind: 'income').map((c) => c.name), ['משכורת 1', 'משכורת 2']);
    expect(s.categories(kind: 'expense').map((c) => c.name), defaultExpenses);
    s.ensureDefaults(); // a second time: no duplicates
    expect(s.categories().length, 2 + defaultExpenses.length);
  });

  test('everything empty = 0', () {
    final s = fresh();
    final t = s.totals(ym);
    expect([t.income, t.expenses, t.available], [0, 0, 0]);
  });

  test('exemple 12000 + 6000 - 4400 - 300 = 13300', () {
    final s = fresh();
    s.setAmount(ym, id(s, 'משכורת 1'), 1200000);
    s.setAmount(ym, id(s, 'משכורת 2'), 600000);
    s.setAmount(ym, id(s, 'שכירות'), 440000);
    s.setAmount(ym, id(s, 'חשמל'), 30000);
    expect(s.totals(ym).available, 1330000);
    expect(s.totals('2027-01').available, 0); // months are independent
  });

  test('expense alone = negative; cleared cell', () {
    final s = fresh();
    s.setAmount(ym, id(s, 'מים'), 15050);
    expect(s.totals(ym).available, -15050);
    s.setAmount(ym, id(s, 'מים'), null);
    expect(s.totals(ym).available, 0);
  });

  test('מחשבון : purchases, previous amount, edit, delete', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.setAmount(ym, k, 50000);
    s.prepareCalculator(ym, k);
    expect(s.items(ym, k).single.agorot, 50000);
    final a = s.addItem(ym, k, 120000, day: 3, note: 'שופרסל');
    s.addItem(ym, k, 35050, day: 4, note: 'רמי לוי');
    expect(s.amount(ym, k), 205050);
    s.updateItem(a, 100000, day: 3, note: 'שופרסל');
    expect(s.amount(ym, k), 185050);
    expect(s.items(ym, k).first.day, 3);
    expect(s.items(ym, k).last.day, isNull); // without a day: at the end
    for (final it in s.items(ym, k)) {
      s.deleteItem(it.id);
    }
    expect(s.amount(ym, k), isNull);
  });

  test('direct amount replaces the detail', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.addItem(ym, k, 100);
    s.setAmountDirect(ym, k, 999);
    expect(s.itemCount(ym, k), 0);
    expect(s.amount(ym, k), 999);
  });

  test('categories: add, rename, order, archive, delete', () {
    final s = fresh();
    final b = s.addCategory('בונוס', 'income');
    expect(s.categories(kind: 'income').last.name, 'בונוס');
    s.moveCategory(b, -1);
    s.moveCategory(b, -1);
    expect(s.categories(kind: 'income').first.name, 'בונוס');
    expect(s.categories(kind: 'expense').first.name, 'שכירות');
    s.renameCategory(b, 'מענק');
    expect(s.nameExists('מענק'), isTrue);
    s.setAmount(ym, b, 5000);
    s.setArchived(b, true);
    expect(s.categories(kind: 'income', includeArchived: false).any((c) => c.id == b), isFalse);
    expect(s.totals(ym).income, 5000); // history kept
    s.deleteCategory(b);
    expect(s.totals(ym).income, 0);
    expect(s.categoryById(b), isNull);
  });

  test('editable labels', () {
    final s = fresh();
    expect(s.label('available'), 'יתרה פנויה לחיסכון');
    s.setLabel('available', 'נשאר לנו');
    expect(s.label('available'), 'נשאר לנו');
    s.setLabel('available', '');
    expect(s.label('available'), 'יתרה פנויה לחיסכון');
  });

  test('December -> January', () {
    expect(addMonths(2026, 12, 1), (2027, 1));
    expect(addMonths(2027, 1, -1), (2026, 12));
    expect(ymKey(2027, 3), '2027-03');
  });

  test('clear all at once, then undo', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.addItem(ym, k, 100, note: 'a');
    s.addItem(ym, k, 250, note: 'b');
    final snap = s.clearAmount(ym, k);
    expect(s.amount(ym, k), isNull);
    expect(s.itemCount(ym, k), 0);
    s.restoreAmount(ym, k, snap);
    expect(s.amount(ym, k), 350);
    expect(s.items(ym, k).map((i) => i.note).toSet(), {'a', 'b'});
    s.setAmount(ym, k, null);
  });

  test('stores: entry, shared list with קניות לבית, total per store', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.addItem(ym, k, 10000, day: 2, store: 'אושר עד');
    final b = s.addItem(ym, k, 5000, store: 'test');
    s.addItem(ym, k, 2500, store: 'אושר עד');
    // a product from the shopping app with another store
    s.applyRemote('settings', 'shop_p_1', {'type': 'shop_product', 'name': 'חלב', 'store': 'יוחננוף', 'deleted': false});
    // a purchase sent by the shopping app (note "product – store")
    s.applyRemote('items', 'shop_shop_p_1',
        {'ym': ym, 'categoryId': k, 'day': 5, 'note': 'חלב – יוחננוף', 'agorot': 790, 'deleted': false,
          'source': 'courses', 'store': 'יוחננוף'});
    expect(s.knownStores().toSet(), {'אושר עד', 'test', 'יוחננוף'});
    final fromCourses = s.items(ym, k).firstWhere((i) => i.fromCourses);
    expect(fromCourses.displayNote, 'חלב');
    expect(fromCourses.store, 'יוחננוף');
    expect(s.storeTotals(ym, k).first, ('אושר עד', 12500));
    s.updateItem(b, 6000, store: 'רמי לוי');
    expect(s.items(ym, k).firstWhere((i) => i.id == b).store, 'רמי לוי');
    // clearing then undoing keeps the store and the origin
    final snap = s.clearAmount(ym, k);
    s.restoreAmount(ym, k, snap);
    expect(s.items(ym, k).where((i) => i.fromCourses).single.store, 'יוחננוף');
    expect(s.amount(ym, k), 10000 + 6000 + 2500 + 790);
  });

  test('receipts from the shopping app: one line per budget category, under the store', () {
    final s = fresh();
    final k = id(s, 'קניות');
    final other = id(s, 'חשמל');
    s.addStore('אושר עד');
    s.addItem(ym, k, 1000, store: 'אושר עד');
    // ticket with a store: 'קבלה – store', receipt total per category
    s.applyRemote('items', 'shop_rcptabc_1',
        {'ym': ym, 'categoryId': k, 'day': 12, 'note': 'קבלה – אושר עד', 'agorot': 45670, 'deleted': false,
          'source': 'courses', 'store': 'אושר עד'});
    // same ticket, another budget category
    s.applyRemote('items', 'shop_rcptabc_2',
        {'ym': ym, 'categoryId': other, 'day': 12, 'note': 'קבלה – אושר עד', 'agorot': 2990, 'deleted': false,
          'source': 'courses', 'store': 'אושר עד'});
    // ticket without a store
    s.applyRemote('items', 'shop_rcptdef_1',
        {'ym': ym, 'categoryId': k, 'day': 13, 'note': 'קבלה', 'agorot': 1500, 'deleted': false,
          'source': 'courses', 'store': ''});
    final osher = s.storeItems(ym, k, 'אושר עד');
    expect(osher.length, 2);
    final receipt = osher.firstWhere((i) => i.fromCourses);
    expect(receipt.displayNote, 'קבלה');
    expect(receipt.day, 12);
    expect(s.storeTotals(ym, k).firstWhere((e) => e.$1 == 'אושר עד').$2, 1000 + 45670);
    expect(s.storeItems(ym, k, '').single.displayNote, 'קבלה');
    expect(s.amount(ym, k), 1000 + 45670 + 1500);
    expect(s.amount(ym, other), 2990);
    expect(s.storesFor(ym, k), contains('אושר עד'));
    // ticket cancelled in the shopping app
    s.applyRemote('items', 'shop_rcptabc_1',
        {'ym': ym, 'categoryId': k, 'day': 12, 'note': 'קבלה – אושר עד', 'agorot': 45670, 'deleted': true,
          'source': 'courses', 'store': 'אושר עד'});
    expect(s.amount(ym, k), 1000 + 1500);
  });

  test('store list: add, following months, rename, remove', () {
    final s = fresh();
    final k = id(s, 'קניות');
    expect(s.isShoppingCategory(s.categories().firstWhere((c) => c.id == k)), isTrue);
    expect(s.addStore('אושר עד'), isTrue);
    expect(s.addStore(' אושר עד '), isFalse); // no duplicates
    s.addStore('רמי לוי');
    expect(s.storesFor('2027-03', k), ['אושר עד', 'רמי לוי']); // every month
    // purchase sent by "קניות לבית" in a store that is not in the list
    s.applyRemote('items', 'shop_x', {'ym': '2027-03', 'categoryId': k, 'day': 1, 'note': 'לחם – יוחננוף',
      'agorot': 900, 'deleted': false, 'source': 'courses', 'store': 'יוחננוף'});
    expect(s.storesFor('2027-03', k), ['אושר עד', 'רמי לוי', 'יוחננוף']);
    expect(s.storesFor('2027-04', k), ['אושר עד', 'רמי לוי']);
    s.applyRemote('settings', 'shop_p_9', {'type': 'shop_product', 'name': 'לחם', 'store': 'יוחננוף', 'deleted': false});
    s.renameStore('יוחננוף', 'יוחננוף רעננה');
    expect(s.storeItems('2027-03', k, 'יוחננוף רעננה').single.displayNote, 'לחם');
    expect(s.docs['settings']!['shop_p_9']!['store'], 'יוחננוף רעננה');
    expect(s.savedStores(), contains('יוחננוף רעננה'));
    s.reorderStore(2, 0);
    expect(s.savedStores().first, 'יוחננוף רעננה');
    s.removeStore('רמי לוי');
    expect(s.savedStores(), isNot(contains('רמי לוי')));
  });
}
