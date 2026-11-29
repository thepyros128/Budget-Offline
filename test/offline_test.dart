import 'package:budget_mobile/config.dart';
import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// Run twice in CI: normally, and with --dart-define=OFFLINE=true.
void main() {
  test('offline version: no sync, no first names', () async {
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
