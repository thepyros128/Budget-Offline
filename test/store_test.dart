import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/texts.dart';
import 'package:flutter_test/flutter_test.dart';

BudgetStore fresh() => BudgetStore()..ensureDefaults();

String id(BudgetStore s, String name) => s.categories().firstWhere((c) => c.name == name).id;

void main() {
  const ym = '2026-12';

  test('catégories par défaut', () {
    final s = fresh();
    expect(s.categories(kind: 'income').map((c) => c.name), ['משכורת 1', 'משכורת 2']);
    expect(s.categories(kind: 'expense').map((c) => c.name), defaultExpenses);
    s.ensureDefaults(); // une seconde fois : pas de doublon
    expect(s.categories().length, 2 + defaultExpenses.length);
  });

  test('tout vide = 0', () {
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
    expect(s.totals('2027-01').available, 0); // indépendance des mois
  });

  test('dépense seule = négatif ; case vidée', () {
    final s = fresh();
    s.setAmount(ym, id(s, 'מים'), 15050);
    expect(s.totals(ym).available, -15050);
    s.setAmount(ym, id(s, 'מים'), null);
    expect(s.totals(ym).available, 0);
  });

  test('מחשבון : achats, montant précédent, modification, suppression', () {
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
    expect(s.items(ym, k).last.day, isNull); // sans jour : à la fin
    for (final it in s.items(ym, k)) {
      s.deleteItem(it.id);
    }
    expect(s.amount(ym, k), isNull);
  });

  test('montant direct remplace le détail', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.addItem(ym, k, 100);
    s.setAmountDirect(ym, k, 999);
    expect(s.itemCount(ym, k), 0);
    expect(s.amount(ym, k), 999);
  });

  test('catégories : ajouter, renommer, ordre, archiver, supprimer', () {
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
    expect(s.totals(ym).income, 5000); // historique conservé
    s.deleteCategory(b);
    expect(s.totals(ym).income, 0);
    expect(s.categoryById(b), isNull);
  });

  test('libellés modifiables', () {
    final s = fresh();
    expect(s.label('available'), 'יתרה פנויה לחיסכון');
    s.setLabel('available', 'נשאר לנו');
    expect(s.label('available'), 'נשאר לנו');
    s.setLabel('available', '');
    expect(s.label('available'), 'יתרה פנויה לחיסכון');
  });

  test('décembre -> janvier', () {
    expect(addMonths(2026, 12, 1), (2027, 1));
    expect(addMonths(2027, 1, -1), (2026, 12));
    expect(ymKey(2027, 3), '2027-03');
  });

  test('effacer d\'un coup puis annuler', () {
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

  test('magasins : saisie, liste commune avec קניות לבית, total par magasin', () {
    final s = fresh();
    final k = id(s, 'קניות');
    s.addItem(ym, k, 10000, day: 2, store: 'אושר עד');
    final b = s.addItem(ym, k, 5000, store: 'test');
    s.addItem(ym, k, 2500, store: 'אושר עד');
    // un produit de l'application de courses avec un autre magasin
    s.applyRemote('settings', 'shop_p_1', {'type': 'shop_product', 'name': 'חלב', 'store': 'יוחננוף', 'deleted': false});
    // un achat envoyé par l'application de courses (note « produit – magasin »)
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
    // effacer puis annuler garde le magasin et l'origine
    final snap = s.clearAmount(ym, k);
    s.restoreAmount(ym, k, snap);
    expect(s.items(ym, k).where((i) => i.fromCourses).single.store, 'יוחננוף');
    expect(s.amount(ym, k), 10000 + 6000 + 2500 + 790);
  });

  test('liste des magasins : ajout, mois suivants, renommer, retirer', () {
    final s = fresh();
    final k = id(s, 'קניות');
    expect(s.isShoppingCategory(s.categories().firstWhere((c) => c.id == k)), isTrue);
    expect(s.addStore('אושר עד'), isTrue);
    expect(s.addStore(' אושר עד '), isFalse); // pas de doublon
    s.addStore('רמי לוי');
    expect(s.storesFor('2027-03', k), ['אושר עד', 'רמי לוי']); // tous les mois
    // achat envoyé par « קניות לבית » dans un magasin qui n'est pas dans la liste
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
