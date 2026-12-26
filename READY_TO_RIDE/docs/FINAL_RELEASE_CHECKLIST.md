# Final Release Readiness Checklist — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`
**App:** READY TO NAVIGATE (`com.readytonavigate.app`)
**Firebase Project:** `ready-to-navigate` (`asia-south1`)
**Status:** Preparation phase — local verification complete; external setup pending user authorization.

Status legend:
- **READY** — verified in local code/tests.
- **PENDING** — not yet done, no blocker identified.
- **BLOCKED** — requires external input (keystore, Firebase deployment, Play Console).
- **NOT VERIFIED** — cannot be verified locally (hardware / live production).

---

## 1. Source-code readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Flutter static analysis (`flutter analyze --no-pub`) | READY | No issues found (last run) |
| Flutter unit/widget tests (`flutter test --no-pub`) | READY | 609/609 passed (last full run) |
| Cloud Functions unit tests (`npm test`) | READY | 35/35 passed |
| Firestore Rules emulator tests (`npm run test:rules`) | READY | 9/9 passed |
| Android JUnit tests (`:app:testDebugUnitTest`) | READY | 17 suites, 175/175 passed |
| Account isolation (per-UID SharedPreferences, bikes, places) | READY | Implemented in `app_state.dart`, `places_service.dart` |
| Bike data integrity (deleteBike, setActiveBike, multi-bike) | READY | Implemented + tested |
| Add/Edit Motorcycle UI unification + validation | READY | `garage_screen.dart`, `settings_screen.dart` |
| Billing edge cases (timeout retry, UID switch, restore) | READY | `entitlement_service.dart` + 35 Functions tests |
| AI query routing (expense vs fuel "last month") | READY | `ai_riding_companion.dart` + regression test |
| Currency/distance unit propagation | READY | `app_state.dart` + screens |
| Diagnostics safety (release build copy-report) | READY | `diagnostics_screen.dart` |
| Routing HTTP client close + User-Agent | READY | `routing_service.dart` |
| Voice assistant block brace + currencySymbol fix | READY | `voice_assistant_bottom_sheet.dart` |
| Saved places dialog cleanup + context fix | READY | `saved_places_screen.dart` |
| Auth session listener subscription lifecycle | READY | `auth_service.dart` |
| Entitlement cache wipe on account deletion | READY | `auth_service.dart` + `entitlement_service.dart` |
| BLE UUIDs / KTM BCCU / TFT protocols preserved | READY | No changes to native channel code |
| MethodChannels / EventChannels preserved | READY | No changes to channel identifiers |
| Database schemas preserved | READY | No Firestore schema changes |
| SharedPreferences compatibility preserved | READY | Legacy migration keys retained |
| No APK/AAB built | READY | Per restriction |
| No Git commands run | READY | Per restriction |

---

## 2. Signing readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Debug signing works | READY | Flutter default debug signing |
| Release signing fails safely without credentials | READY | `build.gradle.kts:96` + `taskGraph.whenReady` guard verified |
| No debug signing fallback for release | READY | Release `buildType` only applies `signingConfig` when complete |
| Keystore path validation works | READY | `hasReleaseSigning` checks `storeFile.exists()` |
| Required signing property validation | READY | All four properties must be non-blank |
| Environment variable support | READY | `KEYSTORE_PATH`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` |
| Secrets never printed | READY | No password/alias `debugPrint` in signing path |
| Release task detection covers relevant tasks | READY | `assembleRelease`, `bundleRelease`, `packageReleaseBundle`, `build` |
| R8 and resource shrinking enabled | READY | `isMinifyEnabled = true`, `isShrinkResources = true` |
| `android/key.properties` present | **PENDING** | File absent; must be created by user |
| Upload keystore file present | **PENDING** | Must be created outside repo and backed up |
| Maps API key configured | **PENDING** | Must be obtained from Google Cloud and restricted |
| Signed release build produced | **BLOCKED** | Requires keystore + Maps key; not built per restriction |

---

## 3. Firebase readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Project ID `ready-to-navigate` | READY | `.firebaserc` verified |
| Functions region `asia-south1` | READY | All 4 callables + webhook in `index.ts` |
| Callable names match Flutter clients | READY | `verifyPlaySubscription`, `restoreEntitlement`, `deleteUserAccount` |
| RTDN webhook internally consistent | READY | Topic `play-billing-rtdn`, idempotent, stale-protected |
| Firestore rules deny client writes to entitlements | READY | `firestore.rules` verified (9/9 emulator tests) |
| Purchase token records protected | READY | `purchase_tokens` fully denied to clients |
| Account deletion preserves anti-fraud records | READY | `purchase_tokens` + `processed_rtdn` untouched by deletion |
| Secret references do not expose credentials | READY | `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` via Secret Manager `defineSecret` |
| Hosting points to correct website dir | READY | `firebase.json` hosting `public: website` |
| `google-services.json` in project | **PENDING** | Only in Downloads; must be copied to `android/app/` |
| Firebase Blaze plan | **PENDING** | Required for Functions v2 + Secret Manager |
| Required GCP APIs enabled | **PENDING** | cloudfunctions, firestore, pubsub, secretmanager, androidpublisher |
| Secret Manager secret configured | **PENDING** | Service account JSON not yet stored |
| Functions deployed | **BLOCKED** | Not deployed per restriction |
| Firestore Rules deployed | **BLOCKED** | Not deployed per restriction |
| Hosting deployed | **BLOCKED** | Not deployed per restriction |

---

## 4. Google Play Billing readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Product ID `ad_free_monthly` | READY | Client + backend constants match |
| Package `com.readytonavigate.app` verified | READY | `EXPECTED_PACKAGE_NAME` matches applicationId |
| Live price from Play (not hardcoded) | READY | `SubscriptionScreen` reads `formattedPrice` |
| Purchase/restore/retry flows implemented | READY | `EntitlementService` + `SubscriptionScreen` |
| Pending state handled | READY | `PurchaseStatus.pending` UI |
| Expiry/grace/cancellation/revocation mapped | READY | Backend `mapPlaySubscriptionToEntitlement` |
| Acknowledgement of pending purchases | READY | Backend acknowledges after entitlement write |
| Cross-account protection | READY | Token ownership conflict → `permission-denied` |
| Play Console product created | **PENDING** | Not created per restriction |
| Service account configured | **PENDING** | Secret not yet in Secret Manager |
| Play Developer API access granted | **PENDING** | Not configured |
| Pub/Sub RTDN topic linked | **PENDING** | Not linked per restriction |
| Internal Testing track configured | **PENDING** | Not configured |
| Tester accounts added | **PENDING** | Not added |
| Real purchases made | **BLOCKED** | Not performed per restriction |
| App published | **BLOCKED** | Not published per restriction |

---

## 5. App Check readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Android package ID `com.readytonavigate.app` | READY | Verified in build config |
| AppCheckService implemented | READY | Play Integrity release/profile, Debug debug |
| `initialize()` called in `main.dart` | READY | Before callable operations |
| Release SHA-256 fingerprint obtained | **PENDING** | Requires release keystore |
| Firebase Play Integrity registration | **PENDING** | Not registered |
| Debug provider restrictions understood | READY | Debug only, no tokens exposed |
| `ENFORCE_APP_CHECK` rollout planned | READY | Env-driven; documented sequence |
| Production enforcement enabled | **BLOCKED** | Not enabled until release app registered & tested |

---

## 6. Maps API readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Required APIs identified | READY | Maps SDK for Android, Places API |
| Android package restriction documented | READY | `com.readytonavigate.app` |
| SHA-1/SHA-256 fingerprint requirements | READY | Debug + release fingerprints needed |
| API key restriction strategy | READY | Restricted by app + API |
| Billing/account prerequisites | READY | Enable billing on GCP project |
| Secure local config (`local.properties` / env) | READY | Documented; key not hardcoded |
| API key obtained | **PENDING** | Not created per restriction |
| Production Google Cloud settings changed | **BLOCKED** | Not changed per restriction |

---

## 7. Website readiness

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Privacy Policy updated | READY | `website/privacy.html` (UID-scoped prefs, opt-in analytics, billing) |
| Delete-account page updated | READY | `website/delete-account.html` (Firestore + Auth deletion, Play subscription notice) |
| Support page updated | READY | `website/support.html` (multilingual voice, permissions) |
| Hosting security headers | READY | `firebase.json` CSP, X-Frame-Options, etc. |
| Website deployed | **BLOCKED** | Not deployed per restriction |

---

## 8. Hardware QA

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Physical device QA plan written | READY | `docs/PHYSICAL_DEVICE_QA.md` |
| Android platform tests executed on device | **NOT VERIFIED** | Requires physical device |
| KTM Duke 250 Gen-3 BLE/TFT tests | **NOT VERIFIED** | Requires motorcycle hardware |
| Voice Assistant STT/TTS on device | **NOT VERIFIED** | Requires physical device |
| Navigation / background / GPS-loss tests | **NOT VERIFIED** | Requires physical device |
| Billing Internal Testing on device | **NOT VERIFIED** | Requires Play Console setup + release build |

---

## 9. Release build

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| Signed release `.aab` built | **BLOCKED** | Requires keystore + Maps key; not built per restriction |
| `key.properties` configured | **PENDING** | File absent |
| Release signing guard verified | READY | Fails fast without credentials |

---

## 10. Play Store submission

| Item | Status | Evidence / reason |
|------|--------|-------------------|
| App signing (Play App Signing) configured | **PENDING** | Requires upload key registration |
| Store listing prepared | **PENDING** | Not started |
| Privacy policy URL live | **BLOCKED** | Requires Hosting deployment |
| App submitted for review | **BLOCKED** | Not published per restriction |

---

## 11. Deployment restrictions respected (this phase)

- No APK/AAB built.
- No keystore generated.
- No Firebase Functions deployed.
- No Firestore Rules deployed.
- No Firebase Hosting deployed.
- No Play Console modifications.
- No real subscription products created.
- No real purchases made.
- No production Firebase settings modified.
- No credentials exposed.
- No user data deleted.
- No Git commands run.

---

## 12. Final release readiness matrix

| Domain | Overall status | Blocking items |
|--------|---------------|----------------|
| Source code & tests | READY | None |
| Release signing | PENDING | `android/key.properties`, upload keystore, Maps API key |
| Firebase | PENDING | `google-services.json`, Blaze plan, APIs, Secret Manager, deployment |
| Google Play Billing | PENDING | Play Console product, service account, RTDN topic, Internal Testing |
| App Check | PENDING | Release fingerprint, Play Integrity registration, enforcement rollout |
| Maps API | PENDING | API key creation + restriction |
| Website | BLOCKED | Hosting deployment |
| Hardware QA | NOT VERIFIED | Physical device + KTM motorcycle |
| Release build | BLOCKED | Signing credentials |
| Play Store submission | BLOCKED | All of the above |

**Conclusion:** All safe local preparation is complete and verified. The application is ready for external setup (keystore, Firebase deployment, Play Console billing/App Check, Maps API key) which the user will authorize separately. No production deployment or release build has been performed.
