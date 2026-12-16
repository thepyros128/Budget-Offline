import 'package:flutter/material.dart';

import '../export.dart';
import '../money.dart';
import '../search.dart';
import '../store.dart';
import '../texts.dart';
import 'calculator_page.dart';
import 'save_file.dart';
import 'search_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Displayed month, shared between the month view and the charts.
class MonthSelection extends ValueNotifier<(int, int)> {
  MonthSelection() : super(_start());

  static (int, int) _start() {
    final now = DateTime.now();
    return ymIndex(now.year, now.month) < ymIndex(firstYear, firstMonth) ? (firstYear, firstMonth) : (now.year, now.month);
  }

  void set(int y, int m) {
    if (ymIndex(y, m) < ymIndex(firstYear, firstMonth)) {
      y = firstYear;
      m = firstMonth;
    }
    value = (y, m);
  }

  void go(int delta) {
    final (y, m) = addMonths(value.$1, value.$2, delta);
    set(y, m);
  }

  void today() => value = _start();
}

/// ◀ month ▶ bar (at the top of the month view and the charts).
class MonthNavigator extends StatelessWidget {
  const MonthNavigator(this.sel, {super.key});
  final MonthSelection sel;

  Future<void> _pick(BuildContext context) async {
    var (y, m) = sel.value;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: HText(t('pick_month')),
          content: Row(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<int>(
              value: m,
              items: [for (var i = 1; i <= 12; i++) DropdownMenuItem(value: i, child: HText(months[i]!))],
              onChanged: (v) => set(() => m = v!),
            ),
            const SizedBox(width: 16),
            DropdownButton<int>(
              value: y,
              items: [for (var i = firstYear; i <= firstYear + 30; i++) DropdownMenuItem(value: i, child: Text('$i'))],
              onChanged: (v) => set(() => y = v!),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: HText(t('cancel'))),
            TextButton(
                onPressed: () {
                  sel.today();
                  Navigator.pop(c, false);
                },
                child: HText(t('today'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: HText(t('ok'))),
          ],
        ),
      ),
    );
    if (ok == true) sel.set(y, m);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<(int, int)>(
      valueListenable: sel,
      builder: (context, v, _) => Card(
        child: Row(children: [
          IconButton(onPressed: () => sel.go(-1), tooltip: t('prev'), icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: TextButton(
              onPressed: () => _pick(context),
              child: HText(monthLabel(v.$1, v.$2),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: p.accent)),
            ),
          ),
          IconButton(onPressed: () => sel.go(1), tooltip: t('next'), icon: const Icon(Icons.chevron_right)),
        ]),
      ),
    );
  }
}

class MonthView extends StatefulWidget {
  const MonthView({super.key, required this.store, required this.sel});
  final BudgetStore store;
  final MonthSelection sel;

  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<(int, int)>(
        valueListenable: widget.sel,
        builder: (context, v, _) => ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) => _MonthBody(
            store: widget.store,
            sel: widget.sel,
            year: v.$1,
            month: v.$2,
            search: _search,
            onSearch: (_) => setState(() {}),
          ),
        ),
      );
}

class _MonthBody extends StatelessWidget {
  const _MonthBody(
      {required this.store,
      required this.sel,
      required this.year,
      required this.month,
      required this.search,
      required this.onSearch});
  final BudgetStore store;
  final MonthSelection sel;
  final int year;
  final int month;
  final TextEditingController search;
  final ValueChanged<String> onSearch;

  /// A category is shown by the search if its name, its amount, or one of its
  /// purchases of the month (description, store, amount) matches.
  bool _matches(Category c, Map<String, int> values) {
    final q = search.text;
    if (q.trim().isEmpty) return true;
    final items = store.items(_ym, c.id);
    return matchesQuery(q, [c.name, for (final i in items) ...[i.displayNote, i.store]], [values[c.id]]) ||
        items.any((i) => matchesQuery(q, [c.name, i.displayNote, i.store], [i.agorot]));
  }

  String get _ym => ymKey(year, month);

  Future<void> _openCalculator(BuildContext context, Category c) async {
    FocusScope.of(context).unfocus();
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => CalculatorPage(store: store, year: year, month: month, category: c)));
  }

  Future<void> _transfer(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final tid = store.mainSavingsTab();
    if (tid == null) return;
    final cur = store.savingsAmounts(tid)[_ym];
    final available = store.totals(_ym).available;
    var text = cur == null ? '' : formatPlain(cur);
    while (context.mounted) {
      final res = await askText(context, t('to_savings_title', {'m': monthLabel(year, month)}),
          initial: text, message: t('to_savings_msg', {'a': formatAmount(available)}), number: true);
      if (res == null || !context.mounted) return;
      try {
        store.setSavingsAmount(tid, _ym, parseExpression(res));
        return;
      } on InvalidAmount {
        text = res;
        await info(context, t('invalid'));
      }
    }
  }

  Future<void> _export(BuildContext context) async {
    try {
      final bytes = exportMonth(store, year, month);
      final path = await saveOrShare(bytes, 'תקציב ${months[month]} $year.xlsx');
      if (path != null && context.mounted) await info(context, t('x_done', {'p': path}));
    } catch (e) {
      if (context.mounted) await info(context, '${t('x_failed')}$e');
    }
  }

  Future<void> _copyToNext(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final src = store.monthValues(_ym);
    final cats = store.categories().where((c) => !c.archived || src.containsKey(c.id)).toList();
    final checked = {for (final c in cats) c.id: !c.isIncome && src.containsKey(c.id)};
    final hasItems = cats.any((c) => store.itemCount(_ym, c.id) > 0);
    var count = 1;
    String rangeLabel(int n) {
      final (y1, m1) = addMonths(year, month, 1);
      if (n == 1) return monthLabel(y1, m1);
      final (y2, m2) = addMonths(year, month, n);
      return t('p_range', {'a': monthLabel(y1, m1), 'b': monthLabel(y2, m2)});
    }

    final go = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: HText(t('p_title')),
          content: SizedBox(
            width: 420,
            child: ListView(shrinkWrap: true, children: [
              Row(children: [
                Expanded(child: HText(t('p_months'), style: const TextStyle(fontWeight: FontWeight.w600))),
                DropdownButton<int>(
                  value: count,
                  items: [
                    for (var n = 1; n <= 12; n++)
                      DropdownMenuItem(value: n, child: HText(n == 1 ? t('p_month_1') : t('p_months_n', {'n': '$n'})))
                  ],
                  onChanged: (v) => set(() => count = v ?? 1),
                ),
              ]),
              const SizedBox(height: 6),
              HText(t('p_intro', {'a': monthLabel(year, month), 'b': rangeLabel(count)})),
              if (hasItems) Note(t('p_items_note')),
              for (final kind in ['income', 'expense']) ...[
                SectionTitle(kind == 'income' ? t('p_incomes') : t('p_expenses')),
                for (final cat in cats.where((x) => x.kind == kind))
                  CheckboxListTile(
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: checked[cat.id],
                    onChanged: src.containsKey(cat.id) ? (v) => set(() => checked[cat.id] = v ?? false) : null,
                    title: HText(cat.name),
                    subtitle: src.containsKey(cat.id) ? AmountText(src[cat.id]) : null,
                  ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: HText(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: HText(t('p_do'))),
          ],
        ),
      ),
    );
    if (go != true || !context.mounted) return;
    final todo = [for (final c in cats) if (checked[c.id] == true && src.containsKey(c.id)) c];
    if (todo.isEmpty) {
      await info(context, t('p_nothing'));
      return;
    }
    final targets = [for (var i = 1; i <= count; i++) addMonths(year, month, i)];
    final conflicts = <String>[];
    for (final (ty, tm) in targets) {
      final dst = ymKey(ty, tm);
      for (final c in todo) {
        final cur = store.amount(dst, c.id);
        if (cur != null && cur != src[c.id]) {
          conflicts.add('• ${count > 1 ? '${monthLabel(ty, tm)} – ' : ''}${c.name}: ${formatAmount(cur)}');
        }
      }
    }
    var replace = true;
    if (conflicts.isNotEmpty) {
      var list = conflicts.take(10).join('\n');
      if (conflicts.length > 10) list += '\n${t('p_more', {'n': '${conflicts.length - 10}'})}';
      if (!context.mounted) return;
      final ans = await ask(context, t('p_conflict', {'b': rangeLabel(count), 'items': list}),
          [('cancel', t('cancel')), ('keep', t('p_keep')), ('replace', t('p_replace'))]);
      if (ans == null || ans == 'cancel') return;
      replace = ans == 'replace';
    }
    var n = 0;
    for (final (ty, tm) in targets) {
      final dst = ymKey(ty, tm);
      for (final c in todo) {
        final cur = store.amount(dst, c.id);
        if (cur == src[c.id]) continue;
        if (cur != null && !replace) continue;
        store.setAmountDirect(dst, c.id, src[c.id], notify: false);
        n++;
      }
    }
    store.notifyChanged();
    if (context.mounted) toast(context, t('p_done', {'n': '$n', 'b': rangeLabel(count)}));
  }

  Future<void> _clear(BuildContext context, Category c) async {
    FocusScope.of(context).unfocus();
    final a = store.amount(_ym, c.id);
    if (!await confirmDelete(context, t('del_amount_q', {'c': c.name, 'a': formatAmount(a)}))) return;
    if (!context.mounted) return;
    final snap = store.clearAmount(_ym, c.id);
    final ym = _ym;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: HText(t('del_done', {'c': c.name})),
        action: SnackBarAction(label: t('undo'), onPressed: () => store.restoreAmount(ym, c.id, snap)),
      ));
  }

  Widget _row(BuildContext context, Category c) {
    final n = store.itemCount(_ym, c.id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: HText(c.name + (c.archived ? t('archived_suffix') : ''))),
        SizedBox(
          width: 150,
          child: AmountField(
              key: ValueKey('${_ym}_${c.id}'),
              store: store,
              ym: _ym,
              categoryId: c.id,
              onOpenCalculator: () => _openCalculator(context, c)),
        ),
        IconButton(
          tooltip: t('calc'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _openCalculator(context, c),
          icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.calculate_outlined)),
        ),
        // trash can: clears the amount in one go (can be undone for a few seconds)
        IconButton(
          tooltip: t('del_amount'),
          visualDensity: VisualDensity.compact,
          onPressed: store.amount(_ym, c.id) == null ? null : () => _clear(context, c),
          icon: const Icon(Icons.delete_outline),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final values = store.monthValues(_ym);
    final tot = store.totals(_ym);
    bool show(Category c) => (!c.archived || values.containsKey(c.id)) && _matches(c, values);
    final searching = search.text.trim().isNotEmpty;
    final tid = store.mainSavingsTab(create: false);
    final moved = tid == null ? null : store.savingsAmounts(tid)[_ym];
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          MonthNavigator(sel),
          SearchBox(controller: search, onChanged: onSearch),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.manage_search),
              label: HText(t('s_all')),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => SearchPage(store: store, sel: sel, initial: search.text.trim()))),
            ),
          ),
          if (searching &&
              !store.categories().any((c) => (!c.archived || values.containsKey(c.id)) && _matches(c, values)))
            Note(t('s_none')),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AmountLine(store.label('total_income'), tot.income),
              AmountLine(store.label('total_expenses'), tot.expenses),
              const Divider(height: 14),
              AmountLine(store.label('available'), tot.available, colored: true, bold: true, big: true),
              const SizedBox(height: 8),
              Row(children: [
                FilledButton.tonalIcon(
                  onPressed: () => _transfer(context),
                  icon: const Icon(Icons.savings_outlined),
                  label: HText(t('btn_to_savings')),
                ),
                const SizedBox(width: 12),
                if (moved != null)
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      HText(t('to_savings_done', {'a': formatAmount(moved)}),
                          style: TextStyle(fontSize: 12, color: p.muted)),
                      HText(t('to_savings_left', {'a': formatAmount(tot.available - moved)}),
                          style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
              ]),
            ]),
          ),
          Note(t('available_note')),
          SectionTitle(store.label('incomes_title')),
          for (final c in store.categories(kind: 'income').where(show)) _row(context, c),
          SectionTitle(store.label('expenses_title')),
          for (final c in store.categories(kind: 'expense').where(show)) _row(context, c),
          const SizedBox(height: 8),
          Note(t('plus_hint')),
          Note(t('once_note')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: () => _copyToNext(context),
                icon: const Icon(Icons.copy_all_outlined),
                label: HText(t('m_copy'))),
            OutlinedButton.icon(
                onPressed: () => _export(context),
                icon: const Icon(Icons.file_download_outlined),
                label: HText(t('m_export_month'))),
          ]),
        ],
      ),
    );
  }
}
