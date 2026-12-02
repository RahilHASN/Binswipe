import 'package:shared_preferences/shared_preferences.dart';

import '../utils/format.dart';

enum FilterKind { all, photos, videos, screenshots, album, month, largest, blurry }

enum SortOrder { newest, oldest }

class QueueFilter {
  const QueueFilter({
    this.kind = FilterKind.all,
    this.sort = SortOrder.newest,
    this.albumId,
    this.albumName,
    this.month,
  });

  final FilterKind kind;
  final SortOrder sort;
  final String? albumId;
  final String? albumName;
  final DateTime? month;

  bool get usesAnalysis => kind == FilterKind.largest || kind == FilterKind.blurry;

  QueueFilter copyWith({
    FilterKind? kind,
    SortOrder? sort,
    String? albumId,
    String? albumName,
    DateTime? month,
  }) =>
      QueueFilter(
        kind: kind ?? this.kind,
        sort: sort ?? this.sort,
        albumId: albumId ?? this.albumId,
        albumName: albumName ?? this.albumName,
        month: month ?? this.month,
      );

  String get label {
    switch (kind) {
      case FilterKind.all:
        return sort == SortOrder.oldest ? 'All · oldest first' : 'All · newest first';
      case FilterKind.photos:
        return 'Photos';
      case FilterKind.videos:
        return 'Videos';
      case FilterKind.screenshots:
        return 'Screenshots';
      case FilterKind.album:
        return 'Album: ${albumName ?? ''}';
      case FilterKind.month:
        return month == null ? 'Month' : monthLabel(month!);
      case FilterKind.largest:
        return 'Largest first';
      case FilterKind.blurry:
        return 'Likely blurry';
    }
  }

  Future<void> save(SharedPreferences p) async {
    await p.setInt('f_kind', kind.index);
    await p.setInt('f_sort', sort.index);
    if (albumId != null) await p.setString('f_album_id', albumId!);
    if (albumName != null) await p.setString('f_album_name', albumName!);
    if (month != null) await p.setInt('f_month', month!.millisecondsSinceEpoch);
  }

  static QueueFilter load(SharedPreferences p, SortOrder defaultSort) {
    final k = (p.getInt('f_kind') ?? 0).clamp(0, FilterKind.values.length - 1).toInt();
    final s = p.getInt('f_sort');
    final m = p.getInt('f_month');
    return QueueFilter(
      kind: FilterKind.values[k],
      sort: s == null ? defaultSort : SortOrder.values[s.clamp(0, 1).toInt()],
      albumId: p.getString('f_album_id'),
      albumName: p.getString('f_album_name'),
      month: m == null ? null : DateTime.fromMillisecondsSinceEpoch(m),
    );
  }
}
