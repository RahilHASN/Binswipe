import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/queue_filter.dart';
import '../../core/providers.dart';
import '../../core/services/settings_store.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('Default sort'),
            trailing: DropdownButton<SortOrder>(
              value: s.defaultSort,
              onChanged: (v) {
                if (v != null) n.update(s.copyWith(defaultSort: v));
              },
              items: const [
                DropdownMenuItem(value: SortOrder.newest, child: Text('Newest first')),
                DropdownMenuItem(value: SortOrder.oldest, child: Text('Oldest first')),
              ],
            ),
            subtitle: const Text('Applies the next time you change the filter.'),
          ),
          SwitchListTile(
            title: const Text('Haptic feedback'),
            value: s.haptics,
            onChanged: (v) => n.update(s.copyWith(haptics: v)),
          ),
          SwitchListTile(
            title: const Text('Move to trash (not permanent)'),
            subtitle: const Text('Android 11+ keeps trashed items for about 30 days. '
                'Off = permanent delete.'),
            value: s.useTrash,
            onChanged: (v) => n.update(s.copyWith(useTrash: v)),
          ),
          SwitchListTile(
            title: const Text('Show summary before deleting'),
            subtitle: const Text('Android may still show its own confirmation.'),
            value: s.confirmBeforeDelete,
            onChanged: (v) => n.update(s.copyWith(confirmBeforeDelete: v)),
          ),
          SwitchListTile(
            title: const Text('Swipe up to favorite'),
            value: s.favoritesEnabled,
            onChanged: (v) => n.update(s.copyWith(favoritesEnabled: v)),
          ),
          SwitchListTile(
            title: const Text('Copy favorites to "Clearlane Favorites" album'),
            subtitle: const Text('Creates a copy of each favorited item.'),
            value: s.copyFavoritesToAlbum,
            onChanged: s.favoritesEnabled
                ? (v) => n.update(s.copyWith(copyFavoritesToAlbum: v))
                : null,
          ),
          ListTile(
            title: Text('Daily goal: ${s.dailyGoal} items'),
            subtitle: Slider(
              min: 10,
              max: 200,
              divisions: 19,
              value: s.dailyGoal.clamp(10, 200).toDouble(),
              label: '${s.dailyGoal}',
              onChanged: (v) => n.update(s.copyWith(dailyGoal: v.round())),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Reset reviewed history'),
            subtitle: const Text('Kept photos will appear in the deck again.'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Reset reviewed history?'),
                  content: const Text(
                      'Items you kept will be shown again. Items marked for deletion stay marked.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Reset')),
                  ],
                ),
              );
              if (ok == true) {
                await ref.read(repositoryProvider).resetReviewed();
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Reviewed history cleared')));
                }
              }
            },
          ),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Privacy'),
            subtitle: Text('Clearlane has no internet permission, no analytics and no ads. '
                'All processing happens on your device.'),
          ),
        ],
      ),
    );
  }
}
