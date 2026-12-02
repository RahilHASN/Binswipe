import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../core/models/media_item.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';

/// Thumbnail first, higher-resolution image (or video player) once the card
/// has settled on top for a moment, so fast swiping never waits on big files.
class MediaCard extends ConsumerStatefulWidget {
  const MediaCard({super.key, required this.item, required this.isTop});
  final MediaItem item;
  final bool isTop;

  @override
  ConsumerState<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends ConsumerState<MediaCard> {
  Uint8List? _thumb;
  Uint8List? _full;
  VideoPlayerController? _video;
  Timer? _settle;
  bool _loadingVideo = false;

  @override
  void initState() {
    super.initState();
    _loadThumb();
    if (widget.isTop) {
      _settle = Timer(const Duration(milliseconds: 250), _loadFull);
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    _video?.dispose();
    super.dispose();
  }

  Future<void> _loadThumb() async {
    final b = await ref.read(repositoryProvider).thumbnail(widget.item, longSide: 600);
    if (!mounted) return;
    setState(() => _thumb = b);
  }

  Future<void> _loadFull() async {
    if (!mounted) return;
    final repo = ref.read(repositoryProvider);
    if (widget.item.isVideo) {
      if (_video != null || _loadingVideo) return;
      _loadingVideo = true;
      final f = await repo.videoFile(widget.item);
      if (f == null || !mounted) {
        _loadingVideo = false;
        return;
      }
      final c = VideoPlayerController.file(f);
      try {
        await c.initialize();
      } catch (_) {
        await c.dispose();
        _loadingVideo = false;
        return;
      }
      if (!mounted) {
        await c.dispose();
        return;
      }
      await c.setLooping(true);
      await c.setVolume(ref.read(mutedProvider) ? 0 : 1);
      setState(() => _video = c);
    } else {
      final b = await repo.thumbnail(widget.item, longSide: 1600, quality: 92);
      if (!mounted) return;
      setState(() => _full = b);
    }
  }

  Future<void> _toggle() async {
    final v = _video;
    if (v == null) {
      await _loadFull();
      return;
    }
    if (v.value.isPlaying) {
      await v.pause();
    } else {
      await v.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(mutedProvider, (_, muted) => _video?.setVolume(muted ? 0 : 1));
    final muted = ref.watch(mutedProvider);
    final item = widget.item;
    final image = _full ?? _thumb;
    final v = _video;

    return GestureDetector(
      onTap: item.isVideo ? _toggle : null,
      child: Card(
        clipBehavior: Clip.antiAlias,
        elevation: 4,
        margin: EdgeInsets.zero,
        color: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              Image.memory(image, fit: BoxFit.contain, gaplessPlayback: true)
            else
              const Center(child: CircularProgressIndicator()),
            if (v != null)
              Center(
                child: AspectRatio(
                  aspectRatio: v.value.aspectRatio,
                  child: VideoPlayer(v),
                ),
              ),
            if (item.isVideo)
              Center(
                child: v == null
                    ? const Icon(Icons.play_circle_fill, size: 72, color: Colors.white70)
                    : ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: v,
                        builder: (_, val, __) => val.isPlaying
                            ? const SizedBox.shrink()
                            : const Icon(Icons.play_circle_fill,
                                size: 72, color: Colors.white70),
                      ),
              ),
            if (item.isVideo)
              Positioned(
                top: 12,
                right: 12,
                child: IconButton.filledTonal(
                  onPressed: () => ref.read(mutedProvider.notifier).state = !muted,
                  icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: Text(
                  item.isVideo
                      ? '${dateLabel(item.created)} · ${durationLabel(item.duration)}'
                      : dateLabel(item.created),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
