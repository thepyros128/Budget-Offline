import 'package:flutter/material.dart';

import '../search.dart';
import '../store.dart';
import '../texts.dart';
import 'calculator_page.dart';
import 'month_page.dart';
import 'tabs_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Search through all the months and all the tabs. A result opens the place where
/// it is: the calculator of the month (and the store), the month, or the tab.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.store, required this.sel, this.initial = ''});
  final BudgetStore store;
  final MonthSelection sel;
  final String initial;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _q = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  (int, int)? _ymParts(String ym) {
    final p = ym.split('-');
    if (p.length != 2) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    return y == null || m == null ? null : (y, m);
  }

  void _open(SearchHit h) {
    final st = widget.store;
    switch (h.kind) {
      case HitKind.purchase:
        final c = st.categoryById(h.categoryId);
        final ym = _ymParts(h.ym);
        if (c == null || ym == null) return;
        // "קניות": straight to the store's page; other categories: their calculator
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CalculatorPage(
                store: st,
                year: ym.$1,
                month: ym.$2,
                category: c,
                storeName: st.isShoppingCategory(c) ? h.store : null),
          ),
        );
      case HitKind.amount:
        final ym = _ymParts(h.ym);
        if (ym == null) return;
        widget.sel.set(ym.$1, ym.$2);
        Navigator.pop(context);
      case HitKind.tabRow:
      case HitKind.savings:
        Navigator.push(context, MaterialPageRoute(builder: (_) => TabPage(store: st, tabId: h.tabId)));
    }
  }

  Widget _hit(BuildContext context, SearchHit h) {
    final p = pal(context);
    final when = h.date != null && h.date!.length == 10
        ? '${h.date!.substring(8, 10)}/${h.date!.substring(5, 7)}/${h.date!.substring(0, 4)}'
        : (h.ym.isEmpty ? t('s_no_date') : monthLabelOf(h.ym));
    final icon = switch (h.kind) {
      HitKind.purchase => h.store.isNotEmpty ? Icons.storefront_outlined : Icons.calculate_outlined,
      HitKind.amount => Icons.payments_outlined,
      HitKind.tabRow => Icons.receipt_long_outlined,
      HitKind.savings => Icons.savings_outlined,
    };
    final title = [
      if (h.store.isNotEmpty) h.store,
      if (h.text.isNotEmpty) h.text,
      if (h.kind == HitKind.amount) t('s_amount'),
      if (h.kind == HitKind.savings) h.place,
    ].join(' – ');
    return Card(
      child: ListTile(
        onTap: () => _open(h),
        leading: CircleAvatar(backgroundColor: p.soft, foregroundColor: p.accent, child: Icon(icon)),
        title: HText(title.isEmpty ? h.place : title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: HText('${h.place} · $when', style: TextStyle(color: p.muted, fontSize: 12)),
        trailing: AmountText(h.agorot, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: HText(t('s_all_title'))),
        body: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final hits = searchAll(widget.store, _q.text);
            final searching = _q.text.trim().isNotEmpty;
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
              children: [
                SearchBox(controller: _q, onChanged: (_) => setState(() {})),
                if (!searching) Note(t('s_all_intro')),
                if (searching) Note(hits.isEmpty ? t('s_none') : t('s_n', {'n': '${hits.length}'})),
                for (final h in hits.take(300)) _hit(context, h),
              ],
            );
          },
        ),
      );
}
