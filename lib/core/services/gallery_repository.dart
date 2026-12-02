import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:photo_manager/photo_manager.dart';

import '../db/app_database.dart';
import '../models/analysis_row.dart';
import '../models/media_item.dart';
import '../models/queue_filter.dart';
import '../models/staging_models.dart';
import '../utils/format.dart';
import 'image_analysis.dart';
import 'staging_service.dart';

class AlbumInfo {
  const AlbumInfo(this.id, this.name, this.count);
  final String id;
  final String name;
  final int count;
}

class ThumbResult {
  const ThumbResult(this.bytes, this.isVideo);
  final Uint8List? bytes;
  final bool isVideo;
}

/// A lazily paged list of media. Implementations never hold the whole gallery.
abstract class QueueSource {
  int get total;
  bool get exhausted;
  Future<List<MediaItem>> nextRaw();
}

class EmptySource implements QueueSource {
  @override
  int get total => 0;
  @override
  bool get exhausted => true;
  @override
  Future<List<MediaItem>> nextRaw() async => const [];
}

class PagedSource implements QueueSource {
  PagedSource(this._path, this.total);
  static const pageSize = 60;
  final AssetPathEntity _path;
  @override
  final int total;
  int _page = 0;
  int _fetched = 0;
  bool _done = false;

  @override
  bool get exhausted => _done || _fetched >= total;

  @override
  Future<List<MediaItem>> nextRaw() async {
    final list = await _path.getAssetListPaged(page: _page++, size: pageSize);
    _fetched += list.length;
    if (list.length < pageSize) _done = true;
    return list.map(MediaItem.new).toList();
  }
}

class IdListSource implements QueueSource {
  IdListSource(this._ids);
  static const pageSize = 30;
  final List<String> _ids;
  int _next = 0;

  @override
  int get total => _ids.length;
  @override
  bool get exhausted => _next >= _ids.length;

  @override
  Future<List<MediaItem>> nextRaw() async {
    final end = _next + pageSize > _ids.length ? _ids.length : _next + pageSize;
    final slice = _ids.sublist(_next, end);
    _next = end;
    final entities = await Future.wait(slice.map(AssetEntity.fromId));
    return [
      for (final e in entities)
        if (e != null) MediaItem(e)
    ];
  }
}

class _Lru<V> {
  _Lru(this.cap);
  final int cap;
  final _m = <String, V>{};
  V? get(String k) {
    final v = _m.remove(k);
    if (v != null) _m[k] = v;
    return v;
  }

  void put(String k, V v) {
    _m.remove(k);
    _m[k] = v;
    if (_m.length > cap) _m.remove(_m.keys.first);
  }
}

/// The only place that talks to photo_manager (plus the database).
class GalleryRepository implements GalleryGateway {
  GalleryRepository(this._db);
  final AppDatabase _db;

  final _small = _Lru<Uint8List>(300);
  final _large = _Lru<Uint8List>(6);
  final _grid = _Lru<ThumbResult>(500);
  int? _sdk;

  // ------------------------------------------------------------ permissions
  Future<PermissionState> permissionState() =>
      PhotoManager.getPermissionState(requestOption: PermissionRequestOption());
  Future<PermissionState> requestPermission() => PhotoManager.requestPermissionExtend();
  Future<void> openSettings() => PhotoManager.openSetting();
  Future<void> manageLimitedAccess() async {
    try {
      await PhotoManager.presentLimited();
    } catch (_) {
      await PhotoManager.openSetting();
    }
  }

  // ----------------------------------------------------------------- albums
  Future<List<AlbumInfo>> albums() async {
    final paths = await PhotoManager.getAssetPathList(type: RequestType.common, hasAll: false);
    final out = <AlbumInfo>[];
    for (final p in paths) {
      out.add(AlbumInfo(p.id, p.name, await p.assetCountAsync));
    }
    out.sort((a, b) => b.count.compareTo(a.count));
    return out;
  }

  // ------------------------------------------------------------------ queue
  Future<QueueSource> buildSource(QueueFilter f) async {
    if (f.kind == FilterKind.largest) {
      return IdListSource(await _db.largestIds());
    }
    if (f.kind == FilterKind.blurry) {
      return IdListSource(await _db.blurryIds(kBlurThreshold));
    }

    final orders = [
      OrderOption(type: OrderOptionType.createDate, asc: f.sort == SortOrder.oldest)
    ];
    final FilterOptionGroup opt;
    if (f.kind == FilterKind.month && f.month != null) {
      final start = DateTime(f.month!.year, f.month!.month);
      final end = DateTime(f.month!.year, f.month!.month + 1);
      opt = FilterOptionGroup(
        createTimeCond: DateTimeCond(min: start, max: end),
        orders: orders,
      );
    } else {
      opt = FilterOptionGroup(orders: orders);
    }

    final type = f.kind == FilterKind.photos
        ? RequestType.image
        : f.kind == FilterKind.videos
            ? RequestType.video
            : RequestType.common;

    AssetPathEntity? path;
    if (f.kind == FilterKind.album || f.kind == FilterKind.screenshots) {
      final paths = await PhotoManager.getAssetPathList(
          hasAll: false, type: type, filterOption: opt);
      for (final p in paths) {
        final match = f.kind == FilterKind.album
            ? p.id == f.albumId
            : p.name.toLowerCase().contains('screenshot');
        if (match) {
          path = p;
          break;
        }
      }
    } else {
      final paths = await PhotoManager.getAssetPathList(
          onlyAll: true, type: type, filterOption: opt);
      if (paths.isNotEmpty) path = paths.first;
    }
    if (path == null) return EmptySource();
    return PagedSource(path, await path.assetCountAsync);
  }

  Future<Set<String>> reviewedAndPendingIds() async =>
      {...await _db.reviewedIds(), ...await _db.pendingIds()};

  // ----------------------------------------------------------------- media
  ThumbnailSize _fit(AssetEntity e, int longSide) {
    final w = e.orientatedWidth, h = e.orientatedHeight;
    if (w <= 0 || h <= 0) return ThumbnailSize.square(longSide);
    final s = longSide / (w > h ? w : h);
    return ThumbnailSize(
      (w * s).round().clamp(1, longSide).toInt(),
      (h * s).round().clamp(1, longSide).toInt(),
    );
  }

  /// Aspect-preserving thumbnail. Use ~600 for the quick preview and ~1600
  /// for the "settled" full-quality image.
  Future<Uint8List?> thumbnail(MediaItem m, {int longSide = 600, int quality = 85}) async {
    final cache = longSide > 800 ? _large : _small;
    final key = '${m.id}@$longSide';
    final hit = cache.get(key);
    if (hit != null) return hit;
    final data = await m.entity.thumbnailDataWithSize(_fit(m.entity, longSide), quality: quality);
    if (data != null) cache.put(key, data);
    return data;
  }

  /// Square thumbnail for grids, looked up by asset id.
  Future<ThumbResult> thumbById(String id, int size) async {
    final key = '$id#$size';
    final hit = _grid.get(key);
    if (hit != null) return hit;
    final e = await AssetEntity.fromId(id);
    if (e == null) return const ThumbResult(null, false);
    final data = await e.thumbnailDataWithSize(ThumbnailSize.square(size), quality: 80);
    final r = ThumbResult(data, e.type == AssetType.video);
    if (data != null) _grid.put(key, r);
    return r;
  }

  Future<File?> videoFile(MediaItem m) => m.entity.file;

  Future<int> fileSize(MediaItem m) async {
    final cached = await _db.sizeOf(m.id);
    if (cached != null && cached > 0) return cached;
    final f = await m.entity.originFile;
    return f == null ? 0 : await f.length();
  }

  // ------------------------------------------------------ db pass-throughs
  Future<StatsData> stats() => _db.stats();
  Future<int> analysisCount() => _db.analysisCount();
  Future<List<List<AnalysisRow>>> duplicateGroups() => _db.duplicateGroups();
  Future<List<AnalysisRow>> largestRows({int limit = 200, int? kind}) =>
      _db.largestRows(limit: limit, kind: kind);
  Future<void> resetReviewed() => _db.clearReviewed();

  // ------------------------------------------------------- GalleryGateway
  Future<int> _sdkInt() async =>
      _sdk ??= (await DeviceInfoPlugin().androidInfo).version.sdkInt;

  @override
  Future<Set<String>> deleteAssets(List<String> ids, {required bool preferTrash}) async {
    final sdk = await _sdkInt();
    final removed = <String>{};
    for (final chunk in chunks(ids, 1000)) {
      if (preferTrash && sdk >= 30) {
        final entities = <AssetEntity>[];
        for (final id in chunk) {
          final e = await AssetEntity.fromId(id);
          if (e == null) {
            removed.add(id); // already gone from the device
          } else {
            entities.add(e);
          }
        }
        if (entities.isEmpty) continue;
        try {
          final done = await PhotoManager.editor.android.moveToTrash(entities);
          removed.addAll(done);
          continue;
        } catch (_) {
          // Trash not available: fall through to permanent delete (system dialog).
        }
      }
      removed.addAll(await PhotoManager.editor.deleteWithIds(chunk));
    }
    return removed;
  }

  @override
  Future<void> copyToFavorites(String id) async {
    if (await _db.isFavorited(id)) return;
    final e = await AssetEntity.fromId(id);
    if (e == null) return;
    final dynamic rawTitle = await e.titleAsync;
    final title = (rawTitle as String?) ?? '';
    AssetEntity? copy;
    if (e.type == AssetType.video) {
      final f = await e.originFile;
      if (f == null) return;
      copy = await PhotoManager.editor.saveVideo(
        f,
        title: title.isEmpty ? '$id.mp4' : title,
        relativePath: 'Movies/Clearlane Favorites',
      );
    } else if (e.type == AssetType.image) {
      final bytes = await e.originBytes;
      if (bytes == null) return;
      final name = title.isEmpty ? '$id.jpg' : title;
      copy = await PhotoManager.editor.saveImage(
        bytes,
        filename: name,
        title: name,
        relativePath: 'Pictures/Clearlane Favorites',
      );
    }
    // The copy is a new asset: mark it reviewed so it never shows up in the deck.
    if (copy != null) await _db.markReviewed(copy.id, Decision.keep);
    await _db.recordFavorite(id);
  }
}
