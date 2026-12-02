import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_database.dart';
import 'services/gallery_repository.dart';
import 'services/staging_service.dart';

/// Both are overridden in main() once they have been opened.
final prefsProvider = Provider<SharedPreferences>(
    (ref) => throw UnimplementedError('prefsProvider must be overridden'));
final dbProvider =
    Provider<AppDatabase>((ref) => throw UnimplementedError('dbProvider must be overridden'));

final repositoryProvider =
    Provider<GalleryRepository>((ref) => GalleryRepository(ref.watch(dbProvider)));

final stagingProvider = Provider<StagingService>(
    (ref) => StagingService(ref.watch(dbProvider), ref.watch(repositoryProvider)));

/// Video mute toggle (session-wide).
final mutedProvider = StateProvider<bool>((ref) => true);
