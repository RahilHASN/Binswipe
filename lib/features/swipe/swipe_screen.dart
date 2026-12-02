import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/media_item.dart';
import '../../core/models/queue_filter.dart';
import '../../core/models/staging_models.dart';
import '../../core/services/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../duplicates/duplicates_screen.dart';
import '../filters/filter_sheet.dart';
import '../review/confirm_delete_sheet.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../stats/large_files_screen.dart';
import '../stats/stats_screen.dart';
import 'media_card.dart';
import 'swipe_controller.dart';
import 'swipe_deck.dart';

class SwipeScreen extends ConsumerStatefulWidget {
  const SwipeScreen({
    super.key,
    required this.limited,
    required this.onManageLimited,
    required this.onOpenSettings,
  });
  final bool limited;
  final Future<void> Function() onManageLimited;
  final Future<void> Function() onOpenSettings;

  @override
  ConsumerState<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends ConsumerState<SwipeScreen> {
  final _deck = GlobalKey<SwipeDeckState>();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(swipeProvider.notifier).load());
  }

  void _onSwiped(Decision d, MediaItem item) {
    ref.read(swipeProvider.notifier).decide(d);
    final msg = switch (d) {
      Decision.keep => 'Kept',
      Decision.delete => 'Marked for deletion',
      Decision.favorite => 'Added to favorites',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(milliseconds: 2200),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 150),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => ref.read(swipeProvider.notifier).undo(),
        ),
      ));
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) ref.read(swipeProvider.notifier).load();
  }

  Future<void> _filter() async {
    final cur = ref.read(swipeProvider).filter;
    final f = await showModalBottomSheet<QueueFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FilterSheet(current: cur),
    );
    if (f != null && mounted) ref.read(swipeProvider.notifier).load(filter: f);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(swipeProvider);
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(swipeProvider.notifier);
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clearlane'),
        actions: [
          IconButton(
            tooltip: 'Filter: ${s.filter.label}',
            icon: const Icon(Icons.tune),
            onPressed: _filter,
          ),
          IconButton(
            tooltip: 'Review marked items',
            icon: Badge(
              isLabelVisible: s.pendingCount > 0,
              label: Text('${s.pendingCount}'),
              child: const Icon(Icons.delete_outline),
            ),
            onPressed: () => _open(const ReviewScreen()),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'dups':
                  _open(const DuplicatesScreen());
                  break;
                case 'large':
                  _open(const LargeFilesScreen());
                  break;
                case 'stats':
                  _open(const StatsScreen());
                  break;
                case 'settings':
                  _open(const SettingsScreen());
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'dups', child: Text('Duplicates')),
              PopupMenuItem(value: 'large', child: Text('Large files')),
              PopupMenuItem(value: 'stats', child: Text('Stats')),
              PopupMenuItem(value: 'settings', child: Text('Settings')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.limited)
              Container(
                color: t.colorScheme.secondaryContainer,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Expanded(child: Text('Limited access: only selected photos are visible.')),
                    TextButton(onPressed: widget.onManageLimited, child: const Text('Manage')),
                    TextButton(onPressed: widget.onOpenSettings, child: const Text('Settings')),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.pendingCount} items marked, ${formatBytes(s.pendingBytes)} to free',
                          style: t.textTheme.titleSmall,
                        ),
                      ),
                      Text('${s.remaining} left to review', style: t.textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: s.progress, minHeight: 6),
                  const SizedBox(height: 4),
                  Text(
                    'Today ${s.todayReviewed}/${settings.dailyGoal}'
                    '${s.todayReviewed >= settings.dailyGoal ? ' ✓ goal reached' : ''}'
                    ' · ${s.filter.label}',
                    style: t.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: _body(s, settings),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _RoundButton(
                    icon: Icons.close,
                    label: 'Delete',
                    color: AppTheme.deleteColor,
                    onTap: s.queue.isEmpty ? null : () => _deck.currentState?.swipe(Decision.delete),
                  ),
                  _RoundButton(
                    icon: Icons.undo,
                    label: 'Undo',
                    color: t.colorScheme.primary,
                    small: true,
                    onTap: s.canUndo ? ctrl.undo : null,
                  ),
                  if (settings.favoritesEnabled)
                    _RoundButton(
                      icon: Icons.star,
                      label: 'Favorite',
                      color: AppTheme.favoriteColor,
                      small: true,
                      onTap: s.queue.isEmpty
                          ? null
                          : () => _deck.currentState?.swipe(Decision.favorite),
                    ),
                  _RoundButton(
                    icon: Icons.check,
                    label: 'Keep',
                    color: AppTheme.keepColor,
                    onTap: s.queue.isEmpty ? null : () => _deck.currentState?.swipe(Decision.keep),
                  ),
                ],
              ),
            ),
            if (s.pendingCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.deleteColor,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.delete_forever),
                    label: Text('Delete ${s.pendingCount} items (${formatBytes(s.pendingBytes)})'),
                    onPressed: () async {
                      await runDeleteFlow(context, ref);
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(SwipeState s, AppSettings settings) {
    if (s.loading && s.queue.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (s.queue.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.done_all, size: 64),
            const SizedBox(height: 12),
            Text(s.filter.usesAnalysis ? 'Nothing matches yet' : 'All caught up!',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              s.filter.usesAnalysis
                  ? 'Open Filter and run "Analyze library" first.'
                  : 'No more unreviewed items in this view.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 8, children: [
              if (s.pendingCount > 0)
                FilledButton.tonal(
                  onPressed: () => _open(const ReviewScreen()),
                  child: const Text('Review marked items'),
                ),
              OutlinedButton(onPressed: _filter, child: const Text('Change filter')),
            ]),
          ],
        ),
      );
    }
    return SwipeDeck(
      key: _deck,
      items: s.queue,
      favoritesEnabled: settings.favoritesEnabled,
      haptics: settings.haptics,
      onSwiped: _onSwiped,
      cardBuilder: (context, item, isTop) => MediaCard(item: item, isTop: isTop),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.small = false,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filled(
          onPressed: onTap,
          iconSize: small ? 22 : 32,
          style: IconButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            padding: EdgeInsets.all(small ? 12 : 18),
          ),
          icon: Icon(icon),
        ),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
