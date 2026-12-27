set -e
flutter create --project-name avdhi_editor --org com.avdhi --platforms android,ios .
rm -f test/widget_test.dart
flutter pub add ffmpeg_kit_flutter_new video_player image_picker path_provider gal
M=android/app/src/main/AndroidManifest.xml
grep -q WRITE_EXTERNAL "$M" || perl -pi -e 's/<application/<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"\/>\n    <application android:requestLegacyExternalStorage="true"/' "$M"
perl -pi -e 's/android:label="[^"]*"/android:label="AVDHI EDITOR"/' "$M"
P=ios/Runner/Info.plist
for k in NSPhotoLibraryUsageDescription NSPhotoLibraryAddUsageDescription; do
  grep -q $k $P || perl -0pi -e "s/<dict>/<dict>\n<key>$k<\/key><string>Import videos and save exports.<\/string>/" $P
done
if [ -f ios/Podfile ]; then perl -pi -e "s/^#? *platform :ios.*/platform :ios, '14.0'/" ios/Podfile; fi
cho 'subprojects { tasks.configureEach { if (name.startsWith("lint")) enabled = false } }' >> android/build.gradle.kts
