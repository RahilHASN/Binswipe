import 'package:photo_manager/photo_manager.dart';

/// Thin wrapper so UI code never touches photo_manager types directly.
/// Only the repository reads [entity].
class MediaItem {
  const MediaItem(this.entity);
  final AssetEntity entity;

  String get id => entity.id;
  bool get isVideo => entity.type == AssetType.video;
  DateTime get created => entity.createDateTime;
  Duration get duration => Duration(seconds: entity.duration);
}
