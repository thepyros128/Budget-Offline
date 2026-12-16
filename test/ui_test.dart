import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:budget_mobile/ui/annual_page.dart';
import 'package:budget_mobile/ui/calculator_page.dart';
import 'package:budget_mobile/ui/categories_page.dart';
import 'package:budget_mobile/ui/charts_page.dart';
import 'package:budget_mobile/ui/month_page.dart';
import 'package:budget_mobile/ui/shell.dart';
import 'package:budget_mobile/ui/tabs_page.dart';
import 'package:budget_mobile/ui/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BudgetStore sample() {
  final s = BudgetStore()
    ..ensureDefaults()
    ..ensureDefaultTabs();
  String id(String n) => s.categories().firstWhere((c) => c.name == n).id;
  var ym = (2026, 11);
  for (var i = 0; i < 6; i++) {
    final k = ymKey(ym.$1, ym.$2);
    s.setAmount(k, id('משכורת 1'), 1200000);
    s.setAmount(k, id('משכורת 2'), 650000 + i * 1000);
    s.setAmount(k, id('שכירות'), 440000);
    s.setAmount(k, id('חשמל'), 30000 + i * 500);
    s.addItem(k, id('קניות'), 250000 + i * 3000, day: 3, note: 'שופרסל');
    s.setAmount(k, id('הוצאות אחרות 2'), 12345);
    ym = addMonths(ym.$1, ym.$2, 1);
  }
  final sav = s.mainSavingsTab()!;
  s.setSavingsAmount(sav, '2026-11', 200000);
  s.setSavingsAmount(sav, '2026-12', 300000);
  s.setTabStart(sav, 1500000);
  final lst = s.tabs()[1].id;
  s.setTabStart(lst, 6000000);
  s.addListRow(lst, 1250000, date: '2026-11-20', note: 'ספה – איקאה');
  s.addListRow(lst, 300000, date: '2026-11-23', note: 'מתנה מההורים', isIn: true);
  return s;
}

Future<void> pumpIn(WidgetTester tester, Widget w, Brightness b) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(b),
    builder: (c, child) => Directionality(textDirection: TextDirection.ltr, child: child!),
    home: w,
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final b in Brightness.values) {
    testWidgets('screens ($b)', (tester) async {
      final s = sample();
      final sel = MonthSelection()..set(2027, 1);
      await pumpIn(tester, Scaffold(body: MonthView(store: s, sel: sel)), b);
      expect(find.text('העברה לחיסכון'), findsOneWidget);
      await pumpIn(tester, Scaffold(body: ChartsView(store: s, sel: sel)), b);
      await pumpIn(tester, Scaffold(body: AnnualView(store: s)), b);
      await pumpIn(tester, Scaffold(body: TabsView(store: s)), b);
      expect(find.text('חיסכון'), findsWidgets);
      for (final tab in s.tabs()) {
        await pumpIn(tester, TabPage(store: s, tabId: tab.id), b);
      }
      final theme = ThemeController(s);
      await pumpIn(tester, Shell(store: s, sync: SyncEngine(s, null), theme: theme), b);
      for (final icon in [Icons.summarize_outlined, Icons.insert_chart_outlined, Icons.folder_copy_outlined]) {
        await tester.tap(find.byIcon(icon));
        await tester.pumpAndSettle();
      }
      theme.toggle();
      await tester.pumpAndSettle();
      expect(s.local['theme'], isNotNull);
    });
  }

  testWidgets('bouton העברה לחיסכון', (tester) async {
    final s = sample();
    final sel = MonthSelection()..set(2027, 1);
    await pumpIn(tester, Scaffold(body: MonthView(store: s, sel: sel)), Brightness.light);
    await tester.tap(find.text('העברה לחיסכון'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1500');
    await tester.tap(find.text('אישור'));
    await tester.pumpAndSettle();
    expect(s.savingsAmounts(s.mainSavingsTab()!)['2027-01'], 150000);
    expect(find.textContaining('הועבר לחיסכון'), findsOneWidget);
  });

  testWidgets('trash can: clears the amount and purchases, then undo', (tester) async {
    final s = sample();
    final sel = MonthSelection()..set(2026, 12);
    String id(String n) => s.categories().firstWhere((c) => c.name == n).id;
    expect(s.itemCount('2026-12', id('קניות')), 1);
    await pumpIn(tester, Scaffold(body: MonthView(store: s, sel: sel)), Brightness.light);
    final bins = find.byIcon(Icons.delete_outline);
    // row order: משכורות, then שכירות, חשמל, ..., קניות
    await tester.scrollUntilVisible(find.text('קניות'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final shopping = find.ancestor(of: find.text('קניות'), matching: find.byType(Row)).first;
    // first a confirmation: "cancel" deletes nothing
    await tester.tap(find.descendant(of: shopping, matching: find.byIcon(Icons.delete_outline)));
    await tester.pumpAndSettle();
    expect(find.text('למחוק?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'ביטול'));
    await tester.pumpAndSettle();
    expect(s.amount('2026-12', id('קניות')), 253000);
    // confirmed: deleted
    await tester.tap(find.descendant(of: shopping, matching: find.byIcon(Icons.delete_outline)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'מחיקה'));
    await tester.pumpAndSettle();
    expect(s.amount('2026-12', id('קניות')), isNull);
    expect(s.itemCount('2026-12', id('קניות')), 0);
    await tester.tap(find.text('ביטול'));
    await tester.pumpAndSettle();
    expect(s.itemCount('2026-12', id('קניות')), 1);
    expect(s.amount('2026-12', id('קניות')), 253000);
    expect(bins, findsWidgets);
  });

  testWidgets('search bar of the month: filters categories by name, purchase or amount', (tester) async {
    final s = sample();
    final sel = MonthSelection()..set(2026, 12);
    await pumpIn(tester, Scaffold(body: MonthView(store: s, sel: sel)), Brightness.light);
    await tester.enterText(find.byType(TextField).first, 'קניות');
    await tester.pumpAndSettle();
    expect(find.text('חשמל'), findsNothing);
    expect(find.text('קניות'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('לא נמצאו תוצאות'), findsOneWidget);
  });

  testWidgets('copy to several months', (tester) async {
    final s = sample();
    final sel = MonthSelection()..set(2027, 4);
    String id(String n) => s.categories().firstWhere((c) => c.name == n).id;
    await pumpIn(tester, Scaffold(body: MonthView(store: s, sel: sel)), Brightness.light);
    final btn = find.text('העתקת סכומים לחודשים הבאים');
    await tester.scrollUntilVisible(btn, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('חודש אחד'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 חודשים').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('העתקה'));
    await tester.pumpAndSettle();
    // 2027-05 already exists (sample data): replace
    if (find.text('החלפה').evaluate().isNotEmpty) {
      await tester.tap(find.text('החלפה'));
      await tester.pumpAndSettle();
    }
    for (final ym in ['2027-05', '2027-06', '2027-07']) {
      expect(s.amount(ym, id('שכירות')), 440000, reason: ym);
    }
    expect(s.amount('2027-08', id('שכירות')), isNull);
  });

  testWidgets('drag a category with the handle', (tester) async {
    final s = sample();
    await pumpIn(tester, CategoriesPage(store: s), Brightness.light);
    await tester.tap(find.text('הוצאות').first);
    await tester.pumpAndSettle();
    final before = s.categories(kind: 'expense').map((c) => c.name).toList();
    final handle = find.byIcon(Icons.drag_indicator).first;
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(kLongPressTimeout);
    for (var k = 0; k < 10; k++) {
      await g.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await tester.pumpAndSettle();
    final after = s.categories(kind: 'expense').map((c) => c.name).toList();
    expect(after.first, isNot(before.first));
    expect(after.toSet(), before.toSet());
  });

  testWidgets('charts: monthly and yearly view, without the tabs', (tester) async {
    final s = sample();
    // a big expense in ריהוט הבית: must not appear in any chart
    s.addListRow(s.tabs()[1].id, 9999900, date: '2026-12-01', note: 'ספה');
    final sel = MonthSelection()..set(2026, 12);
    await pumpIn(tester, Scaffold(body: ChartsView(store: s, sel: sel)), Brightness.dark);
    expect(find.textContaining('99,999'), findsNothing);
    await tester.tap(find.text('שנתי'));
    await tester.pumpAndSettle();
    expect(s.local['chartMode'], 'year');
    expect(find.text('2026'), findsOneWidget);
    expect(find.textContaining('99,999'), findsNothing);
    await tester.tap(find.byTooltip('השנה הבאה'));
    await tester.pumpAndSettle();
    expect(find.text('2027'), findsOneWidget);
  });

  testWidgets('מחשבון : enter a purchase with a store', (tester) async {
    final s = sample();
    final cat = s.categories().firstWhere((c) => c.name == 'קניות');
    await pumpIn(tester, CalculatorPage(store: s, year: 2027, month: 6, category: cat), Brightness.light);
    await tester.enterText(find.widgetWithText(TextField, 'חנות'), 'test');
    await tester.enterText(find.widgetWithText(TextField, 'סכום'), '120.50');
    await tester.tap(find.text('הוספה'));
    await tester.pumpAndSettle();
    final it = s.items('2027-06', cat.id).single;
    expect((it.store, it.agorot), ('test', 12050));
    expect(s.savedStores(), contains('test')); // the new store is added to the list
    // the store card, then the page of its purchases
    await tester.tap(find.text('test').first);
    await tester.pumpAndSettle();
    expect(find.text('test – קניות'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'סכום'), '30');
    await tester.tap(find.text('הוספה'));
    await tester.pumpAndSettle();
    expect(s.storeItems('2027-06', cat.id, 'test').length, 2);
  });

  testWidgets('other categories: no stores screen', (tester) async {
    final s = sample();
    final cat = s.categories().firstWhere((c) => c.name == 'חשמל');
    await pumpIn(tester, CalculatorPage(store: s, year: 2027, month: 6, category: cat), Brightness.light);
    expect(find.text('חנויות'), findsNothing);
    expect(find.widgetWithText(TextField, 'חנות'), findsNothing);
  });
}
