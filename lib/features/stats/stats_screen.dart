import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/staging_models.dart';
import '../../core/providers.dart';
import '../../core/services/settings_store.dart';
import '../../core/utils/format.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(settingsProvider).dailyGoal;
    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: FutureBuilder<StatsData>(
        future: ref.read(repositoryProvider).stats(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final s = snap.data!;
          final t = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _Tile(Icons.cleaning_services_outlined, 'Space freed', formatBytes(s.totalFreed)),
              _Tile(Icons.delete_sweep_outlined, 'Items deleted', '${s.totalDeleted}'),
              _Tile(Icons.swipe, 'Items reviewed', '${s.totalReviewed}'),
              _Tile(Icons.local_fire_department_outlined, 'Current streak',
                  '${s.streak} day${s.streak == 1 ? '' : 's'}'),
              const SizedBox(height: 8),
              Text('Daily goal: clear $goal today', style: t.textTheme.titleSmall),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: (s.todayReviewed / goal).clamp(0.0, 1.0).toDouble(), minHeight: 8),
              const SizedBox(height: 4),
              Text('${s.todayReviewed} / $goal reviewed today', style: t.textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: Text(value, style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}
