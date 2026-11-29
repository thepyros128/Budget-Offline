import 'package:budget_mobile/firestore.dart';
import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake Firestore database: increasing server timestamp, "modified since" queries.
class FakeRemote implements RemoteStore {
  final Map<String, Map<String, Map<String, dynamic>>> data = {};
  var _clock = 0;
  bool offline = false;

  String _now() => DateTime.utc(2026, 11, 22).add(Duration(seconds: _clock++)).toIso8601String();

  @override
  Future<void> commit(Map<String, Map<String, dynamic>> writes) async {
    if (offline) throw FirestoreError(0, 'UNAVAILABLE', 'offline');
    final ts = _now();
    writes.forEach((path, fields) {
      final i = path.indexOf('/');
      data.putIfAbsent(path.substring(0, i), () => {})[path.substring(i + 1)] = {...fields, 'updatedAt': ts};
    });
  }

  @override
  Future<List<RemoteDoc>> changedSince(String collection, String? sinceIso) async {
    if (offline) throw FirestoreError(0, 'UNAVAILABLE', 'offline');
    final since = sinceIso == null ? null : DateTime.parse(sinceIso);
    final out = <RemoteDoc>[];
    (data[collection] ?? {}).forEach((id, f) {
      final u = DateTime.parse(f['updatedAt'] as String);
      if (since == null || !u.isBefore(since)) out.add(RemoteDoc(collection, id, Map.of(f), f['updatedAt'] as String));
    });
    out.sort((a, b) => a.updatedAt!.compareTo(b.updatedAt!));
    return out;
  }
}

String id(BudgetStore s, String name) => s.categories().firstWhere((c) => c.name == name).id;

void main() {
  const ym = '2026-12';

  test('two devices converge', () async {
    final remote = FakeRemote();
    final a = BudgetStore(), b = BudgetStore();
    final sa = SyncEngine(a, remote), sb = SyncEngine(b, remote);

    await sa.syncNow(); // creates the default categories
    await sb.syncNow(); // fetches them, no duplicates
    expect(b.categories().length, a.categories().length);
    expect(b.outbox, isEmpty);

    a.setAmount(ym, id(a, 'משכורת 1'), 1200000);
    await sa.syncNow();
    await sb.syncNow();
    expect(b.amount(ym, id(b, 'משכורת 1')), 1200000);

    // purchases added at the same time on both phones: all kept
    a.addItem(ym, id(a, 'קניות'), 10000, note: 'A');
    b.addItem(ym, id(b, 'קניות'), 20000, note: 'B');
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(a.amount(ym, id(a, 'קניות')), 30000);
    expect(b.amount(ym, id(b, 'קניות')), 30000);

    // rename and deletion propagated
    b.renameCategory(id(b, 'מים'), 'מים וביוב');
    a.deleteCategory(id(a, 'ESET'));
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(a.nameExists('מים וביוב'), isTrue);
    expect(b.nameExists('ESET'), isFalse);
    expect(a.totals(ym).available, b.totals(ym).available);
    expect(sa.state, SyncState.idle);
  });

  test('same cell edited on both sides: the last one sent wins everywhere', () async {
    final remote = FakeRemote();
    final a = BudgetStore(), b = BudgetStore();
    final sa = SyncEngine(a, remote), sb = SyncEngine(b, remote);
    await sa.syncNow();
    await sb.syncNow();
    final k = id(a, 'חשמל');
    a.setAmount(ym, k, 30000);
    b.setAmount(ym, k, 35000);
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(a.amount(ym, k), 35000);
    expect(b.amount(ym, k), 35000);
  });

  test('without Internet: nothing is lost, sent when back online', () async {
    final remote = FakeRemote();
    final a = BudgetStore(), b = BudgetStore();
    final sa = SyncEngine(a, remote), sb = SyncEngine(b, remote);
    await sa.syncNow();
    await sb.syncNow();
    remote.offline = true;
    a.setAmount(ym, id(a, 'מים'), 9900);
    await sa.syncNow();
    expect(a.outbox, isNotEmpty);
    expect(a.amount(ym, id(a, 'מים')), 9900);
    remote.offline = false;
    await sa.syncNow();
    expect(a.outbox, isEmpty);
    await sb.syncNow();
    expect(b.amount(ym, id(b, 'מים')), 9900);
  });

  test('Firestore encoding round trip', () {
    final f = {'s': 'שלום', 'i': 1234567, 'n': null, 'b': true, 'm': {'x': 1}};
    final enc = f.map((k, v) => MapEntry(k, encodeValue(v)));
    expect(decodeFields(enc), f);
  });
}
