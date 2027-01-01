import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'model.dart';

class Database extends GeneratedDatabase {
  Database(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE events (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
      );
      await cacheTable();
    },
    onUpgrade: (m, old, next) async {
      if (old < 2) await cacheTable();
    },
  );
  Future<void> cacheTable() => customStatement(
    'CREATE TABLE calendar_cache (id INTEGER PRIMARY KEY, data TEXT NOT NULL)',
  );
}

List<Holiday> holidays(String raw) {
  final map = jsonDecode(raw);
  final result = <Holiday>[];
  final dates = <int, String>{
    for (final entry in (map['festivals'] as Map).entries)
      parse(entry.key): (entry.value as List).join('、'),
  };
  for (final row in map['breaks']) {
    final a = parse(row[0]), b = parse(row[1]);
    if (b < a || b - a > 20) throw const FormatException();
    final names = <String>[];
    for (int i = a; i <= b; i++) {
      final name = dates.remove(i);
      if (name != null) names.add('${iso(i)}  $name');
    }
    result.add(
      Holiday(row[2], a, b, ['放假  ${iso(a)} 至 ${iso(b)}', ...names].join('\n')),
    );
  }
  for (final r in map['work']) {
    final d = parse(r[0]);
    result.add(Holiday('调休上班', d, d, '${iso(d)}  ${r[1]}调休上班', work: true));
  }
  dates.forEach((d, n) => result.add(Holiday(n, d, d, '${iso(d)}  节日本日')));
  if (result.isEmpty) throw const FormatException();
  return result;
}

class Store extends ChangeNotifier {
  final Database db;
  Store(File file) : db = Database(NativeDatabase.createInBackground(file));
  Store.memory() : db = Database(NativeDatabase.memory());
  List<Event> items = [];
  List<Holiday> official = [];
  Iterable<Event> get all => items.followedBy(official);
  Future<void> init() async {
    final cache = await db
        .customSelect('SELECT data FROM calendar_cache WHERE id=1')
        .getSingleOrNull();
    official = holidays(
      cache?.read<String>('data') ??
          await rootBundle.loadString('assets/holidays/cn.json'),
    );
    await reload();
  }

  Future<void> reload() async {
    items =
        (await db.customSelect('SELECT data FROM events ORDER BY rowid').get())
            .map((r) => Event.read(jsonDecode(r.read<String>('data'))))
            .toList();
    notifyListeners();
  }

  Future<void> remove(Event e) async {
    if (e is Holiday) return;
    await db.customStatement('DELETE FROM events WHERE id=?', [e.id]);
    await reload();
  }

  Future<void> save(Event e) => merge([e]);
  Future<void> merge(List<Event> rows) async {
    await db.transaction(() async {
      for (final e in rows) {
        if (e is Holiday) continue;
        await db.customStatement('INSERT OR REPLACE INTO events VALUES (?,?)', [
          e.id,
          jsonEncode(e),
        ]);
      }
    });
    await reload();
  }

  Future<void> refresh() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final res = await (await client.getUrl(
        Uri.https(
          'raw.githubusercontent.com',
          '/lirumao/reki/main/assets/holidays/cn.json',
        ),
      )).close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw const FormatException();
      final raw = await utf8.decoder
          .bind(res)
          .join()
          .timeout(const Duration(seconds: 15));
      final data = holidays(raw);
      await db.customStatement(
        'INSERT OR REPLACE INTO calendar_cache VALUES (1,?)',
        [raw],
      );
      official = data;
      notifyListeners();
    } finally {
      client.close(force: true);
    }
  }
}
