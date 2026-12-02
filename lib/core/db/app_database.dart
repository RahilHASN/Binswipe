import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/analysis_row.dart';
import '../models/staging_models.dart';
import '../services/staging_service.dart';
import '../utils/format.dart';

class AppDatabase implements StagingStore {
  AppDatabase._(this._db);
  final Database _db;

  static Future<AppDatabase> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'clearlane.db'),
      version: 1,
      onCreate: (db, _) async {
        final b = db.batch();
        b.execute('CREATE TABLE pending_delete (asset_id TEXT PRIMARY KEY, size INTEGER NOT NULL, marked_at INTEGER NOT NULL)');
        b.execute('CREATE TABLE reviewed (asset_id TEXT PRIMARY KEY, decision TEXT NOT NULL, at INTEGER NOT NULL)');
        b.execute('CREATE TABLE daily_stats (day TEXT PRIMARY KEY, reviewed INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0, freed INTEGER NOT NULL DEFAULT 0)');
        b.execute('CREATE TABLE analysis (asset_id TEXT PRIMARY KEY, kind INTEGER NOT NULL, size INTEGER NOT NULL, hash TEXT, blur REAL, width INTEGER, height INTEGER, created_ms INTEGER)');
        b.execute('CREATE INDEX idx_analysis_size ON analysis(size)');
        b.execute('CREATE TABLE favorites (asset_id TEXT PRIMARY KEY, at INTEGER NOT NULL)');
        await b.commit(noResult: true);
      },
    );
    return AppDatabase._(db);
  }

  String _marks(int n) => List.filled(n, '?').join(',');

  // ---------------------------------------------------------------- pending
  @override
  Future<void> addPending(PendingItem item) => _db.insert(
        'pending_delete',
        {'asset_id': item.id, 'size': item.size, 'marked_at': item.markedAtMs},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> removePending(Iterable<String> ids) async {
    for (final c in chunks(ids.toList(), 500)) {
      await _db.delete('pending_delete', where: 'asset_id IN (${_marks(c.length)})', whereArgs: c);
    }
  }

  @override
  Future<List<PendingItem>> pending() async {
    final rows = await _db.query('pending_delete', orderBy: 'marked_at DESC');
    return rows
        .map((r) => PendingItem(
              id: r['asset_id']! as String,
              size: (r['size']! as num).toInt(),
              markedAtMs: (r['marked_at']! as num).toInt(),
            ))
        .toList();
  }

  @override
  Future<PendingSummary> pendingSummary() async {
    final r = (await _db.rawQuery(
            'SELECT COUNT(*) AS c, COALESCE(SUM(size),0) AS s FROM pending_delete'))
        .first;
    return PendingSummary((r['c']! as num).toInt(), (r['s']! as num).toInt());
  }

  Future<Set<String>> pendingIds() async {
    final rows = await _db.query('pending_delete', columns: ['asset_id']);
    return rows.map((r) => r['asset_id']! as String).toSet();
  }

  // --------------------------------------------------------------- reviewed
  @override
  Future<void> markReviewed(String id, Decision decision) => _db.insert(
        'reviewed',
        {'asset_id': id, 'decision': decision.name, 'at': DateTime.now().millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> unmarkReviewed(String id) =>
      _db.delete('reviewed', where: 'asset_id = ?', whereArgs: [id]);

  Future<Set<String>> reviewedIds() async {
    final rows = await _db.query('reviewed', columns: ['asset_id']);
    return rows.map((r) => r['asset_id']! as String).toSet();
  }

  Future<void> clearReviewed() => _db.delete('reviewed');

  @override
  Future<void> forgetAssets(Iterable<String> ids) async {
    for (final c in chunks(ids.toList(), 500)) {
      final w = 'asset_id IN (${_marks(c.length)})';
      await _db.delete('analysis', where: w, whereArgs: c);
      await _db.delete('reviewed', where: w, whereArgs: c);
    }
  }

  // ------------------------------------------------------------------ stats
  @override
  Future<void> recordDay({int reviewed = 0, int deleted = 0, int freed = 0}) async {
    final day = dayKey(DateTime.now());
    await _db.transaction((txn) async {
      await txn.insert('daily_stats', {'day': day}, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.rawUpdate(
        'UPDATE daily_stats SET reviewed = MAX(0, reviewed + ?), deleted = MAX(0, deleted + ?), freed = MAX(0, freed + ?) WHERE day = ?',
        [reviewed, deleted, freed, day],
      );
    });
  }

  Future<int> todayReviewed() async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT reviewed FROM daily_stats WHERE day = ?', [dayKey(DateTime.now())])) ??
      0;

  Future<StatsData> stats() async {
    final t = (await _db.rawQuery(
            'SELECT COALESCE(SUM(deleted),0) AS d, COALESCE(SUM(freed),0) AS f, COALESCE(SUM(reviewed),0) AS r FROM daily_stats'))
        .first;
    final days = (await _db.rawQuery('SELECT day FROM daily_stats WHERE reviewed > 0 ORDER BY day DESC'))
        .map((r) => r['day']! as String)
        .toList();
    return StatsData(
      totalDeleted: (t['d']! as num).toInt(),
      totalFreed: (t['f']! as num).toInt(),
      totalReviewed: (t['r']! as num).toInt(),
      todayReviewed: await todayReviewed(),
      streak: _streak(days),
    );
  }

  int _streak(List<String> days) {
    if (days.isEmpty) return 0;
    DateTime parse(String s) {
      final x = s.split('-').map(int.parse).toList();
      return DateTime.utc(x[0], x[1], x[2]);
    }

    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    var cursor = parse(days.first);
    if (today.difference(cursor).inDays > 1) return 0;
    var streak = 1;
    for (var i = 1; i < days.length; i++) {
      final d = parse(days[i]);
      if (cursor.difference(d).inDays == 1) {
        streak++;
        cursor = d;
      } else {
        break;
      }
    }
    return streak;
  }

  // --------------------------------------------------------------- analysis
  Future<Set<String>> analyzedIds() async {
    final rows = await _db.query('analysis', columns: ['asset_id']);
    return rows.map((r) => r['asset_id']! as String).toSet();
  }

  Future<int> analysisCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM analysis')) ?? 0;

  Future<void> upsertAnalysis(AnalysisRow row) =>
      _db.insert('analysis', row.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteAnalysis(Iterable<String> ids) async {
    for (final c in chunks(ids.toList(), 500)) {
      await _db.delete('analysis', where: 'asset_id IN (${_marks(c.length)})', whereArgs: c);
    }
  }

  Future<int?> sizeOf(String id) async => Sqflite.firstIntValue(
      await _db.rawQuery('SELECT size FROM analysis WHERE asset_id = ?', [id]));

  Future<List<String>> largestIds({int limit = 2000}) async {
    final rows = await _db.rawQuery(
        'SELECT asset_id FROM analysis WHERE size > 0 ORDER BY size DESC LIMIT ?', [limit]);
    return rows.map((r) => r['asset_id']! as String).toList();
  }

  Future<List<String>> blurryIds(double threshold, {int limit = 3000}) async {
    final rows = await _db.rawQuery(
        'SELECT asset_id FROM analysis WHERE kind = 1 AND blur >= 0 AND blur < ? ORDER BY blur ASC LIMIT ?',
        [threshold, limit]);
    return rows.map((r) => r['asset_id']! as String).toList();
  }

  /// [kind]: null = all, 1 = photos, 2 = videos. Items already pending are hidden.
  Future<List<AnalysisRow>> largestRows({int limit = 200, int? kind}) async {
    final rows = await _db.rawQuery(
      'SELECT * FROM analysis WHERE size > 0 ${kind == null ? '' : 'AND kind = $kind'} '
      'AND asset_id NOT IN (SELECT asset_id FROM pending_delete) ORDER BY size DESC LIMIT ?',
      [limit],
    );
    return rows.map(AnalysisRow.fromMap).toList();
  }

  /// Exact-duplicate candidates: same byte size and same perceptual hash.
  Future<List<List<AnalysisRow>>> duplicateGroups() async {
    final rows = await _db.rawQuery('''
      SELECT a.* FROM analysis a
      JOIN (SELECT size, hash FROM analysis
            WHERE kind = 1 AND hash <> '' AND size > 0
            GROUP BY size, hash HAVING COUNT(*) > 1) d
        ON a.size = d.size AND a.hash = d.hash
      WHERE a.kind = 1 AND a.asset_id NOT IN (SELECT asset_id FROM pending_delete)
      ORDER BY a.size DESC, a.hash, a.created_ms
    ''');
    final groups = <String, List<AnalysisRow>>{};
    for (final r in rows) {
      final row = AnalysisRow.fromMap(r);
      groups.putIfAbsent('${row.size}:${row.hash}', () => []).add(row);
    }
    return groups.values.where((g) => g.length > 1).toList();
  }

  // -------------------------------------------------------------- favorites
  Future<bool> isFavorited(String id) async =>
      (Sqflite.firstIntValue(await _db.rawQuery(
              'SELECT COUNT(*) FROM favorites WHERE asset_id = ?', [id])) ??
          0) >
      0;

  Future<void> recordFavorite(String id) => _db.insert(
        'favorites',
        {'asset_id': id, 'at': DateTime.now().millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
}
