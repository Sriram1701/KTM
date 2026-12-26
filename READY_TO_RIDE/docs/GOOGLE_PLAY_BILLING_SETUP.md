# Google Play Billing Setup — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`
**Android Application ID:** `com.readytonavigate.app`
**Subscription Product ID:** `ad_free_monthly`
**Status:** Local code inspected; **no Play Console changes made.** No real purchases performed.

---

## 1. Verified implementation

### Client (`lib/services/entitlement_service.dart`, `lib/screens/subscription_screen.dart`)

- Product ID constant: `EntitlementService.adFreeProductId = 'ad_free_monthly'`.
- `in_app_purchase: ^3.3.2` via `DefaultBillingClientGateway` wrapping `InAppPurchase.instance`.
- `SubscriptionScreen`:
  - Calls `_service.initialize()` and `_service.refreshStoreProducts()` on init.
  - Displays live price from Google Play (`_service.formattedPrice`, e.g. `$priceText / month`) — **never hardcodes a price**.
  - Subscribe button calls `_service.startSubscriptionPurchase()`.
  - Restore button calls `_service.restorePurchases()`.
  - Retry verification button calls `_service.retryPendingVerification()`.
  - Shows entitlement status: Active / Grace Period / Canceled (Active Until Expiry) / Expired / Revoked / Free Plan.
  - Notice: subscriptions managed via Google Play; deleting app account does not cancel Play subscription.
- `EntitlementService`:
  - `startSubscriptionPurchase()` — requires sign-in, launches Play purchase flow with `applicationUserName: uid`, never grants entitlement client-side.
  - `_onPurchaseUpdates()` — handles `pending`, `canceled`, `error`, `purchased`/`restored` statuses; pending purchases show "Payment is pending confirmation from Google Play."
  - `_verifyPurchaseWithBackend()` — calls `verifyPlaySubscription` Cloud Function (`asia-south1`), guards against UID change mid-flight, retries transient errors (`TimeoutException`/`SocketException`/`ClientException`).
  - `restorePurchases()` — collects restored purchases and calls `restoreEntitlement` callable.
  - `clearDeletedUserEntitlementCache(uid)` — wipes local entitlement cache on account deletion.

### Backend (`functions/src/entitlementService.ts`, `index.ts`, `playApiClient.ts`, `firestoreStore.ts`)

- `verifyPlaySubscription` onCall (`asia-south1`, App Check optional via env).
- Validates `productId === 'ad_free_monthly'`, token length ≥ 8.
- Calls Google Play Developer API v3 `purchases.subscriptionsv2.get` using service account secret `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`.
- Maps Play states: ACTIVE, IN_GRACE_PERIOD, CANCELED (valid until expiry), REVOKED, EXPIRED, ON_HOLD, PAUSED.
- SHA-256 hashes purchase token; writes `purchase_tokens/{tokenHash}` (owner UID) and `users/{uid}/entitlements/ad_free`.
- Cross-account token link → `permission-denied`.
- Acknowledges pending purchases via `purchases.subscriptions.acknowledge`.
- `restoreEntitlement` iterates client-submitted purchase candidates, verifies each, stops at first active entitlement.
- `playRtdnWebhook` on topic `play-billing-rtdn` — idempotent (`processed_rtdn`), handles linked token replacement, stale-update protection.

### Firestore rules (`firestore.rules`)

- Client can **read** only own `users/{uid}/entitlements/ad_free`.
- All client writes to entitlements denied.
- `purchase_tokens/{tokenHash}` and `processed_rtdn/{messageId}` fully denied to clients (server-only).

---

## 2. Play Console setup checklist (future — do not execute now)

| # | Step | Details |
|---|------|---------|
| 1 | Create subscription product | Play Console → App ready-to-navigate → Monetize → Products → Subscriptions → Create subscription. Product ID: `ad_free_monthly`. |
| 2 | Configure monthly billing period | Base plan billing period: 1 month (auto-renewing). |
| 3 | Set actual price in Play Console | Set price per target currency/country. **Do not invent or hardcode a price.** Client reads live price from Play. |
| 4 | Configure base plan & availability | Offer base plan(s), set availability to all target countries (or India-first). |
| 5 | Configure service account | GCP → IAM → Service accounts → create/download JSON key with Android Publisher access. Store JSON in Firebase Secret Manager as `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`. |
| 6 | Grant Play Developer API access | Service account needs `androidpublisher.purchases.subscriptions.get` and `acknowledge` for `com.readytonavigate.app`. |
| 7 | Configure Pub/Sub RTDN topic | GCP → Pub/Sub → create topic `play-billing-rtdn`. |
| 8 | Link RTDN to backend | Play Console → Monetization → Real-time developer notifications → link topic `play-billing-rtdn`; deploy `playRtdnWebhook` to `asia-south1`. |
| 9 | Configure Internal Testing | Play Console → Setup → Internal app sharing / Internal testing track; upload release build signed with your upload keystore. |
| 10 | Add tester accounts | Add license tester email addresses (licensed testers can make test purchases that don't charge). |
| 11 | Verify purchase & restore flows | Install internal build → subscribe → confirm entitlement active → restore → confirm restoration. |
| 12 | Verify expiry, grace, cancellation, revocation | Use Play Console license test account states; confirm UI reflects each status. |
| 13 | Verify acknowledgement | Confirm pending purchases are acknowledged server-side after entitlement write. |
| 14 | Verify cross-account protection | Attempt to verify a token owned by another UID → expect `permission-denied`, no entitlement grant. |

---

## 3. Restrictions respected

- No Play Console products created or modified.
- No real purchases made.
- Application not published.
- No price invented or hardcoded.
