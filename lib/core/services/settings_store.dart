import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/queue_filter.dart';
import '../providers.dart';

class AppSettings {
  const AppSettings({
    this.defaultSort = SortOrder.newest,
    this.haptics = true,
    this.useTrash = true,
    this.confirmBeforeDelete = true,
    this.favoritesEnabled = true,
    this.copyFavoritesToAlbum = true,
    this.dailyGoal = 50,
  });

  final SortOrder defaultSort;
  final bool haptics;
  final bool useTrash;
  final bool confirmBeforeDelete;
  final bool favoritesEnabled;
  final bool copyFavoritesToAlbum;
  final int dailyGoal;

  AppSettings copyWith({
    SortOrder? defaultSort,
    bool? haptics,
    bool? useTrash,
    bool? confirmBeforeDelete,
    bool? favoritesEnabled,
    bool? copyFavoritesToAlbum,
    int? dailyGoal,
  }) =>
      AppSettings(
        defaultSort: defaultSort ?? this.defaultSort,
        haptics: haptics ?? this.haptics,
        useTrash: useTrash ?? this.useTrash,
        confirmBeforeDelete: confirmBeforeDelete ?? this.confirmBeforeDelete,
        favoritesEnabled: favoritesEnabled ?? this.favoritesEnabled,
        copyFavoritesToAlbum: copyFavoritesToAlbum ?? this.copyFavoritesToAlbum,
        dailyGoal: dailyGoal ?? this.dailyGoal,
      );
}

class SettingsNotifier extends Notifier<AppSettings> {
  late SharedPreferences _p;

  @override
  AppSettings build() {
    _p = ref.read(prefsProvider);
    return AppSettings(
      defaultSort: SortOrder.values[(_p.getInt('s_sort') ?? 0).clamp(0, 1).toInt()],
      haptics: _p.getBool('s_haptics') ?? true,
      useTrash: _p.getBool('s_trash') ?? true,
      confirmBeforeDelete: _p.getBool('s_confirm') ?? true,
      favoritesEnabled: _p.getBool('s_fav') ?? true,
      copyFavoritesToAlbum: _p.getBool('s_fav_copy') ?? true,
      dailyGoal: _p.getInt('s_goal') ?? 50,
    );
  }

  void update(AppSettings s) {
    state = s;
    _p.setInt('s_sort', s.defaultSort.index);
    _p.setBool('s_haptics', s.haptics);
    _p.setBool('s_trash', s.useTrash);
    _p.setBool('s_confirm', s.confirmBeforeDelete);
    _p.setBool('s_fav', s.favoritesEnabled);
    _p.setBool('s_fav_copy', s.copyFavoritesToAlbum);
    _p.setInt('s_goal', s.dailyGoal);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
