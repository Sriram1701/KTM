# Release Signing Setup — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`
**Android Application ID:** `com.readytonavigate.app`
**Status:** **VERIFIED** — Keystore, key.properties, and signing configuration all validated locally.

---

## 1. How signing is configured in code

### `android/app/build.gradle.kts`

Key behavior verified in source:

| Area | Behavior |
|------|----------|
| **Application ID / namespace** | `com.readytonavigate.app` |
| **Compile / target SDK** | compileSdk 37, targetSdk 36 |
| **Release task detection** (`isReleaseTask`) | Matches any task name containing `Release` (case-insensitive), excluding `UnitTest` and `Lint`, plus `build` and `:build` |
| **Maps API key validation** | Reads `MAPS_API_KEY` from `android/local.properties`, else env `GOOGLE_MAPS_API_KEY`. Release tasks fail fast if the key is missing or equals the placeholder `AIzaSyD_PLACEHOLDER_RESTRICTED_KEY_HERE`. |
| **Keystore resolution order** | `android/key.properties` → environment variables `KEYSTORE_PATH`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` |
| **Signing config** | A `release` signing config is created **only** when `storeFile` exists on disk **and** all four properties are non-blank |
| **Release buildType** | Throws `GradleException` if an `isReleaseTask` runs without complete release signing; otherwise applies `signingConfigs.getByName("release")` |
| **Task-graph guard** | `gradle.taskGraph.whenReady` throws if `assembleRelease`, `bundleRelease`, or `packageReleaseBundle` would run without signing |
| **R8 / ProGuard** | `isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-android-optimize.txt` + `proguard-rules.pro` |
| **ProGuard keep rules** | Keeps `com.android.billingclient.api.**` and suppresses `javax.annotation.**` warnings |
| **Secret printing** | No keystore passwords or aliases are ever printed via `debugPrint` |

### `android/key.properties` — **VERIFIED**

`Test-Path android/key.properties` returned `True`. File exists and is valid.

Actual format (passwords redacted):

```properties
storeFile=C:/Users/lovel/Keystores/ready-to-navigate-upload-keystore.jks
storePassword=***
keyAlias=ready-to-navigate-upload
keyPassword=***
```

- `storeFile` path resolves correctly to the keystore outside the project tree.
- All four properties are non-blank.
- File is gitignored (both root `.gitignore` and `android/.gitignore`).

### `android/gradle.properties`

Contains JVM flags (`-Xmx8G`, etc.) and Flutter template flags `android.newDsl=false`, `android.builtInKotlin=false`. No signing secrets here.

---

## 2. How to obtain or create an upload keystore

1. Open Android Studio → **Build → Generate Signed Bundle / APK**.
2. Choose **Android App Bundle (AAB)** → **Create new...**
3. Key store path: choose a location **outside** the project tree (recommended: a secure, backed-up folder such as `C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks`).
4. Password: create a strong store password and a separate key password.
5. Alias: `ready-to-navigate-upload` (or your preferred alias).
6. Validity: at least 25 years (recommended for upload keystores).
7. CN/O/L/C: enter your organization or personal details.

**Do not** use the debug keystore for release. **Do not** generate a keystore inside this repository.

---

## 3. Configuring `android/key.properties`

Create `android/key.properties` next to `build.gradle.kts`:

```properties
storeFile=C:/Users/lovel/Keystores/ready-to-navigate-upload-keystore.jks
storePassword=REPLACE_WITH_YOUR_STORE_PASSWORD
keyAlias=ready-to-navigate-upload
keyPassword=REPLACE_WITH_YOUR_KEY_PASSWORD
```

- `storeFile` may be absolute or relative to `android/`. Relative paths resolve against `rootProject.file(...)`.
- Protect file permissions (Windows: restrict access to your user account only).
- **Never commit this file.** Add `key.properties` to `.gitignore`.

---

## 4. Environment-variable alternatives

Instead of `key.properties`, set these environment variables before running Gradle:

```powershell
$env:KEYSTORE_PATH='C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks'
$env:KEYSTORE_PASSWORD='<your-store-password>'
$env:KEY_ALIAS='ready-to-navigate-upload'
$env:KEY_PASSWORD='<your-key-password>'
```

Environment variables take effect only if `key.properties` is absent or lacks the property. They are useful for CI/CD pipelines where you must not write secrets to disk.

---

## 5. Protecting and backing up the keystore

- **Back up** the `.jks` file and both passwords to a secure offline location (password manager + encrypted backup).
- **Loss of the upload keystore = inability to update the app on Play Console.** Google Play App Signing can reset an upload key, but you must go through Play Console support.
- **Never email, paste into chat, or commit** the keystore file or passwords.
- Rotate the upload key only via Play Console → App Integrity → Upload key, following Google's documented process.

---

## 6. Keeping passwords out of Git

- Add `key.properties` and `local.properties` to `.gitignore`.
- Do not commit `android/key.properties`, `android/local.properties`, or any `.jks`/`.keystore` file.
- Use environment variables in CI instead of checked-in secrets.
- If a secret is accidentally committed, rotate it immediately: generate a new keystore, update Play Console upload key, and revoke the old one.

---

## 7. Configuring the Maps API key securely

The app injects `GOOGLE_MAPS_API_KEY` into `AndroidManifest.xml` as `com.google.android.geo.API_KEY` (line 93–94 of the manifest).

Options:

**A. `android/local.properties` (recommended for local dev):**

```properties
MAPS_API_KEY=AIzaSy...your-restricted-key...
```

**B. Environment variable:**

```powershell
$env:GOOGLE_MAPS_API_KEY='AIzaSy...your-restricted-key...'
```

**Restrict the key** in Google Cloud Console:
- Application restriction: Android apps.
- Package name: `com.readytonavigate.app`.
- Add the SHA-1 fingerprint of your **release signing certificate** (and your debug fingerprint for local testing).
- API restriction: restrict to Maps SDK for Android + Places API if used.
- Enable billing on the Google Cloud project; monitor quota.

**Do not** hardcode a production key in source or Dart files. The placeholder `AIzaSyD_PLACEHOLDER_RESTRICTED_KEY_HERE` is intentionally rejected for release builds.

---

## 8. Verification you can run locally (no keystore required)

| Check | Command | Expected result |
|-------|---------|-----------------|
| Debug signing works | `flutter build apk --debug --no-pub` | Succeeds using Flutter's default debug signing |
| Release fails safely without credentials | `.\gradlew.bat assembleRelease --no-daemon` | Fails at `build.gradle.kts:96`/`taskGraph.whenReady` with missing-signing error |
| Release fails safely without Maps key | `.\gradlew.bat assembleRelease --no-daemon -PMAPS_API_KEY=dummy` | Fails with placeholder/blank key error |
| R8 + ProGuard present | Inspect `build.gradle.kts` lines 107–112 | `isMinifyEnabled = true`, `isShrinkResources = true` |

**Do not** build APK/AAB for release during this preparation phase.

---

## 9. Summary status

| Item | Status |
|------|--------|
| Debug signing | READY (Flutter default) |
| Release signing config in code | READY (fail-fast guards present) |
| `android/key.properties` | **VERIFIED** — exists, valid, gitignored |
| Keystore file | **VERIFIED** — `C:\\Users\\lovel\\Keystores\\ready-to-navigate-upload-keystore.jks`, RSA 2048, 25-year validity |
| Maps API key | **VERIFIED** — present in `local.properties`, release guard active |
| R8 / ProGuard | READY |
| Secrets in Git | READY (`key.properties`, `local.properties`, `*.jks` all gitignored) |

---

## 10. Verified Release Certificate Fingerprints (from `gradlew signingReport`)

| Field | Value |
|-------|-------|
| **Alias** | `ready-to-navigate-upload` |
| **Keystore** | `C:\\Users\\lovel\\Keystores\\ready-to-navigate-upload-keystore.jks` |
| **Algorithm / Key Size** | RSA 2048-bit |
| **Validity Period** | 25 years (valid until **Saturday, 9 December 2051**) |
| **MD5** | `BD:A7:2E:BD:86:BA:76:79:46:1D:CE:60:3F:14:81:07` |
| **SHA-1** | `F8:6F:24:42:0E:92:A0:84:33:65:93:84:B6:2B:EA:60:59:42:BA:98` |
| **SHA-256** | `D7:18:E4:30:A6:26:F3:25:82:2F:D2:89:B3:77:49:67:17:AC:5A:57:3C:A3:92:F2:DE:D2:52:68:A8:FA:D5:FA` |

> **Important:** Add the **SHA-1** fingerprint above to your Google Maps API key restriction in Google Cloud Console (Android app restriction → package name `com.readytonavigate.app` → SHA-1 fingerprint). This allows the release build to use the Maps SDK.
