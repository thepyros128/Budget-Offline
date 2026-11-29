import 'package:budget_mobile/config.dart';
import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lancé deux fois en CI : normalement, et avec --dart-define=OFFLINE=true.
void main() {
  test('version hors ligne : pas de synchro, pas de prénoms', () async {
    final s = BudgetStore();
    final sync = SyncEngine(s, null);
    sync.start();
    expect(sync.state, SyncState.localOnly);
    expect(s.tabs().length, 2);
    final names = s.categories().map((c) => c.name).join(' ');
    if (offlineBuild) {
      expect(syncConfigured, isFalse);
      expect(names.isNotEmpty, isTrue);
      expect(s.categories(kind: 'income').map((c) => c.name), ['משכורת 1', 'משכורת 2']);
    } else {
      expect(syncConfigured, isTrue);
    }
    sync.dispose();
  });
}
