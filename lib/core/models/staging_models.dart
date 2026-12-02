enum Decision { keep, delete, favorite }

class PendingItem {
  const PendingItem({required this.id, required this.size, required this.markedAtMs});
  final String id;
  final int size;
  final int markedAtMs;
}

class PendingSummary {
  const PendingSummary(this.count, this.bytes);
  final int count;
  final int bytes;
  static const empty = PendingSummary(0, 0);
}

class UndoEntry {
  const UndoEntry(this.decision, this.id, {this.payload});
  final Decision decision;
  final String id;

  /// Opaque object supplied by the caller (the UI stores the media item here
  /// so an undo can put the card back on top of the deck).
  final Object? payload;
}

class DeleteOutcome {
  const DeleteOutcome({
    required this.requested,
    required this.deleted,
    required this.freedBytes,
    this.error,
  });
  final int requested;
  final int deleted;
  final int freedBytes;
  final String? error;

  bool get failed => error != null;
  bool get cancelled => !failed && requested > 0 && deleted == 0;
  bool get partial => deleted > 0 && deleted < requested;
}

class StatsData {
  const StatsData({
    this.totalDeleted = 0,
    this.totalFreed = 0,
    this.totalReviewed = 0,
    this.todayReviewed = 0,
    this.streak = 0,
  });
  final int totalDeleted;
  final int totalFreed;
  final int totalReviewed;
  final int todayReviewed;
  final int streak;
}
