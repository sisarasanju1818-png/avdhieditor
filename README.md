# AVDHI EDITOR 0.1 (first stage, not yet compiled)

## Get the APK
1. Put this folder's contents (including .github) in the root of a GitHub repository.
2. Actions > build > Run workflow. Download the "apk" artifact and install it.
Local: install Flutter, run `bash setup.sh`, then `flutter run`.
The APK is debug-key signed: fine for testing, not for Play Store.
iOS: run setup.sh on a Mac, open ios/Runner.xcworkspace, choose your signing team, Archive.

## Implemented (in code)
Video import, clip timeline, drag reorder, trim, split, delete, merge on export,
speed, undo/redo, autosave, 9:16/16:9/1:1/4:5, 720p/1080p/4K, 24/30/60 fps,
H.264, progress, cancel, save to gallery. No ads, no uploads by app code.

## Not implemented
Photos, multi-track, text, stickers, subtitles, music, voice-over, filters,
transitions, crop, rotate, reverse, freeze frame, H.265, all AI features.
Preview plays one clip at a time and is not frame-accurate.

## Testing report
- FFmpeg filter graph: equivalent command run on desktop FFmpeg only.
- Dart compile, unit tests, Android, iOS, device export: NOT RUN.

## Licenses
ffmpeg_kit_flutter_new (bundles FFmpeg; GPL with libx264, check its LICENSE),
video_player, image_picker, path_provider (BSD-3), gal (BSD-3).
A GPL build requires releasing your source and may conflict with App Store terms.
Package versions are resolved at build time; commit pubspec.lock after the first build.
