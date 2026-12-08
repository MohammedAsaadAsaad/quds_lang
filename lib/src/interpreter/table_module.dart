/// Point 12: In-Memory Indexed Table & Query Engine (`quds:table`).
///
/// Pure-Dart relational table engine with O(1) hash indexes, `where`, `findBy`,
/// `select`, `orderBy`, `join`, `groupBy`, `aggregate`, and compact binary
/// (`QTBL`) / JSON persistence — zero native SQLite required.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';

/// In-memory indexed table supporting relational queries and binary persistence.
class QudsTable implements QudsMemberObject {
  QudsTable(this.name, {Iterable<Map<String, Object?>> rows = const []}) {
    for (final r in rows) {
      insert(r);
    }
  }

  static const List<int> binaryMagic = [0x51, 0x54, 0x42, 0x4C]; // 'QTBL'

  final String name;
  final List<Map<String, Object?>> _rows = [];
  final Map<String, Map<Object?, Set<int>>> _indexes = {};
  int _indexHits = 0;
  int _tableScans = 0;

  @override
  String get qudsTypeName => 'Table<$name>';

  int get length => _rows.length;
  int get indexHits => _indexHits;
  int get tableScans => _tableScans;
  List<String> get indexedColumns => _indexes.keys.toList(growable: false);
  List<Map<String, Object?>> get rows =>
      [for (final r in _rows) Map<String, Object?>.from(r)];

  /// Builds (or rebuilds) an O(1) hash index on [column].
  void createIndex(String column) {
    final idx = <Object?, Set<int>>{};
    for (var i = 0; i < _rows.length; i++) {
      final key = _rows[i][column];
      idx.putIfAbsent(key, () => <int>{}).add(i);
    }
    _indexes[column] = idx;
  }

  /// Inserts a row map and updates all active column indexes in O(k).
  int insert(Map<String, Object?> row) {
    final copy = Map<String, Object?>.from(row);
    final rowId = _rows.length;
    _rows.add(copy);
    for (final entry in _indexes.entries) {
      final key = copy[entry.key];
      entry.value.putIfAbsent(key, () => <int>{}).add(rowId);
    }
    return rowId;
  }

  void insertAll(Iterable<Map<String, Object?>> items) {
    for (final r in items) {
      insert(r);
    }
  }

  void _rebuildAllIndexes() {
    for (final col in _indexes.keys.toList(growable: false)) {
      createIndex(col);
    }
  }

  /// Looks up rows where `row[column] == value`, using an O(1) hash index if present.
  List<Map<String, Object?>> findBy(String column, Object? value) {
    final idx = _indexes[column];
    if (idx != null) {
      _indexHits++;
      final ids = idx[value];
      if (ids == null || ids.isEmpty) return const [];
      return [for (final id in ids) Map<String, Object?>.from(_rows[id])];
    }
    _tableScans++;
    return [
      for (final r in _rows)
        if (qudsEquals(r[column], value)) Map<String, Object?>.from(r),
    ];
  }

  /// Filters rows with a Quds predicate `(row) -> bool` and returns a new [QudsTable].
  Future<QudsTable> wherePredicate(
    Object? predicate,
    Future<Object?> Function(
            Object?, List<Object?>, Map<String, Object?>, SourceSpan)
        invoke,
    SourceSpan span,
  ) async {
    _tableScans++;
    final matched = <Map<String, Object?>>[];
    for (final r in _rows) {
      final keep = await invoke(
        predicate,
        [Map<String, Object?>.from(r)],
        const {},
        span,
      );
      if (keep == true) matched.add(r);
    }
    return QudsTable('${name}_filtered', rows: matched);
  }

  /// Projects only [columns] into a new [QudsTable].
  QudsTable select(List<String> columns) {
    return QudsTable(
      '${name}_proj',
      rows: [
        for (final r in _rows) {for (final c in columns) c: r[c]},
      ],
    );
  }

  /// Sorts rows by [column] ascending or descending.
  QudsTable orderBy(String column, {bool descending = false}) {
    final sorted = [for (final r in _rows) Map<String, Object?>.from(r)];
    sorted.sort((a, b) {
      final va = a[column];
      final vb = b[column];
      int cmp;
      if (va == null && vb == null) {
        cmp = 0;
      } else if (va == null) {
        cmp = -1;
      } else if (vb == null) {
        cmp = 1;
      } else if (va is num && vb is num) {
        cmp = va.compareTo(vb);
      } else {
        cmp = '$va'.compareTo('$vb');
      }
      return descending ? -cmp : cmp;
    });
    return QudsTable('${name}_sorted', rows: sorted);
  }

  /// Inner hash-join with [other] matching `this[leftKey] == other[rightKey]`.
  QudsTable join(
    QudsTable other,
    String leftKey,
    String rightKey, {
    String? rightPrefix,
  }) {
    final prefix = rightPrefix ?? '${other.name}_';
    final rightLookup = <Object?, List<Map<String, Object?>>>{};
    for (final rr in other._rows) {
      rightLookup.putIfAbsent(rr[rightKey], () => []).add(rr);
    }
    final joined = <Map<String, Object?>>[];
    for (final lr in _rows) {
      final matches = rightLookup[lr[leftKey]];
      if (matches == null) continue;
      for (final rr in matches) {
        final merged = Map<String, Object?>.from(lr);
        for (final e in rr.entries) {
          final k = merged.containsKey(e.key) ? '$prefix${e.key}' : e.key;
          merged[k] = e.value;
        }
        joined.add(merged);
      }
    }
    return QudsTable('${name}_join_${other.name}', rows: joined);
  }

  /// Groups rows by [column] into `Map<String, List<Map>>`.
  Map<String, List<Map<String, Object?>>> groupBy(String column) {
    final groups = <String, List<Map<String, Object?>>>{};
    for (final r in _rows) {
      final key = '${r[column]}';
      groups.putIfAbsent(key, () => []).add(Map<String, Object?>.from(r));
    }
    return groups;
  }

  /// Aggregates [valueColumn] grouped by [groupColumn] (`sum`, `avg`, `min`, `max`, `count`).
  QudsTable aggregate(
    String groupColumn,
    String valueColumn, {
    String op = 'sum',
    String? asColumn,
  }) {
    final groups = <Object?, List<num>>{};
    final counts = <Object?, int>{};
    for (final r in _rows) {
      final gk = r[groupColumn];
      counts[gk] = (counts[gk] ?? 0) + 1;
      final v = r[valueColumn];
      if (v is num) {
        groups.putIfAbsent(gk, () => []).add(v);
      } else {
        groups.putIfAbsent(gk, () => []);
      }
    }
    final outCol = asColumn ?? '${op}_$valueColumn';
    final outRows = <Map<String, Object?>>[];
    for (final entry in counts.entries) {
      final gk = entry.key;
      final nums = groups[gk] ?? const <num>[];
      Object? metric;
      switch (op) {
        case 'count':
          metric = entry.value;
        case 'sum':
          var s = 0.0;
          for (final n in nums) {
            s += n;
          }
          metric = s;
        case 'avg':
          if (nums.isEmpty) {
            metric = 0.0;
          } else {
            var s = 0.0;
            for (final n in nums) {
              s += n;
            }
            metric = s / nums.length;
          }
        case 'min':
          if (nums.isEmpty) {
            metric = null;
          } else {
            num m = nums.first;
            for (final n in nums) {
              if (n < m) m = n;
            }
            metric = m;
          }
        case 'max':
          if (nums.isEmpty) {
            metric = null;
          } else {
            num m = nums.first;
            for (final n in nums) {
              if (n > m) m = n;
            }
            metric = m;
          }
        default:
          metric = entry.value;
      }
      outRows.add({
        groupColumn: gk,
        outCol: metric,
        'count': entry.value,
      });
    }
    return QudsTable('${name}_agg', rows: outRows);
  }

  /// Deletes all rows where `row[column] == value` and refreshes indexes.
  int deleteWhereEq(String column, Object? value) {
    final before = _rows.length;
    _rows.removeWhere((r) => qudsEquals(r[column], value));
    final removed = before - _rows.length;
    if (removed > 0) _rebuildAllIndexes();
    return removed;
  }

  /// Compact columnar JSON serialization (stores column schema once to minimize size!).
  String toJsonString() {
    final cols = <String>[];
    final colIndex = <String, int>{};
    for (final r in _rows) {
      for (final k in r.keys) {
        if (!colIndex.containsKey(k)) {
          colIndex[k] = cols.length;
          cols.add(k);
        }
      }
    }
    final compactRows = [
      for (final r in _rows) [for (final c in cols) r[c]],
    ];
    return jsonEncode({
      'name': name,
      'columns': cols,
      'indexes': _indexes.keys.toList(),
      'rows': compactRows,
    });
  }

  /// Reconstructs a [QudsTable] from columnar JSON produced by [toJsonString].
  factory QudsTable.fromJsonString(String raw) {
    final m = jsonDecode(raw) as Map<String, Object?>;
    final cols = (m['columns'] as List).cast<String>();
    final rawRows = (m['rows'] as List).cast<List>();
    final table = QudsTable((m['name'] as String?) ?? 'table');
    for (final arr in rawRows) {
      final row = <String, Object?>{};
      for (var i = 0; i < cols.length && i < arr.length; i++) {
        row[cols[i]] = arr[i];
      }
      table.insert(row);
    }
    final idxCols = (m['indexes'] as List? ?? const []).cast<String>();
    for (final c in idxCols) {
      table.createIndex(c);
    }
    return table;
  }

  /// Encodes to compact binary `QTBL` bytes (columnar format).
  Uint8List encodeBytes() {
    final payload = utf8.encode(toJsonString());
    final out = Uint8List(6 + payload.length);
    out.setRange(0, 4, binaryMagic);
    out[4] = 1;
    out[5] = 0;
    out.setRange(6, out.length, payload);
    return out;
  }

  factory QudsTable.decodeBytes(Uint8List bytes) {
    if (bytes.length < 6 ||
        bytes[0] != binaryMagic[0] ||
        bytes[1] != binaryMagic[1] ||
        bytes[2] != binaryMagic[2] ||
        bytes[3] != binaryMagic[3]) {
      throw const FormatException('Invalid QTBL table header.');
    }
    return QudsTable.fromJsonString(utf8.decode(bytes.sublist(6)));
  }

  @override
  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'name' => this.name,
      'length' || 'count' => _rows.length,
      'indexHits' => _indexHits,
      'tableScans' => _tableScans,
      'indexedColumns' => indexedColumns,
      'rows' => rows,
      'createIndex' =>
        QudsNativeFunction('Table.createIndex', (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'Table.createIndex(column) requires a column name.', ctx.span);
          }
          createIndex('${pos[0]}');
          return this;
        }, isSync: true),
      'insert' => QudsNativeFunction('Table.insert', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! Map) {
            throw QudsRuntimeException(
                'Table.insert(rowMap) requires a Map.', ctx.span);
          }
          final map = <String, Object?>{
            for (final e in (pos[0] as Map).entries) '${e.key}': e.value,
          };
          return insert(map);
        }, isSync: true),
      'insertAll' => QudsNativeFunction('Table.insertAll', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! List) return 0;
          var added = 0;
          for (final item in (pos[0] as List)) {
            if (item is Map) {
              insert({for (final e in item.entries) '${e.key}': e.value});
              added++;
            }
          }
          return added;
        }, isSync: true),
      'findBy' => QudsNativeFunction('Table.findBy', (pos, named, ctx) {
          if (pos.length < 2) {
            throw QudsRuntimeException(
                'Table.findBy(column, value) requires 2 arguments.', ctx.span);
          }
          return findBy('${pos[0]}', pos[1]);
        }, isSync: true),
      'where' => QudsNativeFunction('Table.where', (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'Table.where(predicate) requires a function.', ctx.span);
          }
          return wherePredicate(pos[0], ctx.invokeCallable, ctx.span);
        }),
      'select' => QudsNativeFunction('Table.select', (pos, named, ctx) {
          final cols = (pos.isNotEmpty && pos[0] is List)
              ? (pos[0] as List).map((e) => '$e').toList()
              : pos.map((e) => '$e').toList();
          return select(cols);
        }, isSync: true),
      'orderBy' => QudsNativeFunction('Table.orderBy', (pos, named, ctx) {
          if (pos.isEmpty) return this;
          final desc = named['desc'] == true ||
              named['descending'] == true ||
              (pos.length > 1 && pos[1] == true);
          return orderBy('${pos[0]}', descending: desc);
        }, isSync: true),
      'limit' => QudsNativeFunction('Table.limit', (pos, named, ctx) {
          final n = pos.isEmpty ? _rows.length : (pos[0] as num).toInt();
          final end = n.clamp(0, _rows.length);
          return QudsTable('${this.name}_limit', rows: _rows.sublist(0, end));
        }, isSync: true),
      'join' => QudsNativeFunction('Table.join', (pos, named, ctx) {
          if (pos.length < 3 || pos[0] is! QudsTable) {
            throw QudsRuntimeException(
              'Table.join(otherTable, leftKey, rightKey) requires a Table and two column names.',
              ctx.span,
            );
          }
          return join(
            pos[0] as QudsTable,
            '${pos[1]}',
            '${pos[2]}',
            rightPrefix: named['prefix']?.toString(),
          );
        }, isSync: true),
      'groupBy' => QudsNativeFunction('Table.groupBy', (pos, named, ctx) {
          if (pos.isEmpty) return <String, Object?>{};
          return groupBy('${pos[0]}');
        }, isSync: true),
      'aggregate' => QudsNativeFunction('Table.aggregate', (pos, named, ctx) {
          if (pos.length < 2) {
            throw QudsRuntimeException(
              'Table.aggregate(groupCol, valueCol, op: "sum") requires 2 columns.',
              ctx.span,
            );
          }
          final op = (named['op']?.toString()) ??
              (pos.length > 2 ? '${pos[2]}' : 'sum');
          final asCol = named['as']?.toString();
          return aggregate('${pos[0]}', '${pos[1]}', op: op, asColumn: asCol);
        }, isSync: true),
      'deleteWhereEq' =>
        QudsNativeFunction('Table.deleteWhereEq', (pos, named, ctx) {
          if (pos.length < 2) return 0;
          return deleteWhereEq('${pos[0]}', pos[1]);
        }, isSync: true),
      'toJson' => QudsNativeFunction(
          'Table.toJson',
          (pos, named, ctx) => toJsonString(),
          isSync: true,
        ),
      'encodeBase64' => QudsNativeFunction(
          'Table.encodeBase64',
          (pos, named, ctx) => base64Encode(encodeBytes()),
          isSync: true,
        ),
      _ => throw QudsRuntimeException(
          'Table has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const [
              'name',
              'length',
              'count',
              'rows',
              'createIndex',
              'insert',
              'insertAll',
              'findBy',
              'where',
              'select',
              'orderBy',
              'limit',
              'join',
              'groupBy',
              'aggregate',
              'deleteWhereEq',
              'toJson',
              'encodeBase64',
              'indexHits',
              'tableScans',
            ],
          ),
        ),
    };
  }

  @override
  String toString() =>
      'Table<$name>(rows: ${_rows.length}, indexes: ${_indexes.keys.join(", ")})';
}

/// Builds the `quds:table` [QudsHostModule].
QudsHostModule buildQudsTableModule() {
  return QudsHostModule(
    uri: 'quds:table',
    description:
        'Pure-Dart in-memory indexed table & relational query engine (createIndex, findBy, where, join, groupBy, aggregate, compact persistence).',
    exports: {
      'create': QudsNativeFunction('table.create', (pos, named, ctx) {
        final name = pos.isNotEmpty ? '${pos[0]}' : 'table';
        final t = QudsTable(name);
        if (pos.length > 1 && pos[1] is List) {
          for (final item in (pos[1] as List)) {
            if (item is Map) {
              t.insert({for (final e in item.entries) '${e.key}': e.value});
            }
          }
        }
        return t;
      }, isSync: true),
      'fromJson': QudsNativeFunction('table.fromJson', (pos, named, ctx) {
        if (pos.isEmpty || pos[0] is! String) {
          throw QudsRuntimeException(
              'table.fromJson(jsonString) requires a String.', ctx.span);
        }
        return QudsTable.fromJsonString(pos[0] as String);
      }, isSync: true),
      'decodeBase64':
          QudsNativeFunction('table.decodeBase64', (pos, named, ctx) {
        if (pos.isEmpty || pos[0] is! String) {
          throw QudsRuntimeException(
              'table.decodeBase64(b64) requires a Base64 String.', ctx.span);
        }
        return QudsTable.decodeBytes(base64Decode(pos[0] as String));
      }, isSync: true),
    },
  );
}
