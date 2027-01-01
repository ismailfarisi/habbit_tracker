# Android signing and release

Use **Actions → Android builds** for Daily Ibadah. Pushes and pull requests build preview APKs without the upload key. These checks do not publish preview downloads. The manual workflow builds a signed APK and Android App Bundle (AAB) as artifacts. It never submits to Google Play.

## Choose the key

- For Google Play, enable [Play App Signing](https://developer.android.com/studio/publish/app-signing). Let Google manage the app signing key and use a separate **upload key** here.
- For an existing Play app, match the upload certificate in Play Console. If the key is lost, request an upload key reset before using a replacement.
- For direct APK distribution, Android updates must match the installed signing certificate. An APK signed with the upload key normally cannot update a Play-installed copy. For Play testing, use an internal testing track. Back up local data before switching from a debug-signed preview.
- Keep an encrypted offline backup of the keystore and store its passwords in a password manager. Never commit the file, its Base64 text, or the passwords. Local release builds are unsigned unless `android/key.properties` is filled in (see below). Set `ANDROID_PREVIEW_BUILD=true` only for disposable debug-signed release previews.

## First-time setup

If you already have a registered upload key, skip generation and use its actual alias. Otherwise use a local terminal with JDK 17 or newer. This example is for Bash. Choose strong passwords when prompted.

```bash
umask 077
mkdir -p "$HOME/.android-signing"
keytool -genkeypair -storetype JKS -keystore "$HOME/.android-signing/daily-upload.jks" \
  -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

Create [the GitHub environment](https://github.com/ismailfarisi/habbit_tracker/settings/environments) named **android-production**. Before adding secrets, restrict deployment branches to the default branch only (currently `ccr-c0bcdf46-qpgk3i`). Configure a required reviewer and protect changes to the default branch and workflow files. If the default branch changes, update the rule. Keep the secrets scoped to this environment.

| Environment secret | Value |
| --- | --- |
| ANDROID_KEYSTORE_BASE64 | Single-line Base64 of the binary upload keystore |
| ANDROID_KEYSTORE_PASSWORD | Keystore password |
| ANDROID_KEY_ALIAS | Alias, for example `upload` |
| ANDROID_KEY_PASSWORD | Password for the alias, which may match the keystore password |

With GitHub CLI authenticated locally, use the following Bash commands after creating the environment. The first command pipes the encoded keystore to GitHub. The remaining commands prompt for values.

```bash
set -o pipefail
repo=ismailfarisi/habbit_tracker
base64 < "$HOME/.android-signing/daily-upload.jks" | tr -d '\r\n' | gh secret set ANDROID_KEYSTORE_BASE64 --repo "$repo" --env android-production
gh secret set ANDROID_KEYSTORE_PASSWORD --repo "$repo" --env android-production
gh secret set ANDROID_KEY_ALIAS --repo "$repo" --env android-production
gh secret set ANDROID_KEY_PASSWORD --repo "$repo" --env android-production
```

## Signing local builds in Gradle

Copy `android/key.properties.example` to `android/key.properties` and fill in `storeFile` and `storePassword`. Git ignores the copy. It holds the password in plain text, so keep it on a trusted computer only. `flutter build appbundle --release` then produces a signed bundle, and the `jarsigner` signing step below is not needed. Without the file, release builds stay unsigned.

## Private internal testing from a local checkout

Use the unsigned Gradle configuration in this branch with Flutter, Android SDK and JDK installed. Run from the repository root. Keep the keystore outside this checkout. The example uses version code 1 for the first upload only. Increase it for every later upload. The signing tool prompts for passwords.

```bash
set -eu
unset ANDROID_PREVIEW_BUILD
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release --build-number=1
bundle=build/app/outputs/bundle/release/app-release.aab
key="$HOME/.android-signing/daily-upload.jks"
out=build/daily-ibadah.aab
jarsigner -keystore "$key" -signedjar "$out" "$bundle" upload
jarsigner -verify -strict -keystore "$key" "$out" upload
keytool -printcert -jarfile "$out"
```

Upload only `build/daily-ibadah.aab` in Play Console → Testing → Internal testing. Choose Google-generated app signing, verify the upload certificate and select the intended tester list. Review the track before rollout. Back up app data before uninstalling a debug preview to switch signatures.

## Optional GitHub Actions build

1. Merge the workflow into the default branch. Set the version name in `pubspec.yaml`.
2. Open [Android builds](https://github.com/ismailfarisi/habbit_tracker/actions/workflows/build.yml) and select **Run workflow** on the default branch. Enter a positive version code greater than all previous uploads, up to 2100000000.
3. Review the commit before approving the environment. The build job runs Flutter without signing secrets. A separate runner downloads the unsigned files, signs and verifies them, and removes the temporary keystore on exit.
4. Download **signed-android-<version code>** within seven days. It contains `daily-ibadah.aab`, `daily-ibadah.apk` and `SHA256SUMS`. The unsigned intermediate expires after one day. Treat workflow artifacts in this public repository as public.
5. Compare the printed signer SHA-256 fingerprint with the upload certificate in Play Console before uploading the AAB. Use the APK only for direct testing with a compatible signing certificate.
