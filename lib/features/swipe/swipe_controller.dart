import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/media_item.dart';
import '../../core/models/queue_filter.dart';
import '../../core/models/staging_models.dart';
import '../../core/providers.dart';
import '../../core/services/gallery_repository.dart';
import '../../core/services/settings_store.dart';

class SwipeState {
  const SwipeState({
    required this.filter,
    this.queue = const [],
    this.loading = true,
    this.exhausted = false,
    this.remaining = 0,
    this.doneCount = 0,
    this.pendingCount = 0,
    this.pendingBytes = 0,
    this.canUndo = false,
    this.todayReviewed = 0,
  });

  final QueueFilter filter;
  final List<MediaItem> queue; // queue.first is the card on top
  final bool loading;
  final bool exhausted;
  final int remaining;
  final int doneCount;
  final int pendingCount;
  final int pendingBytes;
  final bool canUndo;
  final int todayReviewed;

  double get progress {
    final t = doneCount + remaining;
    return t <= 0 ? 0 : (doneCount / t).clamp(0.0, 1.0).toDouble();
  }

  bool get isEmpty => !loading && queue.isEmpty && exhausted;

  SwipeState copyWith({
    QueueFilter? filter,
    List<MediaItem>? queue,
    bool? loading,
    bool? exhausted,
    int? remaining,
    int? doneCount,
    int? pendingCount,
    int? pendingBytes,
    bool? canUndo,
    int? todayReviewed,
  }) =>
      SwipeState(
        filter: filter ?? this.filter,
        queue: queue ?? this.queue,
        loading: loading ?? this.loading,
        exhausted: exhausted ?? this.exhausted,
        remaining: remaining ?? this.remaining,
        doneCount: doneCount ?? this.doneCount,
        pendingCount: pendingCount ?? this.pendingCount,
        pendingBytes: pendingBytes ?? this.pendingBytes,
        canUndo: canUndo ?? this.canUndo,
        todayReviewed: todayReviewed ?? this.todayReviewed,
      );
}

class SwipeController extends Notifier<SwipeState> {
  QueueSource? _source;
  Set<String> _skip = {};
  int _consumed = 0;
  int _session = 0;
  int _doneBase = 0;
  int _epoch = 0;
  bool _filling = false;
  Future<void> _tail = Future<void>.value();

  GalleryRepository get _repo => ref.read(repositoryProvider);

  @override
  SwipeState build() {
    final s = ref.read(settingsProvider);
    return SwipeState(filter: QueueFilter.load(ref.read(prefsProvider), s.defaultSort));
  }

  /// Runs staging work strictly in order so rapid swipes / undos never interleave.
  Future<void> _enqueue(Future<void> Function() job) {
    _tail = _tail.then((_) => job()).catchError((Object _) {});
    return _tail;
  }

  Future<void> load({QueueFilter? filter}) async {
    final epoch = ++_epoch;
    final f = filter ?? state.filter;
    if (filter != null) await f.save(ref.read(prefsProvider));
    state = state.copyWith(filter: f, queue: const [], loading: true, exhausted: false);

    _skip = await _repo.reviewedAndPendingIds();
    _doneBase = f.kind == FilterKind.all ? _skip.length : 0;
    _session = 0;
    _consumed = 0;
    final src = await _repo.buildSource(f);
    if (epoch != _epoch) return;
    _source = src;
    await _fill(epoch, 12);
    if (epoch != _epoch) return;
    state = state.copyWith(loading: false);
    await refreshCounters();
  }

  int _remaining() => max(0, (_source?.total ?? 0) - _consumed) + state.queue.length;

  Future<void> _fill(int epoch, int want) async {
    if (_filling) return;
    _filling = true;
    try {
      final src = _source;
      if (src == null) return;
      var have = state.queue.length;
      while (have < want && !src.exhausted) {
        final raw = await src.nextRaw();
        if (epoch != _epoch) return;
        _consumed += raw.length;
        final fresh = raw.where((m) => !_skip.contains(m.id)).toList();
        have += fresh.length;
        // Re-read state: the user may have swiped while we were loading.
        state = state.copyWith(queue: [...state.queue, ...fresh]);
      }
      state = state.copyWith(exhausted: src.exhausted, remaining: _remaining());
    } finally {
      _filling = false;
    }
  }

  Future<void> refreshCounters() async {
    final staging = ref.read(stagingProvider);
    final s = await staging.summary();
    final today = await ref.read(dbProvider).todayReviewed();
    state = state.copyWith(
      pendingCount: s.count,
      pendingBytes: s.bytes,
      canUndo: staging.canUndo,
      todayReviewed: today,
      doneCount: _doneBase + _session,
      remaining: _remaining(),
    );
  }

  /// Called by the deck once the card has flown off screen.
  void decide(Decision d) {
    if (state.queue.isEmpty) return;
    final item = state.queue.first;
    _skip.add(item.id);
    _session++;
    state = state.copyWith(
      queue: state.queue.sublist(1),
      doneCount: _doneBase + _session,
      remaining: _remaining(),
    );
    final settings = ref.read(settingsProvider);
    final staging = ref.read(stagingProvider);

    _enqueue(() async {
      switch (d) {
        case Decision.keep:
          await staging.keep(item.id, payload: item);
          break;
        case Decision.delete:
          final size = await _repo.fileSize(item);
          await staging.markDelete(
            PendingItem(
                id: item.id, size: size, markedAtMs: DateTime.now().millisecondsSinceEpoch),
            payload: item,
          );
          break;
        case Decision.favorite:
          await staging.favorite(item.id,
              copyToAlbum: settings.copyFavoritesToAlbum, payload: item);
          break;
      }
      await refreshCounters();
    });

    if (state.queue.length < 8) unawaited(_fill(_epoch, 16));
  }

  Future<void> undo() => _enqueue(() async {
        final e = await ref.read(stagingProvider).undo();
        if (e == null) return;
        _skip.remove(e.id);
        _session = max(0, _session - 1);
        final item = e.payload;
        if (item is MediaItem) {
          state = state.copyWith(queue: [item, ...state.queue]);
          await refreshCounters();
        } else {
          await load();
        }
      });
}

final swipeProvider = NotifierProvider<SwipeController, SwipeState>(SwipeController.new);
