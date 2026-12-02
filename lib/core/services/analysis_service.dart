import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';

import '../db/app_database.dart';
import '../models/analysis_row.dart';
import '../providers.dart';
import 'image_analysis.dart';

/// One pass over the library that records, per asset, the file size, a
/// perceptual hash and a blur score. Duplicates, blurry and large-file views
/// all read from this index. Resumable: already indexed assets are skipped.
class AnalysisService {
  AnalysisService(this._db);
  final AppDatabase _db;

  /// Returns true when the whole library was scanned (not cancelled).
  Future<bool> run({
    required void Function(int done, int total) onProgress,
    required bool Function() isCancelled,
  }) async {
    final paths = await PhotoManager.getAssetPathList(onlyAll: true, type: RequestType.common);
    if (paths.isEmpty) return true;
    final all = paths.first;
    final total = await all.assetCountAsync;
    final known = await _db.analyzedIds();
    final seen = <String>{};
    var page = 0;
    var done = 0;

    while (true) {
      if (isCancelled()) return false;
      final batch = await all.getAssetListPaged(page: page++, size: 60);
      if (batch.isEmpty) break;
      final fresh = <AssetEntity>[];
      for (final e in batch) {
        seen.add(e.id);
        if (!known.contains(e.id)) fresh.add(e);
      }
      // Small concurrency window: thumbnails come from the platform thread,
      // decoding/hashing runs in isolates.
      for (var i = 0; i < fresh.length; i += 6) {
        if (isCancelled()) return false;
        final end = i + 6 > fresh.length ? fresh.length : i + 6;
        await Future.wait(fresh.sublist(i, end).map(_analyzeOne));
      }
      done += batch.length;
      onProgress(done, total);
      if (batch.length < 60) break;
    }

    final stale = known.difference(seen);
    if (stale.isNotEmpty) await _db.deleteAnalysis(stale);
    return true;
  }

  Future<void> _analyzeOne(AssetEntity e) async {
    try {
      var size = 0;
      final f = await e.originFile;
      if (f != null) size = await f.length();

      var hash = '';
      var blur = -1.0;
      final isImage = e.type == AssetType.image;
      if (isImage) {
        final bytes = await e.thumbnailDataWithSize(const ThumbnailSize(128, 128), quality: 80);
        if (bytes != null) {
          final stats = await compute(analyzeThumbnail, bytes);
          hash = stats.hash;
          blur = stats.blur;
        }
      }
      await _db.upsertAnalysis(AnalysisRow(
        id: e.id,
        isVideo: e.type == AssetType.video,
        size: size,
        hash: hash,
        blur: blur,
        width: e.width,
        height: e.height,
        createdMs: e.createDateTime.millisecondsSinceEpoch,
      ));
    } catch (_) {
      // Skip assets that cannot be read; they will be retried on the next run.
    }
  }
}

class AnalysisState {
  const AnalysisState({
    this.running = false,
    this.done = 0,
    this.total = 0,
    this.analyzedCount = 0,
    this.revision = 0,
  });
  final bool running;
  final int done;
  final int total;
  final int analyzedCount;

  /// Bumped whenever a run ends so screens can reload their lists.
  final int revision;

  AnalysisState copyWith({bool? running, int? done, int? total, int? analyzedCount, int? revision}) =>
      AnalysisState(
        running: running ?? this.running,
        done: done ?? this.done,
        total: total ?? this.total,
        analyzedCount: analyzedCount ?? this.analyzedCount,
        revision: revision ?? this.revision,
      );
}

class AnalysisController extends Notifier<AnalysisState> {
  bool _cancel = false;

  @override
  AnalysisState build() {
    Future.microtask(refreshCount);
    return const AnalysisState();
  }

  Future<void> refreshCount() async {
    final c = await ref.read(dbProvider).analysisCount();
    state = state.copyWith(analyzedCount: c);
  }

  void cancel() => _cancel = true;

  Future<void> start() async {
    if (state.running) return;
    _cancel = false;
    state = state.copyWith(running: true, done: 0, total: 0);
    try {
      await AnalysisService(ref.read(dbProvider)).run(
        onProgress: (d, t) => state = state.copyWith(done: d, total: t),
        isCancelled: () => _cancel,
      );
    } finally {
      final c = await ref.read(dbProvider).analysisCount();
      state = state.copyWith(running: false, analyzedCount: c, revision: state.revision + 1);
    }
  }
}

final analysisProvider =
    NotifierProvider<AnalysisController, AnalysisState>(AnalysisController.new);
