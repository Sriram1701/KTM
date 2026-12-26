# Firebase Production Setup — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`
**Firebase Project ID:** `ready-to-navigate`
**Cloud Functions Region:** `asia-south1`
**Status:** Local code inspected; **no production deployment performed.** All commands below are instructions for a future explicitly approved deployment.

---

## 1. Verified project configuration

| File | Key finding |
|------|-------------|
| `.firebaserc` | `{"projects": {"default": "ready-to-navigate"}}` — project ID matches. |
| `firebase.json` | Firestore rules: `firestore.rules`; Hosting public dir: `website`; Functions source: `functions` with predeploy `npm --prefix "$RESOURCE_DIR" run build`; Emulators: firestore `127.0.0.1:8088`, hosting `127.0.0.1:5005`. |
| `firestore.rules` | `rules_version = '2'`. Client reads only own `users/{uid}/entitlements/ad_free` when `request.auth.uid == uid` and `entitlementId == 'ad_free'`. All client `create/update/delete` on entitlements denied. `purchase_tokens/{tokenHash}` and `processed_rtdn/{messageId}` fully denied to clients. Default deny for all other paths. |
| `functions/src/index.ts` | Callables: `verifyPlaySubscription`, `restoreEntitlement`, `deleteUserAccount`; Pub/Sub: `playRtdnWebhook` on topic `play-billing-rtdn`. All in region `asia-south1`. `enforceAppCheck` driven by env `ENFORCE_APP_CHECK === 'true'`. Secret `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` via `defineSecret`. |
| `functions/src/entitlementService.ts` | `EXPECTED_PACKAGE_NAME = 'com.readytonavigate.app'`; `EXPECTED_PRODUCT_ID = 'ad_free_monthly'`; SHA-256 purchase-token hashing; token ownership conflict → `permission-denied`; RTDN idempotency via `processed_rtdn`; stale-update protection via `shouldApplyEntitlementUpdate`; pending-purchase acknowledgement. |
| `functions/src/accountDeletionService.ts` | `deleteUserAccountCore` deletes Firestore user data first (`recursiveDelete` on `users/{uid}`), then deletes the Firebase Auth user. `purchase_tokens` and `processed_rtdn` are **not** touched — preserved for anti-fraud. |
| `functions/src/firestoreStore.ts` | `deleteUserFirestoreData` performs `recursiveDelete` on `users/{uid}` only. |
| `functions/package.json` | `firebase-admin ^13.0.0`, `firebase-functions ^6.1.0`, `googleapis ^144.0.0`. |
| `lib/main.dart` | `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`; `AppCheckService.instance.initialize()` before callable operations; `EntitlementService.instance.initialize()`. |
| `google-services.json` | **Not present in the project tree** (found only in `C:\Users\lovel\Downloads\google-services (1).json`). `android/app/google-services.json` must be copied into the project before Functions/Firestore operations work on device/emulator. |

---

## 2. Required Firebase plan

- **Blaze (pay-as-you-go)** is required for:
  - Cloud Functions v2 (onCall + Pub/Sub).
  - Firebase Authentication beyond Spark limits.
  - Cloud Firestore beyond Spark limits.
  - Secret Manager access for `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`.
- Confirm plan in Firebase Console → Project settings → Usage and billing → Blaze.

---

## 3. Required APIs (Google Cloud project `ready-to-navigate`)

Enable these APIs in the GCP console:

- `cloudfunctions.googleapis.com` — Cloud Functions
- `firestore.googleapis.com` — Cloud Firestore
- `firebase.googleapis.com` — Firebase
- `identitytoolkit.googleapis.com` — Firebase Authentication
- `pubsub.googleapis.com` — Cloud Pub/Sub (RTDN topic `play-billing-rtdn`)
- `secretmanager.googleapis.com` — Secret Manager (service account JSON)
- `androidpublisher.googleapis.com` — Google Play Developer API (used by Functions via service account)

---

## 4. Required Secret Manager configuration

Secret referenced in `functions/src/index.ts` line 19:

```ts
const playServiceAccountSecret = defineSecret('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON');
```

Steps:

1. Create a Google Cloud service account with the **Service Account Token Creator** and **Android Publisher** permissions (or a custom role with `androidpublisher.purchases.subscriptions.get` and `acknowledge`).
2. Generate a JSON key for the service account.
3. Store the **entire JSON file contents** as the secret version value in Secret Manager under secret ID `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` in the `ready-to-navigate` project.
4. Grant the Cloud Functions service account `roles/secretmanager.secretAccessor` on that secret.
5. **Never** print or log the secret. The code only reads it via `playServiceAccountSecret.value()` inside `GooglePlayApiClient`.

---

## 5. Service account permissions

The Cloud Functions default service account (or a user-managed service account assigned to the functions) needs:

- `roles/firebaseadmin.sdk` (or equivalent Firestore/Auth admin access)
- `roles/secretmanager.secretAccessor` on `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`
- The Play service account JSON needs `androidpublisher.purchases.subscriptions.get` and `purchases.subscriptions.acknowledge` for package `com.readytonavigate.app`.

---

## 6. Functions deployment commands (future approved deployment only)

From `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE\functions`:

```powershell
# Build TypeScript
npm run build

# Deploy all functions (asia-south1)
firebase deploy --only functions --project ready-to-navigate

# Deploy only specific functions
firebase deploy --only functions:verifyPlaySubscription,functions:restoreEntitlement,functions:deleteUserAccount,functions:playRtdnWebhook --project ready-to-navigate
```

The `firebase.json` predeploy hook runs `npm --prefix "$RESOURCE_DIR" run build` automatically.

---

## 7. Firestore Rules deployment command (future approved deployment only)

```powershell
firebase deploy --only firestore:rules --project ready-to-navigate
```

---

## 8. Hosting-only deployment command (future approved deployment only)

```powershell
firebase deploy --only hosting --project ready-to-navigate
```

Hosting serves the `website/` directory (privacy, delete-account, support pages) with security headers (CSP, X-Content-Type-Options, Referrer-Policy, X-Frame-Options, Permissions-Policy).

---

## 9. Verification steps (after deployment)

1. **Project ID:** Confirm `ready-to-navigate` in Firebase Console project settings.
2. **Region:** Confirm all functions deployed to `asia-south1`.
3. **Callable names match Flutter clients:** `verifyPlaySubscription`, `restoreEntitlement`, `deleteUserAccount` called via `FirebaseFunctions.instanceFor(region: 'asia-south1')` in `entitlement_service.dart` and `auth_service.dart`.
4. **RTDN webhook:** Topic `play-billing-rtdn` must be created in Pub/Sub and linked in Google Play Console → Monetization → Developer-signed real-time developer notifications.
5. **Firestore rules:** Confirm client cannot `create/update/delete` `users/*/entitlements/ad_free` or `purchase_tokens/*`.
6. **Purchase token protection:** `purchase_tokens/{tokenHash}` and `processed_rtdn/{messageId}` deny all client read/write.
7. **Account deletion anti-fraud:** `deleteUserAccount` deletes only `users/{uid}` subtree; `purchase_tokens` and `processed_rtdn` preserved.
8. **Secret references:** `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` is a Secret Manager secret, never hardcoded or logged.
9. **Hosting directory:** `firebase.json` hosting `public` points to `website`.

---

## 10. Rollback considerations

- Firestore rules: previous rules version is retained; redeploy the prior `firestore.rules` content to roll back.
- Functions: `firebase functions:rollout` / previous version rollback via Firebase Console.
- Hosting: previous versions listed in Firebase Console Hosting; roll back with one click.
- Secret rotation: create a new secret version, update function env if needed, then disable the old version after verification.

---

## 11. Restrictions respected (this phase)

- No Firebase deployment executed.
- No Firestore rules deployed.
- No Hosting deployed.
- No production Firebase settings modified.
- No secrets uploaded or exposed.
- No existing Firestore schemas changed.
