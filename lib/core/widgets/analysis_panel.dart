import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/analysis_service.dart';

/// Shows library-analysis status and a start/stop button.
class AnalysisPanel extends ConsumerWidget {
  const AnalysisPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(analysisProvider);
    final ctrl = ref.read(analysisProvider.notifier);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.running
                  ? 'Analyzing ${s.done} / ${s.total}…'
                  : '${s.analyzedCount} items indexed',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Reads file sizes and tiny thumbnails on this device to find '
              'duplicates, blurry shots and big files. Nothing leaves your phone.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (s.running) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: s.total == 0 ? null : s.done / s.total),
            ],
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: s.running ? ctrl.cancel : ctrl.start,
              child: Text(s.running
                  ? 'Stop'
                  : (s.analyzedCount == 0 ? 'Analyze library' : 'Update analysis')),
            ),
          ],
        ),
      ),
    );
  }
}
