import 'package:flutter/material.dart';

import '../export.dart';
import '../money.dart';
import '../store.dart';
import '../texts.dart';
import 'charts.dart';
import 'receipt_photo.dart';
import '../search.dart';
import 'save_file.dart';
import 'theme.dart';
import 'widgets.dart';

(int, int) _nowYm() {
  final n = DateTime.now();
  return ymIndex(n.year, n.month) < ymIndex(firstYear, firstMonth) ? (firstYear, firstMonth) : (n.year, n.month);
}

Future<void> exportTabFile(BuildContext context, BudgetStore store, TabInfo tab) async {
  try {
    final now = DateTime.now();
    final name = '${tab.name} ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.xlsx';
    final path = await saveOrShare(exportTab(store, tab.id, _nowYm()), name);
    if (path != null && context.mounted) await info(context, t('x_done', {'p': path}));
  } catch (e) {
    if (context.mounted) await info(context, '${t('x_failed')}$e');
  }
}

Future<void> renameTabDialog(BuildContext context, BudgetStore store, TabInfo tab) async {
  final name = await askText(context, t('tab_rename'), initial: tab.name);
  if (name == null || name == tab.name || !context.mounted) return;
  if (name.isEmpty) return info(context, t('k_empty'));
  store.renameTab(tab.id, name);
}

/// Creation: name + template (month-by-month savings or list with a starting amount).
Future<String?> newTabDialog(BuildContext context, BudgetStore store) async {
  final ctl = TextEditingController();
  var kind = 'list';
  final res = await showDialog<(String, String)>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: HText(t('tab_new')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: ctl,
            autofocus: true,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
            decoration: InputDecoration(labelText: t('tab_new_name')),
          ),
          const SizedBox(height: 14),
          HText(t('tab_kind_title'), style: const TextStyle(fontWeight: FontWeight.w600)),
          for (final (k, label) in [('list', t('tab_kind_list')), ('savings', t('tab_kind_savings'))])
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(kind == k ? Icons.radio_button_checked : Icons.radio_button_unchecked),
              title: HText(label),
              onTap: () => set(() => kind = k),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: HText(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, (ctl.text.trim(), kind)), child: HText(t('ok'))),
        ],
      ),
    ),
  );
  if (res == null || !context.mounted) return null;
  if (res.$1.isEmpty) {
    await info(context, t('k_empty'));
    return null;
  }
  return store.addTab(res.$1, res.$2);
}

void openTab(BuildContext context, BudgetStore store, String id) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => TabPage(store: store, tabId: id)));
}

/// "לשוניות" tab: the list of added tabs (חיסכון, ריהוט הבית, ...).
class TabsView extends StatelessWidget {
  const TabsView({super.key, required this.store});
  final BudgetStore store;

  Future<void> _action(BuildContext context, TabInfo tab, String a) async {
    switch (a) {
      case 'rename':
        await renameTabDialog(context, store, tab);
      case 'up':
        store.moveTab(tab.id, -1);
      case 'down':
        store.moveTab(tab.id, 1);
      case 'export':
        await exportTabFile(context, store, tab);
      case 'delete':
        final word = await askText(context, t('tab_delete'),
            message: t('tab_delete_confirm', {'n': tab.name, 'c': '${store.tabRowCount(tab.id)}'}));
        if (word == null || !context.mounted) return;
        if (word != t('k_delete_word')) return info(context, t('k_delete_wrong'));
        store.deleteTab(tab.id);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = pal(context);
          final tabs = store.tabs();
          final now = _nowYm();
          return ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
            buildDefaultDragHandles: false,
            header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (tabs.isEmpty) Note(t('tab_none')),
              if (tabs.length > 1) Note(t('tab_drag_hint')),
            ]),
            itemCount: tabs.length,
            onReorder: (from, to) => store.reorderTab(from, to > from ? to - 1 : to),
            itemBuilder: (context, i) {
              final tab = tabs[i];
              return ReorderableDelayedDragStartListener(
                key: ValueKey(tab.id),
                index: i,
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                    leading: Row(mainAxisSize: MainAxisSize.min, children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(Icons.drag_indicator, color: p.muted),
                        ),
                      ),
                      CircleAvatar(
                        backgroundColor: p.soft,
                        foregroundColor: p.accent,
                        child: Icon(tab.isSavings ? Icons.savings_outlined : Icons.receipt_long_outlined),
                      ),
                    ]),
                    title: HText(tab.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Row(children: [
                      Flexible(
                        child: HText('${tab.isSavings ? t('tab_kind_savings_short') : t('tab_kind_list_short')} · ',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
                      ),
                      AmountText(
                          tab.isSavings
                              ? store.savingsTable(tab.id, now).$2.cumulative
                              : store.listSummary(tab.id).balance,
                          colored: true,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                    onTap: () => openTab(context, store, tab.id),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) => _action(context, tab, a),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'rename', child: HText(t('tab_rename'))),
                        PopupMenuItem(value: 'up', child: HText(t('tab_up'))),
                        PopupMenuItem(value: 'down', child: HText(t('tab_down'))),
                        PopupMenuItem(value: 'export', child: HText(t('tab_export'))),
                        PopupMenuItem(value: 'delete', child: HText(t('tab_delete'), style: TextStyle(color: p.red))),
                      ],
                    ),
                  ),
                ),
              );
            },
            footer: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () async {
                    final id = await newTabDialog(context, store);
                    if (id != null && context.mounted) openTab(context, store, id);
                  },
                  icon: const Icon(Icons.add),
                  label: HText(t('tab_new')),
                ),
              ),
            ),
          );
        },
      );
}

/// Page of a tab (savings or list).
class TabPage extends StatefulWidget {
  const TabPage({super.key, required this.store, required this.tabId});
  final BudgetStore store;
  final String tabId;

  @override
  State<TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<TabPage> {
  final _search = TextEditingController();
  BudgetStore get store => widget.store;
  String get tabId => widget.tabId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final tab = store.tab(tabId);
          if (tab == null) {
            return Scaffold(appBar: AppBar(), body: Center(child: HText(t('tab_none'))));
          }
          return Scaffold(
            appBar: AppBar(
              title: HText(tab.name),
              actions: [
                IconButton(
                    tooltip: t('tab_rename'),
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => renameTabDialog(context, store, tab)),
                IconButton(
                    tooltip: t('tab_export'),
                    icon: const Icon(Icons.file_download_outlined),
                    onPressed: () => exportTabFile(context, store, tab)),
              ],
            ),
            body: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: tab.isSavings
                  ? _SavingsBody(store: store, tab: tab, search: _search, onSearch: (_) => setState(() {}))
                  : _ListBody(store: store, tab: tab, search: _search, onSearch: (_) => setState(() {})),
            ),
          );
        },
      );
}

class _SavingsBody extends StatelessWidget {
  const _SavingsBody({required this.store, required this.tab, required this.search, required this.onSearch});
  final BudgetStore store;
  final TabInfo tab;
  final TextEditingController search;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final (rows, tot) = store.savingsTable(tab.id, _nowYm());
    final inc = tab.includeAvailable;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        Note(t('sav_intro')),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AmountLine(t('sav_total'), tot.cumulative, colored: true, bold: true, big: true),
            const SizedBox(height: 12),
            MoneyField(
                key: ValueKey('start_${tab.id}'),
                value: tab.start,
                label: t('start_amount'),
                onValue: (v) => store.setTabStart(tab.id, v)),
            Note(t('sav_start_hint')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: inc,
              onChanged: (v) => store.setTabIncludeAvailable(tab.id, v),
              title: HText(t('sav_include'), style: const TextStyle(fontSize: 13)),
            ),
          ]),
        ),
        if (rows.length > 1)
          Panel(
            title: t('ch_savings'),
            child: AreaLineChart(
                labels: [for (final r in rows) shortMonth(r.year, r.month)],
                values: [for (final r in rows) r.cumulative],
                color: p.accent),
          ),
        SearchBox(controller: search, onChanged: onSearch),
        if (search.text.trim().isNotEmpty &&
            !rows.any((r) => matchesQuery(search.text, [monthLabel(r.year, r.month)], [r.saved, r.cumulative])))
          Note(t('s_none')),
        for (final r in rows.reversed.where(
            (r) => matchesQuery(search.text, [monthLabel(r.year, r.month)], [r.saved, r.cumulative])))
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: HText(monthLabel(r.year, r.month), style: const TextStyle(fontWeight: FontWeight.w600))),
                  HText('${t('col_cumulative')}: ', style: TextStyle(color: p.muted, fontSize: 12)),
                  AmountText(r.cumulative, style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
                if (inc) AmountLine(t('col_available_month'), r.available, colored: true),
                const SizedBox(height: 6),
                MoneyField(
                  key: ValueKey('sav_${tab.id}_${r.ym}'),
                  value: r.saved,
                  label: t('col_saved'),
                  dense: true,
                  onValue: (v) => store.setSavingsAmount(tab.id, r.ym, v),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

class _ListBody extends StatelessWidget {
  const _ListBody({required this.store, required this.tab, required this.search, required this.onSearch});
  final BudgetStore store;
  final TabInfo tab;
  final TextEditingController search;
  final ValueChanged<String> onSearch;

  Future<void> _edit(BuildContext context, [TabRow? row]) async {
    final res = await showModalBottomSheet<(int, String?, String, bool, bool, Attachment?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => _RowForm(row: row, photo: store.attachment(row?.imageId)),
    );
    if (res == null) return;
    final (agorot, date, note, isIn, photoChanged, photo) = res;
    // receipt: unchanged = same id; changed = new photo / PDF saved, or none
    final imageId = !photoChanged ? row?.imageId : (photo == null ? null : store.putAttachment(photo));
    if (row == null) {
      store.addListRow(tab.id, agorot, date: date, note: note, isIn: isIn, imageId: imageId);
    } else {
      store.updateListRow(row.id, agorot, date: date, note: note, isIn: isIn, imageId: imageId);
    }
  }

  Future<void> _delete(BuildContext context, TabRow r) async {
    if (await confirmDelete(
        context, t('row_delete_q', {'a': formatAmount(r.agorot)}) + (r.note.isEmpty ? '' : '\n${r.note}'))) {
      store.deleteListRow(r.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final sum = store.listSummary(tab.id);
    final all = store.listRows(tab.id);
    final rows = all.where((r) => matchesQuery(search.text, [r.note, showDate(r.date)], [r.agorot])).toList();
    final searching = search.text.trim().isNotEmpty;
    return Stack(children: [
      ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          Note(t('list_intro')),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MoneyField(
                  key: ValueKey('start_${tab.id}'),
                  value: tab.start,
                  label: t('start_amount'),
                  onValue: (v) => store.setTabStart(tab.id, v)),
              Note(t('start_hint')),
              AmountLine(t('list_total_in'), sum.inn),
              AmountLine(t('list_total_out'), sum.out),
              const Divider(height: 14),
              AmountLine(t('list_balance'), sum.balance, colored: true, bold: true, big: true),
              if (sum.start + sum.inn > 0) ...[
                const SizedBox(height: 10),
                SpendProgress(used: sum.out, total: sum.start + sum.inn, usedLabel: t('ch_used'), leftLabel: t('ch_left')),
              ],
            ]),
          ),
          if (all.isNotEmpty) SearchBox(controller: search, onChanged: onSearch),
          if (all.isEmpty) Note(t('list_empty')) else if (searching && rows.isEmpty) Note(t('s_none')),
          if (searching && rows.isNotEmpty) Note(t('s_n', {'n': '${rows.length}'})),
          for (final r in rows)
            Card(
              child: ListTile(
                onTap: () => _edit(context, r),
                leading: CircleAvatar(
                  backgroundColor: r.isIn ? p.green.withValues(alpha: 0.15) : p.soft,
                  foregroundColor: r.isIn ? p.green : p.accent,
                  child: Icon(r.isIn ? Icons.south_west : Icons.north_east, size: 18),
                ),
                title: HText(r.note.isEmpty ? (r.isIn ? t('dir_in') : t('dir_out')) : r.note),
                subtitle: Text(showDate(r.date), textDirection: TextDirection.ltr),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (store.attachment(r.imageId) case final att?)
                    IconButton(
                        icon: Icon(att.isPdf ? Icons.picture_as_pdf_outlined : Icons.receipt_long),
                        tooltip: t('rc_view'),
                        onPressed: () => showAttachment(context, att)),
                  Text('${r.isIn ? '+' : '−'}${formatAmount(r.agorot)}',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontWeight: FontWeight.w600, color: r.isIn ? p.green : null)),
                  IconButton(
                      icon: const Icon(Icons.delete_outline), tooltip: t('c_delete'), onPressed: () => _delete(context, r)),
                ]),
              ),
            ),
        ],
      ),
      Positioned(
        left: 16,
        bottom: 16,
        child: FloatingActionButton.extended(
          heroTag: 'add_${tab.id}',
          onPressed: () => _edit(context),
          icon: const Icon(Icons.add),
          label: HText(t('list_add')),
        ),
      ),
    ]);
  }
}

class _RowForm extends StatefulWidget {
  const _RowForm({this.row, this.photo});
  final TabRow? row;
  /// Receipt / invoice already attached to the row (to show, replace or remove).
  final Attachment? photo;

  @override
  State<_RowForm> createState() => _RowFormState();
}

class _RowFormState extends State<_RowForm> {
  late final TextEditingController _date;
  late final TextEditingController _note;
  late final TextEditingController _amount;
  late bool _isIn;
  String? _error;
  Attachment? _photo;
  bool _photoChanged = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    final now = DateTime.now();
    _date = TextEditingController(
        text: r == null
            ? '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}'
            : showDate(r.date));
    _note = TextEditingController(text: r?.note ?? '');
    _amount = TextEditingController(text: r == null ? '' : formatPlain(r.agorot));
    _isIn = r?.isIn ?? false;
    _photo = widget.photo;
  }

  Future<void> _pick(bool camera) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await pickReceiptPhoto(camera: camera);
      if (p != null && mounted) {
        setState(() {
          _photo = Attachment.image(p);
          _photoChanged = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = t('rc_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPdf() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await pickPdf();
      if (p != null && mounted) {
        setState(() {
          _photo = p;
          _photoChanged = true;
        });
      }
    } on FileTooBig {
      if (mounted) setState(() => _error = t('rc_pdf_big'));
    } catch (_) {
      if (mounted) setState(() => _error = t('rc_pdf_bad'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _photoPart(BuildContext context) {
    final photo = _photo;
    final buttons = <Widget>[
      if (cameraAvailable)
        OutlinedButton.icon(
            onPressed: _busy ? null : () => _pick(true),
            icon: const Icon(Icons.photo_camera_outlined),
            label: HText(t('rc_camera'))),
      OutlinedButton.icon(
          onPressed: _busy ? null : () => _pick(false),
          icon: const Icon(Icons.image_outlined),
          label: HText(t('rc_gallery'))),
      OutlinedButton.icon(
          onPressed: _busy ? null : _pickPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: HText(t('rc_pdf'))),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HText(t('rc_title'), style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      if (_busy)
        const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
      else if (photo == null) ...[
        Wrap(spacing: 8, runSpacing: 8, children: buttons),
        const SizedBox(height: 4),
        HText(t('rc_none'), style: TextStyle(color: pal(context).muted, fontSize: 12)),
      ] else
        Row(children: [
          InkWell(
            onTap: () => showAttachment(context, photo),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: photo.isPdf
                  ? Container(
                      height: 96,
                      width: 96,
                      color: pal(context).muted.withValues(alpha: 0.15),
                      padding: const EdgeInsets.all(6),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.picture_as_pdf_outlined, size: 36),
                        Text(photo.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                      ]),
                    )
                  : Image.memory(photo.bytes, height: 96, width: 96, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              ...buttons,
              OutlinedButton.icon(
                  onPressed: () async {
                    if (await confirmDelete(context, t('rc_remove_q')) && mounted) {
                      setState(() {
                        _photo = null;
                        _photoChanged = true;
                      });
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: HText(t('rc_remove'))),
            ]),
          ),
        ]),
    ]);
  }

  @override
  void dispose() {
    _date.dispose();
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    int? a;
    try {
      a = parseExpression(_amount.text);
    } on InvalidAmount {
      setState(() => _error = t('invalid'));
      return;
    }
    if (a == null) {
      setState(() => _error = t('c_need_amount'));
      return;
    }
    String? d;
    try {
      d = parseDate(_date.text);
    } on FormatException {
      setState(() => _error = t('bad_date'));
      return;
    }
    Navigator.pop(context, (a, d, _note.text.trim(), _isIn, _photoChanged, _photo));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HText(widget.row == null ? t('list_add') : t('list_edit'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: HText(t('dir_out')), icon: const Icon(Icons.north_east)),
            ButtonSegment(value: true, label: HText(t('dir_in')), icon: const Icon(Icons.south_west)),
          ],
          selected: {_isIn},
          onSelectionChanged: (v) => setState(() => _isIn = v.first),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          autofocus: widget.row == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: t('col_amount'), suffixText: '₪'),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
          decoration: InputDecoration(labelText: t('col_desc')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _date,
          keyboardType: TextInputType.datetime,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: t('col_date'), helperText: t('date_hint')),
        ),
        const SizedBox(height: 12),
        _photoPart(context),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: HText(_error!, style: TextStyle(color: pal(context).red))),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _submit, child: HText(widget.row == null ? t('c_add') : t('c_save_edit'))),
      ])),
    );
  }
}
