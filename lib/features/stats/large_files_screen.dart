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

class LargeFilesScreen extends ConsumerStatefulWidget {
  const LargeFilesScreen({super.key});

  @override
  ConsumerState<LargeFilesScreen> createState() => _LargeFilesScreenState();
}

class _LargeFilesScreenState extends ConsumerState<LargeFilesScreen> {
  List<AnalysisRow> _rows = [];
  int? _kind; // null all, 1 photos, 2 videos
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await ref.read(repositoryProvider).largestRows(limit: 200, kind: _kind);
    if (!mounted) return;
    setState(() {
      _rows = r;
      _loading = false;
    });
  }

  Future<void> _mark(AnalysisRow r) async {
    await ref.read(stagingProvider).markDeleteBatch([
      PendingItem(id: r.id, size: r.size, markedAtMs: DateTime.now().millisecondsSinceEpoch)
    ]);
    setState(() => _rows = _rows.where((x) => x.id != r.id).toList());
    await ref.read(swipeProvider.notifier).refreshCounters();
  }

  Future<void> _keep(AnalysisRow r) async {
    await ref.read(stagingProvider).keepBatch([r.id]);
    setState(() => _rows = _rows.where((x) => x.id != r.id).toList());
    await ref.read(swipeProvider.notifier).refreshCounters();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AnalysisState>(analysisProvider, (prev, next) {
      if (prev != null && prev.revision != next.revision) _load();
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Large files')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const AnalysisPanel(),
                SegmentedButton<int?>(
                  segments: const [
                    ButtonSegment(value: null, label: Text('All')),
                    ButtonSegment(value: 2, label: Text('Videos')),
                    ButtonSegment(value: 1, label: Text('Photos')),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) {
                    _kind = s.first;
                    _load();
                  },
                ),
                const SizedBox(height: 8),
                if (_rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Run the analysis to list your biggest files.')),
                  ),
                for (final r in _rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox(
                      width: 56,
                      height: 56,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AssetThumb(id: r.id, size: 160),
                      ),
                    ),
                    title: Text(formatBytes(r.size)),
                    subtitle: Text('${r.isVideo ? 'Video' : 'Photo'} · ${dateLabel(r.created)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Mark for deletion',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _mark(r),
                        ),
                        IconButton(
                          tooltip: 'Keep',
                          icon: const Icon(Icons.check),
                          onPressed: () => _keep(r),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
