import 'dart:io';

import 'package:budget_mobile/export.dart';
import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('crc32 connu', () {
    expect(crc32('123456789'.codeUnits), 0xCBF43926);
  });

  test('export Excel (fichier gardé pour vérification)', () async {
    final s = BudgetStore()..ensureDefaults();
    String id(String n) => s.categories().firstWhere((c) => c.name == n).id;
    s.setAmount('2026-12', id('משכורת 1'), 1000000);
    s.setAmount('2026-12', id('שכירות'), 350000);
    s.addItem('2026-12', id('קניות'), 120050, day: 3, note: 'שופרסל & <test>');
    s.addItem('2027-01', id('ChatGPT'), 7550);
    final month = exportMonth(s, 2026, 12);
    final period = exportPeriod(s, [(2026, 12), (2027, 1)], 'דצמבר 2026 עד ינואר 2027');
    expect(month.sublist(0, 2), [0x50, 0x4B]);
    await Directory('ci-out').create(recursive: true);
    await File('ci-out/export_mois.xlsx').writeAsBytes(month);
    await File('ci-out/export_periode.xlsx').writeAsBytes(period);
  });
}
