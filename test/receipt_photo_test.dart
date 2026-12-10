// Photos of receipts / invoices attached to the rows of a "list" tab.
import 'dart:typed_data';

import 'package:budget_mobile/store.dart';
import 'package:budget_mobile/texts.dart';
import 'package:budget_mobile/ui/receipt_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('photo attached to a row: add, show, replace, remove, delete with the row', () {
    final s = BudgetStore()
      ..ensureDefaults()
      ..ensureDefaultTabs();
    final lst = s.tabs().firstWhere((t) => t.kind == 'list').id;
    final p1 = Uint8List.fromList([1, 2, 3]);
    final i1 = s.putImage(p1);
    final row = s.addListRow(lst, 759000, date: '2026-11-23', note: 'מקרר', imageId: i1);
    expect(s.listRows(lst).single.imageId, i1);
    expect(s.imageBytes(i1), p1);
    expect(s.docs['settings']![i1]!['type'], 'tab_image');
    // replaced: the old photo is marked deleted
    final i2 = s.putImage(Uint8List.fromList([4, 5]));
    s.updateListRow(row, 759000, date: '2026-11-23', note: 'מקרר', imageId: i2);
    expect(s.imageBytes(i1), isNull);
    expect(s.docs['settings']![i1]!['deleted'], isTrue);
    expect(s.listRows(lst).single.imageId, i2);
    // same photo kept on an edit
    s.updateListRow(row, 760000, date: '2026-11-23', note: 'מקרר', imageId: i2);
    expect(s.imageBytes(i2), isNotNull);
    // removed
    s.updateListRow(row, 760000, date: '2026-11-23', note: 'מקרר');
    expect(s.listRows(lst).single.imageId, isNull);
    expect(s.imageBytes(i2), isNull);
    // deleted with its row
    final i3 = s.putImage(Uint8List.fromList([6]));
    final row2 = s.addListRow(lst, 5000, note: 'הובלה', imageId: i3);
    s.deleteListRow(row2);
    expect(s.imageBytes(i3), isNull);
    // the totals do not change because of photos
    expect(s.listSummary(lst).out, 760000);
    // photos are not tabs
    expect(s.tabs().every((t) => t.kind == 'list' || t.kind == 'savings'), isTrue);
  });

  test('photo received from the other phone (synchronised document)', () {
    final s = BudgetStore()
      ..ensureDefaults()
      ..ensureDefaultTabs();
    final lst = s.tabs().firstWhere((t) => t.kind == 'list').id;
    s.applyRemote('settings', 'tabimg_x', {'type': 'tab_image', 'data': 'AQID', 'deleted': false});
    s.applyRemote('items', 'r1',
        {'tabId': lst, 'date': '2026-12-01', 'note': 'תנור', 'agorot': 259000, 'dir': 'out', 'imageId': 'tabimg_x', 'deleted': false});
    expect(s.imageBytes(s.listRows(lst).single.imageId), [1, 2, 3]);
    // photo not received yet: the row is still shown, without a photo
    s.applyRemote('items', 'r2',
        {'tabId': lst, 'date': '2026-12-02', 'note': 'כיריים', 'agorot': 159000, 'dir': 'out', 'imageId': 'tabimg_later', 'deleted': false});
    expect(s.imageBytes('tabimg_later'), isNull);
    expect(s.listRows(lst).length, 2);
  });

  test('big photo reduced to a size that can be synchronised', () {
    final big = img.Image(width: 3200, height: 2400);
    for (var y = 0; y < big.height; y += 1) {
      for (var x = 0; x < big.width; x += 1) {
        big.setPixelRgb(x, y, (x * 7 + y * 13) % 256, (x * y) % 256, (x ^ y) % 256);
      }
    }
    final raw = Uint8List.fromList(img.encodeJpg(big, quality: 95));
    final out = shrinkPhoto(raw)!;
    expect(out.length, lessThanOrEqualTo(maxPhotoBytes));
    final back = img.decodeJpg(out)!;
    expect(back.width, lessThanOrEqualTo(maxPhotoSide));
    expect(back.height, lessThanOrEqualTo(maxPhotoSide));
    expect(shrinkPhoto(Uint8List.fromList([1, 2, 3, 4])), isNull);
  });

  test('texts of the photo part exist', () {
    for (final k in ['rc_title', 'rc_camera', 'rc_gallery', 'rc_replace', 'rc_remove', 'rc_view', 'rc_error', 'rc_none', 'rc_close']) {
      expect(kTexts.containsKey(k), isTrue, reason: k);
    }
  });
}
