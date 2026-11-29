import 'package:flutter/material.dart';

import '../store.dart';
import '../texts.dart';
import 'charts.dart';
import 'month_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Onglet « גרפים » : deux vues, חודשי (le mois choisi) et שנתי (l'année civile).
/// Seuls les montants de la vue du mois sont utilisés : les onglets
/// (חיסכון, ריהוט הבית, ...) ne sont jamais comptés.
class ChartsView extends StatelessWidget {
  const ChartsView({super.key, required this.store, required this.sel});
  final BudgetStore store;
  final MonthSelection sel;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<(int, int)>(
        valueListenable: sel,
        builder: (context, v, _) => ListenableBuilder(
          listenable: store,
          builder: (context, _) => _ChartsBody(store: store, sel: sel, year: v.$1, month: v.$2),
        ),
      );
}

class _ChartsBody extends StatelessWidget {
  const _ChartsBody({required this.store, required this.sel, required this.year, required this.month});
  final BudgetStore store;
  final MonthSelection sel;
  final int year;
  final int month;

  bool get _yearly => store.local['chartMode'] == 'year';

  /// Dépenses par catégorie (montants positifs), triées de la plus grande à la plus petite.
  List<(String, int, Color)> _byCategory(Pal p, List<String> yms) {
    final sums = <String, int>{};
    for (final ym in yms) {
      store.monthValues(ym).forEach((k, v) => sums[k] = (sums[k] ?? 0) + v);
    }
    final list = [
      for (final c in store.categories())
        if (!c.isIncome && (sums[c.id] ?? 0) > 0) (c.name, sums[c.id]!)
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (var i = 0; i < list.length; i++) (list[i].$1, list[i].$2, p.chart[i % p.chart.length])];
  }

  Widget _categoryCard(String title, List<(String, int, Color)> items, String empty, Pal p) => Panel(
        title: title,
        child: items.isEmpty
            ? HText(empty, style: TextStyle(color: p.muted))
            : Column(children: [
                Center(child: DonutChart(items, centerTitle: t('ch_total'))),
                const SizedBox(height: 14),
                HBarList(items),
              ]),
      );

  Widget _yearNavigator(BuildContext context, Pal p) => Card(
        child: Row(children: [
          IconButton(
              onPressed: () => sel.set(year - 1, month), tooltip: t('ch_prev_year'), icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Center(
              child: Text('$year', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: p.accent)),
            ),
          ),
          IconButton(
              onPressed: () => sel.set(year + 1, month), tooltip: t('ch_next_year'), icon: const Icon(Icons.chevron_right)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final yearly = _yearly;
    final children = <Widget>[
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: false, label: HText(t('ch_monthly')), icon: const Icon(Icons.calendar_view_month)),
          ButtonSegment(value: true, label: HText(t('ch_yearly')), icon: const Icon(Icons.calendar_today)),
        ],
        selected: {yearly},
        onSelectionChanged: (v) => store.setLocal('chartMode', v.first ? 'year' : 'month'),
      ),
      const SizedBox(height: 8),
    ];

    if (!yearly) {
      final ym = ymKey(year, month);
      final tot = store.totals(ym);
      children.addAll([
        MonthNavigator(sel),
        Note(t('ch_only_budget')),
        _categoryCard(t('ch_by_cat_month', {'m': monthLabel(year, month)}), _byCategory(p, [ym]), t('ch_no_exp'), p),
        Panel(
          title: t('ch_month_summary', {'m': monthLabel(year, month)}),
          child: HBarList([
            (store.label('total_income'), tot.income, p.income),
            (store.label('total_expenses'), tot.expenses, p.expense),
            (store.label('available'), tot.available, tot.available < 0 ? p.red : p.accent),
          ]),
        ),
      ]);
    } else {
      final ms = [for (var m = 1; m <= 12; m++) (year, m)];
      final yms = [for (final (y, m) in ms) ymKey(y, m)];
      final tots = [for (final ym in yms) store.totals(ym)];
      final live = store.categories().where((c) => !c.archived).toList();
      final savedId = store.local['chartCat'] as String?;
      final chosen = live.where((c) => c.id == savedId).firstOrNull ??
          live.where((c) => !c.isIncome).firstOrNull ??
          live.firstOrNull;
      children.addAll([
        _yearNavigator(context, p),
        Note(t('ch_only_budget')),
        _categoryCard(t('ch_by_cat_year', {'y': '$year'}), _byCategory(p, yms), t('ch_no_exp_year'), p),
        Panel(
          title: t('ch_year_months', {'y': '$year'}),
          child: ColumnsChart(
            labels: [for (final (y, m) in ms) shortMonth(y, m)],
            series: [
              (t('ch_income'), [for (final x in tots) x.income], p.income),
              (t('ch_expenses'), [for (final x in tots) x.expenses], p.expense),
            ],
            line: (t('ch_available'), [for (final x in tots) x.available], p.accent),
          ),
        ),
        if (chosen != null)
          Panel(
            title: t('ch_cat_time'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DropdownButton<String>(
                isExpanded: true,
                value: chosen.id,
                items: [for (final c in live) DropdownMenuItem(value: c.id, child: HText(c.name))],
                onChanged: (id) => store.setLocal('chartCat', id),
              ),
              const SizedBox(height: 8),
              ColumnsChart(
                labels: [for (final (y, m) in ms) shortMonth(y, m)],
                series: [
                  (chosen.name, [for (final ym in yms) store.amount(ym, chosen.id) ?? 0],
                      chosen.isIncome ? p.income : p.chart.first),
                ],
                height: 190,
              ),
            ]),
          ),
      ]);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: children);
  }
}
