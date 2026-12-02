import 'package:clearlane/core/models/staging_models.dart';
import 'package:clearlane/core/services/staging_service.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeStore implements StagingStore {
  final pendingMap = <String, PendingItem>{};
  final reviewed = <String, Decision>{};
  int reviewedToday = 0;
  int deletedTotal = 0;
  int freedTotal = 0;
  final forgotten = <String>{};

  @override
  Future<void> addPending(PendingItem item) async => pendingMap[item.id] = item;

  @override
  Future<void> removePending(Iterable<String> ids) async {
    for (final id in ids) {
      pendingMap.remove(id);
    }
  }

  @override
  Future<List<PendingItem>> pending() async => pendingMap.values.toList();

  @override
  Future<PendingSummary> pendingSummary() async => PendingSummary(
      pendingMap.length, pendingMap.values.fold<int>(0, (a, b) => a + b.size));

  @override
  Future<void> markReviewed(String id, Decision decision) async => reviewed[id] = decision;

  @override
  Future<void> unmarkReviewed(String id) async => reviewed.remove(id);

  @override
  Future<void> recordDay({int reviewed = 0, int deleted = 0, int freed = 0}) async {
    reviewedToday += reviewed;
    deletedTotal += deleted;
    freedTotal += freed;
  }

  @override
  Future<void> forgetAssets(Iterable<String> ids) async => forgotten.addAll(ids);
}

class FakeGateway implements GalleryGateway {
  /// null = delete everything requested; otherwise only these ids.
  Set<String>? onlyRemove;
  bool throwOnDelete = false;
  final deleteCalls = <List<String>>[];
  final favorited = <String>[];
  bool lastPreferTrash = false;

  @override
  Future<Set<String>> deleteAssets(List<String> ids, {required bool preferTrash}) async {
    deleteCalls.add(ids);
    lastPreferTrash = preferTrash;
    if (throwOnDelete) throw StateError('boom');
    return onlyRemove ?? ids.toSet();
  }

  @override
  Future<void> copyToFavorites(String id) async => favorited.add(id);
}

PendingItem item(String id, int size) =>
    PendingItem(id: id, size: size, markedAtMs: 1);

void main() {
  late FakeStore store;
  late FakeGateway gateway;
  late StagingService svc;

  setUp(() {
    store = FakeStore();
    gateway = FakeGateway();
    svc = StagingService(store, gateway);
  });

  group('staging', () {
    test('marking for deletion stores the item and never calls the gateway', () async {
      await svc.markDelete(item('a', 1000));
      await svc.markDelete(item('b', 2000));
      final s = await svc.summary();
      expect(s.count, 2);
      expect(s.bytes, 3000);
      expect(gateway.deleteCalls, isEmpty);
    });

    test('keep records reviewed and does not stage a delete', () async {
      await svc.keep('a');
      expect(store.reviewed['a'], Decision.keep);
      expect(store.pendingMap, isEmpty);
    });

    test('favorite copies to album only when requested', () async {
      await svc.favorite('a', copyToAlbum: true);
      await svc.favorite('b');
      expect(gateway.favorited, ['a']);
      expect(store.reviewed['b'], Decision.favorite);
    });
  });

  group('undo', () {
    test('undo reverses delete, keep and favorite in reverse order', () async {
      await svc.keep('k');
      await svc.markDelete(item('d', 10));
      await svc.favorite('f');

      expect((await svc.undo())!.id, 'f');
      expect(store.reviewed.containsKey('f'), isFalse);
      expect((await svc.undo())!.id, 'd');
      expect(store.pendingMap, isEmpty);
      expect((await svc.undo())!.id, 'k');
      expect(store.reviewed, isEmpty);
      expect(await svc.undo(), isNull);
      expect(store.reviewedToday, 0);
    });

    test('keeps the last 20 actions only', () async {
      for (var i = 0; i < 25; i++) {
        await svc.keep('id$i');
      }
      expect(svc.undoDepth, 20);
      var undone = 0;
      while (await svc.undo() != null) {
        undone++;
      }
      expect(undone, 20);
      expect(store.reviewed.keys.toSet(), {for (var i = 0; i < 5; i++) 'id$i'});
    });

    test('payload comes back with the undo entry', () async {
      await svc.keep('a', payload: 'card-a');
      expect((await svc.undo())!.payload, 'card-a');
    });
  });

  group('restore', () {
    test('restore removes items from pending and from the undo stack', () async {
      await svc.markDelete(item('a', 1));
      await svc.markDelete(item('b', 2));
      await svc.markDelete(item('c', 3));
      await svc.restore({'a', 'c'});
      expect(store.pendingMap.keys, ['b']);
      expect(svc.undoDepth, 1);
    });
  });

  group('confirm delete', () {
    test('deletes everything, clears pending, records stats', () async {
      await svc.markDelete(item('a', 100));
      await svc.markDelete(item('b', 200));
      final out = await svc.confirmDelete(preferTrash: true);
      expect(out.deleted, 2);
      expect(out.freedBytes, 300);
      expect(store.pendingMap, isEmpty);
      expect(store.deletedTotal, 2);
      expect(store.freedTotal, 300);
      expect(store.forgotten, {'a', 'b'});
      expect(gateway.lastPreferTrash, isTrue);
    });

    test('cancelled system dialog keeps everything pending', () async {
      await svc.markDelete(item('a', 100));
      gateway.onlyRemove = {};
      final out = await svc.confirmDelete(preferTrash: true);
      expect(out.cancelled, isTrue);
      expect(store.pendingMap.keys, ['a']);
      expect(store.deletedTotal, 0);
      expect(store.freedTotal, 0);
    });

    test('partial delete clears only what was really deleted', () async {
      await svc.markDelete(item('a', 100));
      await svc.markDelete(item('b', 200));
      gateway.onlyRemove = {'b'};
      final out = await svc.confirmDelete(preferTrash: false);
      expect(out.partial, isTrue);
      expect(out.freedBytes, 200);
      expect(store.pendingMap.keys, ['a']);
      expect(gateway.lastPreferTrash, isFalse);
    });

    test('gateway failure keeps everything pending and reports an error', () async {
      await svc.markDelete(item('a', 100));
      gateway.throwOnDelete = true;
      final out = await svc.confirmDelete(preferTrash: true);
      expect(out.failed, isTrue);
      expect(store.pendingMap.keys, ['a']);
    });

    test('ids the gateway invents are ignored', () async {
      await svc.markDelete(item('a', 100));
      gateway.onlyRemove = {'a', 'zzz'};
      final out = await svc.confirmDelete(preferTrash: true);
      expect(out.deleted, 1);
    });

    test('onlyIds limits what is sent to the gateway', () async {
      await svc.markDelete(item('a', 100));
      await svc.markDelete(item('b', 200));
      await svc.confirmDelete(preferTrash: true, onlyIds: {'b'});
      expect(gateway.deleteCalls.single, ['b']);
      expect(store.pendingMap.keys, ['a']);
    });

    test('deleted items drop out of the undo stack', () async {
      await svc.markDelete(item('a', 100));
      await svc.keep('k');
      await svc.confirmDelete(preferTrash: true);
      expect(svc.undoDepth, 1);
      expect((await svc.undo())!.id, 'k');
    });

    test('nothing pending means no gateway call', () async {
      final out = await svc.confirmDelete(preferTrash: true);
      expect(out.requested, 0);
      expect(gateway.deleteCalls, isEmpty);
    });
  });
}
