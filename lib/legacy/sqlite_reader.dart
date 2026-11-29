/// Lecture (seule) d'un fichier SQLite, en Dart pur, sans bibliothèque native.
///
/// Sert uniquement à reprendre les données de l'ancien logiciel PC hors ligne
/// (budget.db). Gère : taille de page, pages intérieures et feuilles des tables,
/// pages de débordement, colonnes ajoutées plus tard (ALTER TABLE ADD COLUMN),
/// colonne INTEGER PRIMARY KEY (= rowid).
library;

import 'dart:convert';
import 'dart:typed_data';

class SqliteFormatException implements Exception {
  SqliteFormatException(this.message);
  final String message;
  @override
  String toString() => 'SqliteFormatException: $message';
}

class SqliteTable {
  SqliteTable(this.name, this.rootPage, this.columns, this.rowidColumn);
  final String name;
  final int rootPage;
  final List<String> columns;

  /// Index de la colonne « INTEGER PRIMARY KEY » (stockée comme rowid), ou -1.
  final int rowidColumn;
}

class SqliteReader {
  SqliteReader(this.bytes) {
    if (bytes.length < 100 || utf8.decode(bytes.sublist(0, 15), allowMalformed: true) != 'SQLite format 3') {
      throw SqliteFormatException('pas un fichier SQLite');
    }
    final ps = _u16(16);
    pageSize = ps == 1 ? 65536 : ps;
    usable = pageSize - bytes[20];
    final enc = _u32(56);
    if (enc > 1) throw SqliteFormatException('encodage de texte non pris en charge ($enc)');
    _loadSchema();
  }

  final Uint8List bytes;
  late final int pageSize;
  late final int usable;
  final Map<String, SqliteTable> tables = {};

  int _u16(int o) => (bytes[o] << 8) | bytes[o + 1];
  int _u32(int o) => (bytes[o] << 24) | (bytes[o + 1] << 16) | (bytes[o + 2] << 8) | bytes[o + 3];

  int _pageStart(int page) {
    if (page < 1 || page * pageSize > bytes.length) throw SqliteFormatException('page $page hors du fichier');
    return (page - 1) * pageSize;
  }

  /// Varint SQLite : (valeur, nombre d'octets).
  (int, int) _varint(int o) {
    var v = 0;
    for (var i = 0; i < 8; i++) {
      final b = bytes[o + i];
      v = (v << 7) | (b & 0x7f);
      if (b & 0x80 == 0) return (v, i + 1);
    }
    v = (v << 8) | bytes[o + 8];
    return (v, 9);
  }

  /// Toutes les lignes (rowid, valeurs) d'une table, par son numéro de page racine.
  List<(int, List<Object?>)> _scan(int root) {
    final out = <(int, List<Object?>)>[];
    final stack = <int>[root];
    final seen = <int>{};
    while (stack.isNotEmpty) {
      final page = stack.removeLast();
      if (!seen.add(page)) throw SqliteFormatException('boucle dans les pages');
      final start = _pageStart(page);
      final h = start + (page == 1 ? 100 : 0);
      final type = bytes[h];
      final n = _u16(h + 3);
      if (type == 0x05) {
        // page intérieure : enfants de gauche puis pointeur de droite (ordre conservé)
        final children = <int>[];
        for (var i = 0; i < n; i++) {
          final cell = start + _u16(h + 12 + 2 * i);
          children.add(_u32(cell));
        }
        children.add(_u32(h + 8));
        stack.addAll(children.reversed);
      } else if (type == 0x0d) {
        for (var i = 0; i < n; i++) {
          var o = start + _u16(h + 8 + 2 * i);
          final (size, a) = _varint(o);
          o += a;
          final (rowid, b) = _varint(o);
          o += b;
          out.add((rowid, _record(_payload(o, size))));
        }
      } else {
        throw SqliteFormatException('type de page inattendu ($type) page $page');
      }
    }
    return out;
  }

  Uint8List _payload(int o, int size) {
    final x = usable - 35;
    if (size <= x) return Uint8List.sublistView(bytes, o, o + size);
    final m = ((usable - 12) * 32 ~/ 255) - 23;
    final k = m + ((size - m) % (usable - 4));
    final local = k <= x ? k : m;
    final b = BytesBuilder(copy: false)..add(Uint8List.sublistView(bytes, o, o + local));
    var next = _u32(o + local);
    var left = size - local;
    while (left > 0) {
      if (next == 0) throw SqliteFormatException('débordement incomplet');
      final s = _pageStart(next);
      final take = left < usable - 4 ? left : usable - 4;
      b.add(Uint8List.sublistView(bytes, s + 4, s + 4 + take));
      left -= take;
      next = _u32(s);
    }
    return b.takeBytes();
  }

  List<Object?> _record(Uint8List p) {
    final r = SqliteReader._raw(p);
    final (hs, a) = r._varint(0);
    final types = <int>[];
    var o = a;
    while (o < hs) {
      final (t, n) = r._varint(o);
      types.add(t);
      o += n;
    }
    final values = <Object?>[];
    var d = hs;
    for (final t in types) {
      switch (t) {
        case 0:
          values.add(null);
        case >= 1 && <= 6:
          final len = const [0, 1, 2, 3, 4, 6, 8][t];
          var v = 0;
          for (var i = 0; i < len; i++) {
            v = (v << 8) | p[d + i];
          }
          final bits = len * 8;
          if (bits < 64 && v >= (1 << (bits - 1))) v -= 1 << bits; // signe
          values.add(v);
          d += len;
        case 7:
          values.add(ByteData.sublistView(p, d, d + 8).getFloat64(0));
          d += 8;
        case 8:
          values.add(0);
        case 9:
          values.add(1);
        default:
          if (t >= 12) {
            final len = (t - 12) ~/ 2;
            final chunk = Uint8List.sublistView(p, d, d + len);
            values.add(t.isOdd ? utf8.decode(chunk, allowMalformed: true) : Uint8List.fromList(chunk));
            d += len;
          } else {
            throw SqliteFormatException('type de valeur inconnu ($t)');
          }
      }
    }
    return values;
  }

  // Lecteur « brut » sur un tampon (pour décoder un enregistrement sans en-tête de fichier).
  SqliteReader._raw(this.bytes) {
    pageSize = 0;
    usable = 0;
  }

  void _loadSchema() {
    for (final (_, v) in _scan(1)) {
      if (v.length < 5 || v[0] != 'table') continue;
      final name = v[1] as String;
      final root = v[3];
      final sql = v[4];
      if (root is! int || root == 0 || sql is! String) continue;
      final (cols, rowidCol) = parseColumns(sql);
      tables[name] = SqliteTable(name, root, cols, rowidCol);
    }
  }

  bool hasTable(String name) => tables.containsKey(name);

  /// Lignes d'une table sous forme {colonne: valeur}. Une colonne ajoutée après
  /// l'écriture d'une ligne est absente de cette ligne (valeur null).
  List<Map<String, Object?>> rows(String table) {
    final t = tables[table];
    if (t == null) return const [];
    return [
      for (final (rowid, v) in _scan(t.rootPage))
        {
          for (var i = 0; i < t.columns.length; i++)
            t.columns[i]: i == t.rowidColumn ? rowid : (i < v.length ? v[i] : null)
        }
    ];
  }

  /// Noms des colonnes d'un « CREATE TABLE » (+ index de la colonne INTEGER PRIMARY KEY).
  static (List<String>, int) parseColumns(String sql) {
    final noComments = sql.replaceAll(RegExp(r'--[^\n]*'), '');
    final a = noComments.indexOf('(');
    final b = noComments.lastIndexOf(')');
    if (a < 0 || b <= a) return (const [], -1);
    final body = noComments.substring(a + 1, b);
    final parts = <String>[];
    var depth = 0;
    var cur = StringBuffer();
    for (final ch in body.split('')) {
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == ',' && depth == 0) {
        parts.add(cur.toString());
        cur = StringBuffer();
      } else {
        cur.write(ch);
      }
    }
    parts.add(cur.toString());
    final cols = <String>[];
    var rowid = -1;
    for (final raw in parts) {
      final p = raw.trim();
      if (p.isEmpty) continue;
      final first = p.split(RegExp(r'\s+')).first;
      final up = first.toUpperCase();
      if (const ['PRIMARY', 'UNIQUE', 'FOREIGN', 'CHECK', 'CONSTRAINT'].contains(up)) continue;
      final name = first.replaceAll(RegExp(r'^["`\[]|["`\]]$'), '');
      if (RegExp(r'^\S+\s+INTEGER\s+PRIMARY\s+KEY', caseSensitive: false).hasMatch(p)) rowid = cols.length;
      cols.add(name);
    }
    return (cols, rowid);
  }
}
