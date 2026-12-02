import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/staging_models.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/asset_thumb.dart';
import '../swipe/swipe_controller.dart';
import 'confirm_delete_sheet.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  List<PendingItem> _items = [];
  final _selected = <String>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ref.read(stagingProvider).pendingItems();
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected.removeWhere((id) => !items.any((i) => i.id == id));
      _loading = false;
    });
  }

  Future<void> _restore(Set<String> ids) async {
    await ref.read(stagingProvider).restore(ids);
    if (!mounted) return;
    setState(() {
      _items = _items.where((i) => !ids.contains(i.id)).toList();
      _selected.removeAll(ids);
    });
    await ref.read(swipeProvider.notifier).refreshCounters();
  }

  void _toggle(String id) => setState(() {
        if (!_selected.remove(id)) _selected.add(id);
      });

  @override
  Widget build(BuildContext context) {
    final selecting = _selected.isNotEmpty;
    final bytes = _items.fold<int>(0, (a, b) => a + b.size);
    return Scaffold(
      appBar: AppBar(
        leading: selecting
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear))
            : null,
        title: Text(selecting ? '${_selected.length} selected' : 'Marked for deletion'),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'Select all',
              icon: const Icon(Icons.select_all),
              onPressed: () => setState(() => _selected.addAll(_items.map((i) => i.id))),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('Nothing marked for deletion.'))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Tap an item to restore it. Long-press to select several.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Expanded(
                      child: GridView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final it = _items[i];
                          final sel = _selected.contains(it.id);
                          return InkWell(
                            onTap: selecting ? () => _toggle(it.id) : () => _restore({it.id}),
                            onLongPress: () => _toggle(it.id),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AssetThumb(id: it.id, size: 300),
                                if (sel)
                                  Container(
                                    color: Colors.black54,
                                    child: const Icon(Icons.check_circle,
                                        color: Colors.white, size: 36),
                                  ),
                                Positioned(
                                  left: 4,
                                  bottom: 4,
                                  child: Text(
                                    formatBytes(it.size),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      shadows: [Shadow(blurRadius: 3)],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: _items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: selecting
                    ? FilledButton.icon(
                        icon: const Icon(Icons.restore),
                        label: Text('Restore ${_selected.length}'),
                        onPressed: () => _restore({..._selected}),
                      )
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
                        icon: const Icon(Icons.delete_forever),
                        label: Text('Delete ${_items.length} items (${formatBytes(bytes)})'),
                        onPressed: () async {
                          await runDeleteFlow(context, ref);
                          await _load();
                        },
                      ),
              ),
            ),
    );
  }
}
