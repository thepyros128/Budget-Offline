// Import of data from the old offline PC software (databases created by the real
// Python code: test/fixtures/legacy_v6.db = version 2.3.0, legacy_v2.db = a very old one).
import 'dart:io';

import 'package:budget_mobile/legacy/legacy_import.dart';
import 'package:budget_mobile/legacy/sqlite_reader.dart';
import 'package:budget_mobile/store.dart';
import 'package:flutter_test/flutter_test.dart';

SqliteReader _open(String name) => SqliteReader(File('test/fixtures/$name').readAsBytesSync());

void main() {
  test('SQLite reader: tables, columns, interior pages and overflow', () {
    final db = _open('legacy_v6.db');
    expect(db.tables.keys, containsAll(['categories', 'expenses', 'expense_items', 'tabs', 'tab_rows', 'stores', 'meta']));
    expect(db.tables['categories']!.columns, ['id', 'name', 'sort_order', 'archived', 'kind', 'code']);
    final items = db.rows('expense_items');
    expect(items.length, 404);
    final long = items.firstWhere((r) => (r['note'] as String).endsWith('END'));
    expect((long['note'] as String).length, 3003);
    expect(long['agorot'], 777);
    expect(items.any((r) => r['agorot'] == -1500), isTrue);
    expect(items.map((r) => r['id']).toSet().length, 404);
  });

  test('conversion of the 2.3.0 database', () {
    final s = BudgetStore();
    s.replaceAllLocal(convertLegacy(_open('legacy_v6.db')));
    // categories: salaries, קניות recognized (stores screen), added category, archived one
    expect(s.categories(kind: 'income').map((c) => c.name), ['משכורת 1', 'משכורת 2']);
    final shop = s.categoryById('def_exp_05')!;
    expect(shop.name, 'קניות');
    expect(s.isShoppingCategory(shop), isTrue);
    final hug = s.categories().firstWhere((c) => c.name == 'חוג');
    expect(s.amount('2026-11', hug.id), 25000);
    expect(s.categories().firstWhere((c) => c.name == 'ישן').archived, isTrue);
    // amounts
    expect(s.amount('2026-10', 'def_inc_1'), 1200000);
    expect(s.amount('2026-10', 'def_inc_2'), 650000);
    expect(s.amount('2026-10', 'def_exp_02'), 30050);
    // purchases and stores
    expect(s.items('2026-10', 'def_exp_05').length, 3);
    expect(s.amount('2026-10', 'def_exp_05'), 34050 + 12000 - 1500);
    expect(s.items('2026-11', 'def_exp_05').length, 401);
    expect(s.savedStores(), ['אושר עד', 'רמי לוי']);
    expect(s.storesFor('2026-10', 'def_exp_05'), containsAll(['אושר עד', 'רמי לוי', 'יוחננוף']));
    expect(s.storeItems('2026-10', 'def_exp_05', 'יוחננוף').single.note, 'ירקות');
    // tabs
    final tabs = s.tabs();
    expect(tabs.map((t) => t.kind), ['savings', 'list']);
    expect(tabs[0].start, 500000);
    expect(tabs[0].includeAvailable, isTrue);
    expect(s.savingsAmounts(tabs[0].id)['2026-10'], 100000);
    final rows = s.listRows(tabs[1].id);
    expect(rows.length, 2);
    expect(rows.first.date, '2026-10-15');
    expect(s.listSummary(tabs[1].id).balance, 2000000 - 450000 + 10000);
    // modified label, theme
    expect(s.label('available'), 'נשאר');
    expect(legacyTheme(_open('legacy_v6.db')), 'dark');
    expect(s.outbox, isEmpty);
  });

  test('conversion of a very old database (salaries in "incomes")', () {
    final s = BudgetStore();
    s.replaceAllLocal(convertLegacy(_open('legacy_v2.db')));
    expect(s.categories(kind: 'income').map((c) => c.name), ['משכורת 1', 'משכורת 2']);
    expect(s.amount('2026-01', 'def_inc_1'), 1000000);
    expect(s.amount('2026-01', 'def_inc_2'), 500000);
    expect(s.amount('2026-02', 'def_inc_2'), 510000);
    expect(s.amount('2026-01', 'def_exp_01'), 440000);
    expect(s.items('2026-01', 'def_exp_05').single.note, 'לחם');
    expect(s.amount('2026-01', 'def_exp_05'), 5000);
  });

  test('import at startup: only once, never on top of existing data', () async {
    final dir = await Directory.systemTemp.createTemp('import');
    final s = BudgetStore(file: File('${dir.path}/budget.json'));
    expect(await importLegacyIfNeeded(s, source: File('test/fixtures/legacy_v6.db')), isTrue);
    expect(s.local['theme'], 'dark');
    expect(s.hasCategories, isTrue);
    expect(await importLegacyIfNeeded(s, source: File('test/fixtures/legacy_v6.db')), isFalse);

    final t = BudgetStore();
    t.ensureDefaults();
    expect(await importLegacyIfNeeded(t, source: File('test/fixtures/legacy_v6.db')), isFalse);
    expect(t.local['legacyImport'], 'skipped');

    final u = BudgetStore();
    expect(await importLegacyIfNeeded(u, source: File('${dir.path}/absent.db')), isFalse);
    await dir.delete(recursive: true);
  });
}
