import 'package:flutter/material.dart';

import '../money.dart';
import '../search.dart';
import '../store.dart';
import '../texts.dart';
import 'theme.dart';
import 'widgets.dart';

/// מחשבון of a category for one month.
/// For "קניות" only, it is organized by stores:
/// - without [storeName]: the list of stores with the month's amount for each;
/// - with [storeName]: the purchases made in that store ('' = purchases with no store).
/// The other categories keep the simple list of purchases.
class CalculatorPage extends StatefulWidget {
  const CalculatorPage(
      {super.key, required this.store, required this.year, required this.month, required this.category, this.storeName});
  final BudgetStore store;
  final int year;
  final int month;
  final Category category;
  final String? storeName;

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  final _note = TextEditingController();
  final _amount = TextEditingController();
  final _store = TextEditingController();
  final _storeFocus = FocusNode();
  final _search = TextEditingController();
  int? _day;
  String? _editId;
  String? _error;

  BudgetStore get st => widget.store;
  String get _ym => ymKey(widget.year, widget.month);
  int get _days => DateTime(widget.year, widget.month + 1, 0).day;
  bool get _byStore => st.isShoppingCategory(widget.category);
  bool get _inStore => widget.storeName != null;

  @override
  void initState() {
    super.initState();
    if (!_inStore) st.prepareCalculator(_ym, widget.category.id);
    final now = DateTime.now();
    if (now.year == widget.year && now.month == widget.month) _day = now.day;
  }

  @override
  void dispose() {
    _note.dispose();
    _amount.dispose();
    _store.dispose();
    _storeFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _submit() {
    int? v;
    try {
      v = parseExpression(_amount.text);
    } on InvalidAmount {
      setState(() => _error = t('invalid'));
      return;
    }
    if (v == null) {
      setState(() => _error = t('c_need_amount'));
      return;
    }
    final storeName = !_byStore ? '' : (_inStore ? widget.storeName! : _store.text.trim());
    if (storeName.isNotEmpty) st.addStore(storeName); // a new store is added to the list
    if (_editId == null) {
      st.addItem(_ym, widget.category.id, v, day: _day, note: _note.text, store: storeName);
    } else {
      st.updateItem(_editId!, v, day: _day, note: _note.text, store: _byStore ? storeName : null);
    }
    setState(() {
      _editId = null;
      _error = null;
      _note.clear();
      _amount.clear();
    });
  }

  void _edit(Item it) => setState(() {
        _editId = it.id;
        _day = it.day;
        _note.text = it.displayNote;
        _store.text = it.store;
        _amount.text = formatPlain(it.agorot);
        _error = null;
      });

  bool _match(Item it) => matchesQuery(_search.text, [it.displayNote, it.store], [it.agorot]);

  Future<void> _delete(Item it) async {
    final what = [it.displayNote, it.store].where((x) => x.isNotEmpty).join(' – ');
    if (await confirmDelete(context, t('c_delete_q', {'a': formatAmount(it.agorot)}) + (what.isEmpty ? '' : '\n$what'))) {
      st.deleteItem(it.id);
      if (_editId == it.id) setState(() => _editId = null);
    }
  }

  // ------------------------------------------------------------ stores
  Future<void> _addStore() async {
    final name = await askText(context, t('c_add_store'), hint: t('c_store_name'));
    if (name == null || name.trim().isEmpty || !mounted) return;
    if (!st.addStore(name)) await info(context, t('c_store_exists'));
  }

  Future<void> _storeMenu(String name, String action) async {
    switch (action) {
      case 'rename':
        final n = await askText(context, t('c_rename_store'), initial: name, message: t('c_rename_store_msg'));
        if (n != null && n.trim().isNotEmpty && n.trim() != name) st.renameStore(name, n);
      case 'remove':
        if (await confirm(context, t('c_remove_store_q', {'s': name}))) st.removeStore(name);
    }
  }

  void _openStore(String name) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CalculatorPage(
            store: st, year: widget.year, month: widget.month, category: widget.category, storeName: name),
      ),
    );
  }

  /// "חנות" field: suggests the stores in the list, or a newly typed name.
  Widget _storeField(BuildContext context) => RawAutocomplete<String>(
        textEditingController: _store,
        focusNode: _storeFocus,
        optionsBuilder: (v) {
          final q = v.text.trim();
          final all = st.knownStores();
          return q.isEmpty ? all : all.where((s) => s.contains(q) && s != q);
        },
        fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
          controller: controller,
          focusNode: focus,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
          decoration: InputDecoration(
            isDense: true,
            labelText: t('c_store'),
            prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
            border: const OutlineInputBorder(),
          ),
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.bottomLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220, maxWidth: 260),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final o in options) ListTile(dense: true, title: HText(o), onTap: () => onSelected(o)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _noteField() => TextField(
        controller: _note,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
        decoration: InputDecoration(isDense: true, labelText: t('c_note'), border: const OutlineInputBorder()),
      );

  Widget _itemCard(BuildContext context, Item it) {
    final p = pal(context);
    return Card(
      child: ListTile(
        leading: SizedBox(
          width: 48,
          child: Text(it.day == null ? '—' : '${it.day}/${widget.month}', textDirection: TextDirection.ltr),
        ),
        title: it.displayNote.isEmpty ? null : HText(it.displayNote),
        subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, children: [
          AmountText(it.agorot, style: const TextStyle(fontWeight: FontWeight.bold)),
          if (it.fromCourses)
            Tooltip(message: t('c_from_courses'), child: Icon(Icons.shopping_cart_outlined, size: 16, color: p.muted)),
        ]),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(Icons.edit), tooltip: t('c_edit'), onPressed: () => _edit(it)),
          IconButton(icon: const Icon(Icons.delete_outline), tooltip: t('c_delete'), onPressed: () => _delete(it)),
        ]),
      ),
    );
  }

  Widget _storeCard(BuildContext context, String name, List<Item> its) {
    final p = pal(context);
    final total = its.fold<int>(0, (s, i) => s + i.agorot);
    final isNone = name.isEmpty;
    return Card(
      child: ListTile(
        onTap: () => _openStore(name),
        leading: CircleAvatar(
          backgroundColor: p.soft,
          foregroundColor: p.accent,
          child: Icon(isNone ? Icons.receipt_long_outlined : Icons.storefront_outlined),
        ),
        title: HText(isNone ? t('c_no_store') : name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: HText(t('c_n_purchases', {'n': '${its.length}'}), style: TextStyle(color: p.muted, fontSize: 12)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          AmountText(total, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          if (!isNone)
            PopupMenuButton<String>(
              onSelected: (a) => _storeMenu(name, a),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'rename', child: HText(t('c_rename_store'))),
                PopupMenuItem(value: 'remove', child: HText(t('c_remove_store'))),
              ],
            )
          else
            const SizedBox(width: 48),
        ]),
      ),
    );
  }

  List<Widget> _storesList(BuildContext context, List<Item> items) {
    final q = _search.text;
    // a store is shown by the search if its name, or one of its purchases, matches
    bool show(String name, List<Item> its) =>
        matchesQuery(q, [name]) || its.any(_match);
    final stores = st.storesFor(_ym, widget.category.id).where((s) => show(s, items.where((i) => i.store == s).toList()));
    final noStore = items.where((i) => i.store.isEmpty).toList();
    final showNone = noStore.isNotEmpty && show(t('c_no_store'), noStore);
    return [
      SectionTitle(t('c_stores')),
      Note(t('c_stores_hint')),
      SearchBox(controller: _search, onChanged: (_) => setState(() {})),
      if (q.trim().isNotEmpty && stores.isEmpty && !showNone) Note(t('s_none')),
      for (final s in stores) _storeCard(context, s, items.where((i) => i.store == s).toList()),
      if (showNone) _storeCard(context, '', noStore),
      const SizedBox(height: 6),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
            onPressed: _addStore, icon: const Icon(Icons.add_business_outlined), label: HText(t('c_add_store'))),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.category.name;
    final title = _inStore
        ? '${widget.storeName!.isEmpty ? t('c_no_store') : widget.storeName!} – $name'
        : '${t('calc')} – $name';
    // form: the "חנות" field only on the stores screen of "קניות"
    final withStoreField = _byStore && !_inStore;
    return Scaffold(
      appBar: AppBar(title: HText(title)),
      body: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final all = st.items(_ym, widget.category.id);
          final items = _inStore ? all.where((i) => i.store == widget.storeName).toList() : all;
          final total = items.fold<int>(0, (s, i) => s + i.agorot);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    HText(monthLabel(widget.year, widget.month), style: Theme.of(context).textTheme.titleMedium),
                    if (!_inStore) Note(t('c_intro', {'c': name})),
                    if (_byStore && !_inStore)
                      ..._storesList(context, items)
                    else ...[
                      if (items.isEmpty)
                        Padding(
                            padding: const EdgeInsets.all(16),
                            child: HText(_inStore ? t('c_store_empty') : t('c_empty')))
                      else ...[
                        SearchBox(controller: _search, onChanged: (_) => setState(() {})),
                        if (_search.text.trim().isNotEmpty && !items.any(_match)) Note(t('s_none')),
                      ],
                      for (final it in items.where(_match)) _itemCard(context, it),
                    ],
                  ],
                ),
              ),
              Material(
                elevation: 8,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          HText('${t('c_total')}: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                          AmountText(total, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          if (items.isNotEmpty)
                            HText(t('n_items', {'n': '${items.length}'}), style: TextStyle(color: pal(context).muted)),
                        ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          DropdownButton<int?>(
                            value: _day,
                            hint: HText(t('c_day')),
                            items: [
                              DropdownMenuItem<int?>(value: null, child: HText(t('c_no_day'))),
                              for (var d = 1; d <= _days; d++) DropdownMenuItem<int?>(value: d, child: Text('$d')),
                            ],
                            onChanged: (v) => setState(() => _day = v),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: withStoreField ? _storeField(context) : _noteField()),
                        ]),
                        if (withStoreField) ...[const SizedBox(height: 8), _noteField()],
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                            child: TextField(
                              controller: _amount,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                              textDirection: TextDirection.ltr,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                  isDense: true,
                                  labelText: t('c_amount'),
                                  suffixText: '₪',
                                  errorText: _error,
                                  border: const OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                              onPressed: _submit, child: HText(_editId == null ? t('c_add') : t('c_save_edit'))),
                          if (_editId != null)
                            TextButton(
                                onPressed: () => setState(() {
                                      _editId = null;
                                      _note.clear();
                                      _amount.clear();
                                    }),
                                child: HText(t('c_cancel_edit'))),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
