/// Exports Excel. Les onglets mensuels suivent le format de la version PC 1.4
/// (« <mois> <année> », colonne A = libellé, colonne B = montant, sections
/// « משכורות נטו שהתקבלו » et « הוצאות »), pour pouvoir y être réimportés.
library;

import 'dart:typed_data';

import 'money.dart';
import 'store.dart';
import 'texts.dart';
import 'xlsx.dart';

XCell _m(int? agorot, {bool bold = false}) => XCell(agorot == null ? null : toDecimal(agorot), money: true, bold: bold);

XSheet monthSheet(BudgetStore s, int year, int month) {
  final ym = ymKey(year, month);
  final sh = XSheet(monthLabel(year, month));
  final tot = s.totals(ym);
  final values = s.monthValues(ym);
  sh.add([XCell('$appName – ${monthLabel(year, month)}', bold: true)]);
  sh.blank();
  sh.add([const XCell('סיכום חודשי', header: true), const XCell('סכום (₪)', header: true)]);
  sh.add([XCell(s.label('total_income'), bold: true), _m(tot.income, bold: true)]);
  sh.add([XCell(s.label('total_expenses'), bold: true), _m(tot.expenses, bold: true)]);
  sh.add([XCell(s.label('available'), bold: true), _m(tot.available, bold: true)]);
  sh.blank();
  // Titres de section fixes : ce sont eux que l'import de la version PC reconnaît.
  sh.add([const XCell('משכורות נטו שהתקבלו', header: true), const XCell('סכום', header: true)]);
  for (final c in s.categories(kind: 'income')) {
    if (c.archived && !values.containsKey(c.id)) continue;
    sh.add([XCell(c.name), _m(values[c.id])]);
  }
  sh.blank();
  sh.add([const XCell('הוצאות', header: true), const XCell('סכום', header: true)]);
  for (final c in s.categories(kind: 'expense')) {
    if (c.archived && !values.containsKey(c.id)) continue;
    sh.add([XCell(c.name), _m(values[c.id])]);
  }
  sh.blank();
  sh.add([XCell(t('available_note'))]);
  return sh;
}

XSheet? itemsSheet(BudgetStore s, List<(int, int)> months) {
  final sh = XSheet('פירוט רכישות', widths: const [16, 24, 8, 30, 18]);
  sh.add([const XCell('חודש', header: true), const XCell('קטגוריה', header: true), const XCell('יום', header: true),
    const XCell('חנות / תיאור', header: true), const XCell('סכום', header: true)]);
  var any = false;
  for (final (y, m) in months) {
    final ym = ymKey(y, m);
    for (final c in s.categories()) {
      for (final it in s.items(ym, c.id)) {
        any = true;
        sh.add([XCell(monthLabel(y, m)), XCell(c.name), XCell(it.day), XCell(it.note), _m(it.agorot)]);
      }
    }
  }
  return any ? sh : null;
}

XSheet summarySheet(BudgetStore s, List<(int, int)> months, String title) {
  final inc = s.categories(kind: 'income');
  final widths = <double>[18, for (final _ in inc) 18, 18, 18, 20];
  final sh = XSheet(t('a_title'), widths: widths);
  sh.add([XCell('$appName – ${t('a_title')}', bold: true)]);
  sh.add([XCell(title, bold: true)]);
  sh.add([XCell(t('a_note'))]);
  sh.blank();
  sh.add([
    const XCell('חודש', header: true),
    for (final c in inc) XCell(c.name, header: true),
    XCell(s.label('total_income'), header: true),
    XCell(s.label('total_expenses'), header: true),
    XCell(s.label('available'), header: true),
  ]);
  final sums = <String, int>{};
  var ti = 0, te = 0;
  for (final (y, m) in months) {
    final ym = ymKey(y, m);
    final v = s.monthValues(ym);
    final tot = s.totals(ym);
    ti += tot.income;
    te += tot.expenses;
    v.forEach((k, a) => sums[k] = (sums[k] ?? 0) + a);
    sh.add([XCell(monthLabel(y, m)), for (final c in inc) _m(v[c.id] ?? 0), _m(tot.income), _m(tot.expenses),
      _m(tot.available)]);
  }
  sh.add([XCell(t('a_total'), header: true), for (final c in inc) _m(sums[c.id] ?? 0, bold: true),
    _m(ti, bold: true), _m(te, bold: true), _m(ti - te, bold: true)]);
  sh.blank();
  sh.add([XCell(t('a_by_cat'), bold: true)]);
  for (final c in s.categories(kind: 'expense')) {
    if (c.archived && !sums.containsKey(c.id)) continue;
    sh.add([XCell(c.name), _m(sums[c.id] ?? 0)]);
  }
  sh.add([XCell(s.label('total_expenses'), header: true), _m(te, bold: true)]);
  return sh;
}

Uint8List exportMonth(BudgetStore s, int year, int month) {
  final sheets = [monthSheet(s, year, month)];
  final it = itemsSheet(s, [(year, month)]);
  if (it != null) sheets.add(it);
  return buildXlsx(sheets);
}

/// Bilan + un onglet par mois (réimportable dans la version PC 1.4).
Uint8List exportPeriod(BudgetStore s, List<(int, int)> months, String title) {
  final sheets = [summarySheet(s, months, title), for (final (y, m) in months) monthSheet(s, y, m)];
  final it = itemsSheet(s, months);
  if (it != null) sheets.add(it);
  return buildXlsx(sheets);
}

/// Export d'un onglet supplémentaire (épargne ou liste).
Uint8List exportTab(BudgetStore s, String tabId, (int, int) until) {
  final tab = s.tab(tabId);
  if (tab == null) return buildXlsx([XSheet('-')]);
  final XSheet sh;
  if (tab.isSavings) {
    final (rows, tot) = s.savingsTable(tabId, until);
    final inc = tab.includeAvailable;
    sh = XSheet(tab.name, widths: [18, if (inc) 18, 18, 18]);
    sh.add([XCell('$appName – ${tab.name}', bold: true)]);
    sh.blank();
    sh.add([XCell(t('start_amount'), bold: true), _m(tot.start)]);
    sh.blank();
    sh.add([const XCell('חודש', header: true), if (inc) XCell(t('col_available_month'), header: true),
      XCell(t('col_saved'), header: true), XCell(t('col_cumulative'), header: true)]);
    for (final r in rows) {
      sh.add([XCell(monthLabel(r.year, r.month)), if (inc) _m(r.available), _m(r.saved), _m(r.cumulative)]);
    }
    sh.add([XCell(t('a_total'), header: true), if (inc) _m(tot.available, bold: true), _m(tot.saved, bold: true),
      _m(tot.cumulative, bold: true)]);
  } else {
    final sum = s.listSummary(tabId);
    sh = XSheet(tab.name, widths: const [16, 34, 12, 18]);
    sh.add([XCell('$appName – ${tab.name}', bold: true)]);
    sh.blank();
    sh.add([XCell(t('start_amount'), bold: true), _m(sum.start)]);
    sh.add([XCell(t('list_total_in'), bold: true), _m(sum.inn)]);
    sh.add([XCell(t('list_total_out'), bold: true), _m(sum.out)]);
    sh.add([XCell(t('list_balance'), bold: true), _m(sum.balance, bold: true)]);
    sh.blank();
    sh.add([XCell(t('col_date'), header: true), XCell(t('col_desc'), header: true),
      const XCell('סוג', header: true), XCell(t('col_amount'), header: true)]);
    for (final r in s.listRows(tabId)) {
      sh.add([XCell(showDate(r.date)), XCell(r.note), XCell(r.isIn ? t('dir_in') : t('dir_out')), _m(r.agorot)]);
    }
  }
  return buildXlsx([sh]);
}
