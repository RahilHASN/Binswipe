import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/analysis_row.dart';
import '../../core/models/staging_models.dart';
import '../../core/providers.dart';
import '../../core/services/analysis_service.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/analysis_panel.dart';
import '../../core/widgets/asset_thumb.dart';
import '../swipe/swipe_controller.dart';

class DuplicatesScreen extends ConsumerStatefulWidget {
  const DuplicatesScreen({super.key});

  @override
  ConsumerState<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends ConsumerState<DuplicatesScreen> {
  List<List<AnalysisRow>> _groups = [];
  final _keeper = <String, String>{};
  bool _loading = true;

  String _key(List<AnalysisRow> g) => '${g.first.size}:${g.first.hash}';

  /// "Best" = most pixels, then biggest file, then oldest.
  AnalysisRow _best(List<AnalysisRow> g) {
    final l = [...g]..sort((a, b) {
        final p = b.pixels.compareTo(a.pixels);
        if (p != 0) return p;
        final s = b.size.compareTo(a.size);
        if (s != 0) return s;
        return a.createdMs.compareTo(b.createdMs);
      });
    return l.first;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final g = await ref.read(repositoryProvider).duplicateGroups();
    if (!mounted) return;
    setState(() {
      _groups = g;
      _loading = false;
    });
  }

  Future<void> _apply(List<AnalysisRow> g, String keepId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final others = g
        .where((r) => r.id != keepId)
        .map((r) => PendingItem(id: r.id, size: r.size, markedAtMs: now))
        .toList();
    await ref.read(stagingProvider).markDeleteBatch(others, keepIds: [keepId]);
    if (!mounted) return;
    setState(() => _groups = _groups.where((x) => _key(x) != _key(g)).toList());
    await ref.read(swipeProvider.notifier).refreshCounters();
  }

  Future<void> _keepBestAll() async {
    for (final g in [..._groups]) {
      await _apply(g, _best(g).id);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AnalysisState>(analysisProvider, (prev, next) {
      if (prev != null && prev.revision != next.revision) _load();
    });
    final t = Theme.of(context);
    final savings = _groups.fold<int>(0, (a, g) => a + g.first.size * (g.length - 1));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Duplicates'),
        actions: [
          if (_groups.isNotEmpty)
            TextButton(onPressed: _keepBestAll, child: const Text('Keep best in all')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const AnalysisPanel(),
                if (_groups.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No exact duplicates found.')),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${_groups.length} groups · up to ${formatBytes(savings)} can be freed. '
                      'Tap a photo to choose which one to keep.',
                      style: t.textTheme.bodyMedium,
                    ),
                  ),
                  for (final g in _groups) _groupCard(g),
                ],
              ],
            ),
    );
  }

  Widget _groupCard(List<AnalysisRow> g) {
    final best = _best(g);
    final keepId = _keeper[_key(g)] ?? best.id;
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${g.length} copies · ${formatBytes(g.first.size)} each',
                style: t.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: g.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final r = g[i];
                  final keep = r.id == keepId;
                  return GestureDetector(
                    onTap: () => setState(() => _keeper[_key(g)] = r.id),
                    child: Container(
                      width: 110,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: keep ? t.colorScheme.primary : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AssetThumb(id: r.id, size: 260),
                            Positioned(
                              left: 4,
                              top: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: keep ? t.colorScheme.primary : Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  keep ? 'KEEP' : dateLabel(r.created),
                                  style: const TextStyle(color: Colors.white, fontSize: 10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton.tonal(
                  onPressed: () => _apply(g, best.id),
                  child: const Text('Keep best, mark rest'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => _apply(g, keepId),
                  child: const Text('Keep selected'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
