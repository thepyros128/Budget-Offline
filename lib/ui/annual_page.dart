import 'package:flutter/material.dart';

import '../export.dart';
import '../store.dart';
import '../texts.dart';
import 'charts.dart';
import 'save_file.dart';
import 'theme.dart';
import 'widgets.dart';

/// Summary over a calendar year or over 12 months starting from a chosen month.
class AnnualView extends StatefulWidget {
  const AnnualView({super.key, required this.store});
  final BudgetStore store;

  @override
  State<AnnualView> createState() => _AnnualViewState();
}

class _AnnualViewState extends State<AnnualView> {
  String _mode = 'period';
  int _year = firstYear + 1;
  int _startYear = firstYear;
  int _startMonth = firstMonth;

  List<(int, int)> get _months => _mode == 'calendar'
      ? [for (var m = 1; m <= 12; m++) (_year, m)]
      : [for (var i = 0; i < 12; i++) addMonths(_startYear, _startMonth, i)];

  String get _title {
    final ms = _months;
    return t('a_period_label', {'a': monthLabel(ms.first.$1, ms.first.$2), 'b': monthLabel(ms.last.$1, ms.last.$2)});
  }

  Future<void> _export() async {
    try {
      final bytes = exportPeriod(widget.store, _months, _title);
      final a = _months.first, b = _months.last;
      final path = await saveOrShare(bytes, 'סיכום ${months[a.$2]} ${a.$1} - ${months[b.$2]} ${b.$1}.xlsx');
      if (path != null && mounted) await info(context, t('x_done', {'p': path}));
    } catch (e) {
      if (mounted) await info(context, '${t('x_failed')}$e');
    }
  }

  DropdownButton<int> _yearPicker(int value, ValueChanged<int> onChanged) => DropdownButton<int>(
        value: value,
        items: [for (var y = firstYear; y <= firstYear + 30; y++) DropdownMenuItem(value: y, child: Text('$y'))],
        onChanged: (v) => onChanged(v!),
      );

  Widget _line(String label, int value, {bool colored = false, bool isBold = false}) =>
      AmountLine(label, value, colored: colored, bold: isBold);

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final p = pal(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final ms = _months;
        final incs = s.categories(kind: 'income');
        final sums = <String, int>{};
        var ti = 0, te = 0;
        final tots = <MonthTotals>[];
        final cards = <Widget>[];
        for (final (y, m) in ms) {
          final ym = ymKey(y, m);
          final v = s.monthValues(ym);
          final tot = s.totals(ym);
          tots.add(tot);
          ti += tot.income;
          te += tot.expenses;
          v.forEach((k, a) => sums[k] = (sums[k] ?? 0) + a);
          cards.add(Panel(
            title: monthLabel(y, m),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final c in incs)
                if (!c.archived || v.containsKey(c.id)) _line(c.name, v[c.id] ?? 0),
              _line(s.label('total_income'), tot.income),
              _line(s.label('total_expenses'), tot.expenses),
              _line(s.label('available'), tot.available, colored: true, isBold: true),
            ]),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'calendar', label: HText(t('a_calendar'))),
                ButtonSegment(value: 'period', label: HText(t('a_period'))),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            const SizedBox(height: 8),
            if (_mode == 'calendar')
              Row(children: [_yearPicker(_year, (v) => setState(() => _year = v))])
            else
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                HText(t('a_from')),
                DropdownButton<int>(
                  value: _startMonth,
                  items: [for (var i = 1; i <= 12; i++) DropdownMenuItem(value: i, child: HText(months[i]!))],
                  onChanged: (v) => setState(() => _startMonth = v!),
                ),
                _yearPicker(_startYear, (v) => setState(() => _startYear = v)),
              ]),
            HText(_title, style: Theme.of(context).textTheme.titleMedium),
            Note(t('a_note')),
            Panel(
              title: t('ch_period'),
              child: ColumnsChart(
                labels: [for (final (y, m) in ms) shortMonth(y, m)],
                series: [
                  (t('ch_income'), [for (final x in tots) x.income], p.income),
                  (t('ch_expenses'), [for (final x in tots) x.expenses], p.expense),
                ],
                line: (t('ch_available'), [for (final x in tots) x.available], p.accent),
              ),
            ),
            Panel(
              title: t('a_total'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final c in incs)
                  if (!c.archived || sums.containsKey(c.id)) _line(c.name, sums[c.id] ?? 0),
                _line(s.label('total_income'), ti),
                _line(s.label('total_expenses'), te),
                _line(s.label('available'), ti - te, colored: true, isBold: true),
              ]),
            ),
            ...cards,
            Panel(
              title: t('a_by_cat'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final c in s.categories(kind: 'expense'))
                  if (!c.archived || sums.containsKey(c.id)) _line(c.name, sums[c.id] ?? 0),
                _line(s.label('total_expenses'), te, isBold: true),
              ]),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                  onPressed: _export, icon: const Icon(Icons.file_download_outlined), label: HText(t('m_export_period'))),
            ),
          ],
        );
      },
    );
  }
}
