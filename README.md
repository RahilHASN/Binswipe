# Clearlane

Swipe through your phone gallery to clean it up. Right = keep, left = mark for deletion,
up = favorite. Nothing is removed from the device until you confirm. Everything runs
on-device: no internet permission, no analytics, no ads.

## Features
Swipe deck with thumbnail-first loading, multi-step undo (last 20), Pending Delete review grid
with multi-select restore, confirm-delete summary, trash on Android 11+, filters (all, photos,
videos, screenshots, album, month/year, largest, likely blurry, oldest/newest), duplicate finder,
blur detection, large files list, streaks and daily goal, haptics, Material 3 light/dark.

## Run locally
Requires Flutter (stable), JDK 17 and an Android device or emulator.

```bash
git clone <your-repo> clearlane && cd clearlane
bash tool/setup_android.sh      # generates android/, applies manifest + minSdk 24 + icons
flutter analyze
flutter test
flutter run                     # or: flutter build apk --release
```

`tool/setup_android.sh` exists because `android/` is produced by `flutter create`, so the
Gradle files always match your installed Flutter. It is safe to re-run.

## Download the APK from GitHub Actions
1. Push to `main`. `.github/workflows/build-apk.yml` analyzes, tests and builds a release APK
   (debug-signed, fine for personal use).
2. GitHub > Actions > latest run > Artifacts > `clearlane-release-apk` (a zip containing `app-release.apk`).
3. Copy the APK to your phone, open it, and allow "Install unknown apps" for your file
   manager or browser when prompted.

## How staged delete and undo work
- Swipe left: the asset id, file size and timestamp go into the `pending_delete` table. The file is untouched.
- Swipe right / up: the id goes into `reviewed`, so it is never shown again (Settings > Reset reviewed history).
- Undo (snackbar or button) reverses the last action. The stack holds 20 actions and lives in memory;
  the pending list itself is persisted and can always be restored from the Review screen.
- Review screen: tap an item to restore it, long-press to multi-select.
- "Delete N items (X GB)" opens a summary. On confirm, Android 11+ moves items to the system trash
  (about 30 days) after the system dialog; otherwise it falls back to permanent delete with the
  system dialog. Only ids reported as removed leave `pending_delete`. Cancel keeps everything pending.
- The logic lives in `lib/core/services/staging_service.dart` (pure Dart, unit-tested with fakes).

## Decisions where the brief was ambiguous
- sqflite instead of drift (no code generation step); Riverpod 2.x; custom swipe widget instead of a card-swiper package.
- "Full resolution on settle" loads a 1600px-long-side image, not the original, to keep memory low.
- Largest/blurry/duplicate views use a one-time on-device analysis pass (file size, 64-bit dHash,
  Laplacian variance on a 128px thumbnail). Exact duplicates = same byte size and same hash.
- Blur threshold is `kBlurThreshold = 60` in `image_analysis.dart`; tune it on your own photos.
- Streak = consecutive days with at least one reviewed item. Daily goal counts reviewed items.
- Favorites: copies the file into Pictures/Clearlane Favorites (Movies/ for video). Undoing a favorite
  does not delete that copy; re-favoriting will not copy twice.
- "Show summary before deleting" off skips Clearlane's summary only; Android's own dialog still appears on 11+.
- "N left to review" is exact for the unfiltered view and approximate for album/month filters.

## Known limitations
- Not compiled in the environment where this was written: run `flutter analyze` and `flutter test` first.
- Dependency versions are best-known caret ranges; if `pub get` complains, bump them.
- Android only. HEIC/RAW thumbnails depend on the device.
- Blur and duplicate detection are heuristics; always glance at the result before confirming.
- The first analysis pass can take several minutes on 10,000+ items and needs the app open.
