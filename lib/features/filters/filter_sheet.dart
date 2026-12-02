import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/queue_filter.dart';
import '../../core/providers.dart';
import '../../core/services/gallery_repository.dart';
import '../../core/widgets/analysis_panel.dart';

class FilterSheet extends ConsumerStatefulWidget {
  const FilterSheet({super.key, required this.current});
  final QueueFilter current;

  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  late QueueFilter _f = widget.current;

  static const _simple = {
    FilterKind.all: 'All',
    FilterKind.photos: 'Photos only',
    FilterKind.videos: 'Videos only',
    FilterKind.screenshots: 'Screenshots',
    FilterKind.largest: 'Largest first',
    FilterKind.blurry: 'Likely blurry',
  };

  Future<void> _pickAlbum() async {
    final albums = await ref.read(repositoryProvider).albums();
    if (!mounted) return;
    final a = await showDialog<AlbumInfo>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Choose album'),
        children: [
          SizedBox(
            width: double.maxFinite,
            height: 360,
            child: ListView(
              children: [
                for (final al in albums)
                  ListTile(
                    title: Text(al.name),
                    trailing: Text('${al.count}'),
                    onTap: () => Navigator.pop(context, al),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (a != null) {
      setState(() => _f = _f.copyWith(kind: FilterKind.album, albumId: a.id, albumName: a.name));
    }
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _f.month ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
      helpText: 'Pick any day in the month',
      initialDatePickerMode: DatePickerMode.year,
    );
    if (d != null) {
      setState(() => _f = _f.copyWith(kind: FilterKind.month, month: DateTime(d.year, d.month)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Show', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final e in _simple.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _f.kind == e.key,
                    onSelected: (_) => setState(() => _f = _f.copyWith(kind: e.key)),
                  ),
                ChoiceChip(
                  label: Text(_f.kind == FilterKind.album ? 'Album: ${_f.albumName}' : 'Album…'),
                  selected: _f.kind == FilterKind.album,
                  onSelected: (_) => _pickAlbum(),
                ),
                ChoiceChip(
                  label: Text(_f.kind == FilterKind.month && _f.month != null
                      ? _f.label
                      : 'Month / year…'),
                  selected: _f.kind == FilterKind.month,
                  onSelected: (_) => _pickMonth(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Order', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<SortOrder>(
              segments: const [
                ButtonSegment(value: SortOrder.newest, label: Text('Newest first')),
                ButtonSegment(value: SortOrder.oldest, label: Text('Oldest first')),
              ],
              selected: {_f.sort},
              onSelectionChanged: _f.usesAnalysis
                  ? null
                  : (s) => setState(() => _f = _f.copyWith(sort: s.first)),
            ),
            if (_f.usesAnalysis) ...[
              const SizedBox(height: 12),
              Text(
                'This view uses the library analysis index. Run it once, then pick Apply.',
                style: t.textTheme.bodySmall,
              ),
              const AnalysisPanel(),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, _f),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
