import 'package:budget_mobile/firestore.dart';
import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fausse base Firestore : horodatage serveur croissant, requêtes « modifiés depuis ».
class FakeRemote implements RemoteStore {
  final Map<String, Map<String, Map<String, dynamic>>> data = {};
  var _clock = 0;
  bool offline = false;

  String _now() => DateTime.utc(2026, 11, 22).add(Duration(seconds: _clock++)).toIso8601String();

  @override
  Future<void> commit(Map<String, Map<String, dynamic>> writes) async {
    if (offline) throw FirestoreError(0, 'UNAVAILABLE', 'hors ligne');
    final ts = _now();
    writes.forEach((path, fields) {
      final i = path.indexOf('/');
      data.putIfAbsent(path.substring(0, i), () => {})[path.substring(i + 1)] = {...fields, 'updatedAt': ts};
    });
  }

  @override
  Future<List<RemoteDoc>> changedSince(String collection, String? sinceIso) async {
    if (offline) throw FirestoreError(0, 'UNAVAILABLE', 'hors ligne');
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

  test('deux appareils convergent', () async {
    final remote = FakeRemote();
    final a = BudgetStore(), b = BudgetStore();
    final sa = SyncEngine(a, remote), sb = SyncEngine(b, remote);

    await sa.syncNow(); // crée les catégories par défaut
    await sb.syncNow(); // les récupère, sans doublon
    expect(b.categories().length, a.categories().length);
    expect(b.outbox, isEmpty);

    a.setAmount(ym, id(a, 'משכורת 1'), 1200000);
    await sa.syncNow();
    await sb.syncNow();
    expect(b.amount(ym, id(b, 'משכורת 1')), 1200000);

    // achats ajoutés en même temps sur les deux téléphones : tous gardés
    a.addItem(ym, id(a, 'קניות'), 10000, note: 'A');
    b.addItem(ym, id(b, 'קניות'), 20000, note: 'B');
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(a.amount(ym, id(a, 'קניות')), 30000);
    expect(b.amount(ym, id(b, 'קניות')), 30000);

    // renommage et suppression propagés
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

  test('même case modifiée des deux côtés : la dernière envoyée gagne partout', () async {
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

  test('sans Internet : rien n\'est perdu, envoyé au retour', () async {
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

  test('encodage Firestore aller-retour', () {
    final f = {'s': 'שלום', 'i': 1234567, 'n': null, 'b': true, 'm': {'x': 1}};
    final enc = f.map((k, v) => MapEntry(k, encodeValue(v)));
    expect(decodeFields(enc), f);
  });
}
