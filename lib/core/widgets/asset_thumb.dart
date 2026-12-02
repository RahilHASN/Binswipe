import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/gallery_repository.dart';

/// Square thumbnail for grids and lists, loaded lazily by asset id.
class AssetThumb extends ConsumerStatefulWidget {
  const AssetThumb({super.key, required this.id, this.size = 220});
  final String id;
  final int size;

  @override
  ConsumerState<AssetThumb> createState() => _AssetThumbState();
}

class _AssetThumbState extends ConsumerState<AssetThumb> {
  late Future<ThumbResult> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(repositoryProvider).thumbById(widget.id, widget.size);
  }

  @override
  void didUpdateWidget(AssetThumb old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.size != widget.size) {
      _future = ref.read(repositoryProvider).thumbById(widget.id, widget.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surfaceContainerHighest;
    return FutureBuilder<ThumbResult>(
      future: _future,
      builder: (context, snap) {
        final r = snap.data;
        if (r == null || r.bytes == null) {
          return ColoredBox(
            color: bg,
            child: snap.connectionState == ConnectionState.done
                ? const Icon(Icons.broken_image_outlined, size: 20)
                : null,
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(r.bytes!, fit: BoxFit.cover, gaplessPlayback: true),
            if (r.isVideo)
              const Positioned(
                right: 4,
                bottom: 4,
                child: Icon(Icons.videocam, size: 16, color: Colors.white),
              ),
          ],
        );
      },
    );
  }
}
