import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/staging_models.dart';
import '../../core/providers.dart';
import '../../core/services/settings_store.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/asset_thumb.dart';
import '../swipe/swipe_controller.dart';

/// Shows the confirmation summary (unless disabled in settings), runs the
/// delete, and reports the outcome. Never deletes without the user pressing
/// a delete button; the Android system dialog may add its own confirmation.
Future<void> runDeleteFlow(BuildContext context, WidgetRef ref, {Set<String>? onlyIds}) async {
  final staging = ref.read(stagingProvider);
  final settings = ref.read(settingsProvider);
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context, rootNavigator: true);

  var items = await staging.pendingItems();
  if (onlyIds != null) items = items.where((i) => onlyIds.contains(i.id)).toList();
  if (items.isEmpty || !context.mounted) return;

  if (settings.confirmBeforeDelete) {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ConfirmDeleteSheet(items: items, useTrash: settings.useTrash),
    );
    if (ok != true || !context.mounted) return;
  }

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  final outcome = await staging.confirmDelete(preferTrash: settings.useTrash, onlyIds: onlyIds);
  nav.pop();
  await ref.read(swipeProvider.notifier).refreshCounters();

  final String msg;
  if (outcome.failed) {
    msg = 'Delete failed. Nothing was removed.';
  } else if (outcome.cancelled) {
    msg = 'Cancelled. Your items are still marked.';
  } else if (outcome.partial) {
    msg = 'Deleted ${outcome.deleted} of ${outcome.requested}. The rest are still marked.';
  } else {
    msg = 'Deleted ${outcome.deleted} items, freed ${formatBytes(outcome.freedBytes)}'
        '${settings.useTrash ? ' (recoverable from trash for ~30 days)' : ''}';
  }
  messenger.showSnackBar(SnackBar(content: Text(msg)));
}

class ConfirmDeleteSheet extends StatelessWidget {
  const ConfirmDeleteSheet({super.key, required this.items, required this.useTrash});
  final List<PendingItem> items;
  final bool useTrash;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final bytes = items.fold<int>(0, (a, b) => a + b.size);
    final shown = items.take(24).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delete ${items.length} items?', style: t.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('${formatBytes(bytes)} will be freed.', style: t.textTheme.bodyLarge),
            const SizedBox(height: 4),
            Text(
              useTrash
                  ? 'Items go to the system trash where supported (Android 11+), recoverable for about 30 days. Android may ask you to confirm.'
                  : 'Items are deleted permanently. Android may ask you to confirm.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6, mainAxisSpacing: 4, crossAxisSpacing: 4),
                itemCount: shown.length,
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: AssetThumb(id: shown[i].id, size: 140),
                ),
              ),
            ),
            if (items.length > shown.length)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('+ ${items.length - shown.length} more', style: t.textTheme.bodySmall),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text('Delete ${items.length}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
