import '../models/staging_models.dart';

/// Persistence needed by the staged-delete logic. Implemented by AppDatabase
/// and by an in-memory fake in tests.
abstract class StagingStore {
  Future<void> addPending(PendingItem item);
  Future<void> removePending(Iterable<String> ids);
  Future<List<PendingItem>> pending();
  Future<PendingSummary> pendingSummary();
  Future<void> markReviewed(String id, Decision decision);
  Future<void> unmarkReviewed(String id);
  Future<void> recordDay({int reviewed = 0, int deleted = 0, int freed = 0});
  Future<void> forgetAssets(Iterable<String> ids);
}

/// Everything that touches the real gallery.
abstract class GalleryGateway {
  /// Returns the ids that were really removed (trashed or deleted).
  /// Returns an empty set if the user cancelled the system dialog.
  Future<Set<String>> deleteAssets(List<String> ids, {required bool preferTrash});

  /// Copies the asset into the "Clearlane Favorites" album.
  Future<void> copyToFavorites(String id);
}

/// Staging, undo and confirm-delete rules. Pure Dart: no Flutter, no plugins.
class StagingService {
  StagingService(this._store, this._gateway, {this.maxUndo = 20});

  final StagingStore _store;
  final GalleryGateway _gateway;
  final int maxUndo;
  final List<UndoEntry> _undo = [];

  bool get canUndo => _undo.isNotEmpty;
  int get undoDepth => _undo.length;

  void _push(UndoEntry e) {
    _undo.add(e);
    while (_undo.length > maxUndo) {
      _undo.removeAt(0);
    }
  }

  Future<void> keep(String id, {Object? payload}) async {
    await _store.markReviewed(id, Decision.keep);
    await _store.recordDay(reviewed: 1);
    _push(UndoEntry(Decision.keep, id, payload: payload));
  }

  /// Marks for deletion. Nothing on the device is touched.
  Future<void> markDelete(PendingItem item, {Object? payload}) async {
    await _store.addPending(item);
    await _store.recordDay(reviewed: 1);
    _push(UndoEntry(Decision.delete, item.id, payload: payload));
  }

  Future<void> favorite(String id, {bool copyToAlbum = false, Object? payload}) async {
    await _store.markReviewed(id, Decision.favorite);
    await _store.recordDay(reviewed: 1);
    if (copyToAlbum) {
      try {
        await _gateway.copyToFavorites(id);
      } catch (_) {
        // Favoriting still counts even if the album copy failed.
      }
    }
    _push(UndoEntry(Decision.favorite, id, payload: payload));
  }

  /// Bulk helpers used by the duplicate finder and large-files view.
  /// They are not part of the swipe undo stack; items stay restorable in Review.
  Future<void> markDeleteBatch(List<PendingItem> items, {List<String> keepIds = const []}) async {
    for (final i in items) {
      await _store.addPending(i);
    }
    for (final id in keepIds) {
      await _store.markReviewed(id, Decision.keep);
    }
    await _store.recordDay(reviewed: items.length + keepIds.length);
  }

  Future<void> keepBatch(List<String> ids) async {
    for (final id in ids) {
      await _store.markReviewed(id, Decision.keep);
    }
    await _store.recordDay(reviewed: ids.length);
  }

  /// Reverses the most recent action. Returns null when there is nothing to undo.
  Future<UndoEntry?> undo() async {
    if (_undo.isEmpty) return null;
    final e = _undo.removeLast();
    switch (e.decision) {
      case Decision.keep:
      case Decision.favorite:
        await _store.unmarkReviewed(e.id);
        break;
      case Decision.delete:
        await _store.removePending([e.id]);
        break;
    }
    await _store.recordDay(reviewed: -1);
    return e;
  }

  /// Takes items out of the Pending Delete table; they return to the queue.
  Future<void> restore(Set<String> ids) async {
    if (ids.isEmpty) return;
    await _store.removePending(ids);
    _undo.removeWhere((e) => ids.contains(e.id));
  }

  Future<List<PendingItem>> pendingItems() => _store.pending();
  Future<PendingSummary> summary() => _store.pendingSummary();

  /// Deletes everything pending (or [onlyIds]). Only items the gateway reports
  /// as removed leave the pending table; a cancelled dialog keeps everything.
  Future<DeleteOutcome> confirmDelete({required bool preferTrash, Set<String>? onlyIds}) async {
    final all = await _store.pending();
    final items = all.where((i) => onlyIds == null || onlyIds.contains(i.id)).toList();
    if (items.isEmpty) {
      return const DeleteOutcome(requested: 0, deleted: 0, freedBytes: 0);
    }
    final ids = items.map((i) => i.id).toList();

    Set<String> removed;
    try {
      removed = await _gateway.deleteAssets(ids, preferTrash: preferTrash);
    } catch (e) {
      return DeleteOutcome(requested: ids.length, deleted: 0, freedBytes: 0, error: '$e');
    }
    removed = removed.intersection(ids.toSet());

    var freed = 0;
    for (final i in items) {
      if (removed.contains(i.id)) freed += i.size;
    }
    if (removed.isNotEmpty) {
      await _store.removePending(removed);
      await _store.forgetAssets(removed);
      await _store.recordDay(deleted: removed.length, freed: freed);
      _undo.removeWhere((e) => removed.contains(e.id));
    }
    return DeleteOutcome(requested: ids.length, deleted: removed.length, freedBytes: freed);
  }
}
