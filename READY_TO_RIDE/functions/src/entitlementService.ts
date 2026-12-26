import { createHash } from 'crypto';
import {
  BackendValidationError,
  EntitlementRecord,
  EntitlementStatus,
  EntitlementStore,
  PlayDeveloperApiClient,
  PlaySubscriptionV2Response,
} from './types';

export const EXPECTED_PACKAGE_NAME = 'com.readytonavigate.app';
export const EXPECTED_PRODUCT_ID = 'ad_free_monthly';

export function hashPurchaseToken(purchaseToken: string): string {
  return createHash('sha256').update(purchaseToken.trim()).digest('hex');
}

export function mapPlaySubscriptionToEntitlement(params: {
  playData: PlaySubscriptionV2Response;
  productId: string;
  purchaseTokenHash: string;
  nowMs: number;
}): EntitlementRecord {
  const { playData, productId, purchaseTokenHash, nowMs } = params;
  const lineItem = (playData.lineItems ?? []).find(
    (item) => item?.productId === productId
  );

  if (!lineItem) {
    throw new BackendValidationError(
      'invalid-argument',
      'Subscription line item does not match expected productId.'
    );
  }

  const parsedExpiry = lineItem.expiryTime ? Date.parse(lineItem.expiryTime) : NaN;
  const expiresAtMs = Number.isFinite(parsedExpiry) ? parsedExpiry : 0;
  const autoRenewing = Boolean(lineItem.autoRenewingPlan?.autoRenewEnabled);
  const playState = playData.subscriptionState ?? '';

  let status: EntitlementStatus;
  let active = false;

  switch (playState) {
    case 'SUBSCRIPTION_STATE_ACTIVE':
      status = expiresAtMs > nowMs ? 'active' : 'expired';
      active = expiresAtMs > nowMs;
      break;
    case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD':
      status = expiresAtMs > nowMs ? 'grace' : 'expired';
      active = expiresAtMs > nowMs;
      break;
    case 'SUBSCRIPTION_STATE_CANCELED':
      // Cancelled auto-renewal remains valid until the paid period ends.
      status = expiresAtMs > nowMs ? 'canceled' : 'expired';
      active = expiresAtMs > nowMs;
      break;
    case 'SUBSCRIPTION_STATE_REVOKED':
      status = 'revoked';
      active = false;
      break;
    case 'SUBSCRIPTION_STATE_EXPIRED':
    case 'SUBSCRIPTION_STATE_ON_HOLD':
    case 'SUBSCRIPTION_STATE_PAUSED':
      status = 'expired';
      active = false;
      break;
    default:
      status = 'expired';
      active = false;
      break;
  }

  return {
    active,
    productId,
    status,
    store: 'google_play',
    expiresAtMs,
    autoRenewing,
    purchaseTokenHash,
    lastVerifiedAtMs: nowMs,
    updatedAt: nowMs,
  };
}

export interface VerifySubscriptionDeps {
  playApi: PlayDeveloperApiClient;
  store: EntitlementStore;
  nowMs?: () => number;
}

async function fetchPlaySubscription(
  playApi: PlayDeveloperApiClient,
  packageName: string,
  purchaseToken: string
): Promise<PlaySubscriptionV2Response> {
  try {
    return await playApi.getSubscriptionV2(packageName, purchaseToken);
  } catch (err) {
    if (err instanceof BackendValidationError) throw err;
    throw new BackendValidationError(
      'unavailable',
      'Unable to verify purchase with Google Play.'
    );
  }
}

/**
 * Deterministic ordering rule to prevent delayed/concurrent RTDNs or older
 * verifications from overwriting newer verified subscription state.
 */
export function shouldApplyEntitlementUpdate(
  existing: EntitlementRecord | null | undefined,
  incoming: EntitlementRecord
): boolean {
  if (!existing) return true;

  // A revoked purchase token must not regain entitlement from a stale/replayed update.
  if (
    existing.status === 'revoked' &&
    existing.purchaseTokenHash === incoming.purchaseTokenHash &&
    incoming.status !== 'revoked'
  ) {
    return false;
  }

  // An inactive or canceled event for an older/different token must not
  // deactivate or downgrade a newer active entitlement on another token.
  if (
    existing.active &&
    existing.purchaseTokenHash !== incoming.purchaseTokenHash &&
    (!incoming.active || incoming.status === 'canceled')
  ) {
    return false;
  }

  if (incoming.lastVerifiedAtMs < existing.lastVerifiedAtMs) {
    return false;
  }

  if (incoming.lastVerifiedAtMs === existing.lastVerifiedAtMs) {
    if (existing.status === 'revoked' && incoming.status !== 'revoked') {
      return false;
    }
    if (
      existing.purchaseTokenHash === incoming.purchaseTokenHash &&
      incoming.status !== 'revoked' &&
      incoming.expiresAtMs < existing.expiresAtMs
    ) {
      return false;
    }
  }

  return true;
}

export async function verifyPlaySubscriptionCore(
  uid: string | undefined | null,
  input: { productId?: unknown; purchaseToken?: unknown },
  deps: VerifySubscriptionDeps
): Promise<{ verified: boolean; entitlement: EntitlementRecord }> {
  if (!uid || typeof uid !== 'string' || uid.trim().length === 0) {
    throw new BackendValidationError(
      'unauthenticated',
      'Firebase Authentication is required.'
    );
  }

  const productId = typeof input.productId === 'string' ? input.productId.trim() : '';
  const purchaseToken =
    typeof input.purchaseToken === 'string' ? input.purchaseToken.trim() : '';

  if (productId !== EXPECTED_PRODUCT_ID) {
    throw new BackendValidationError(
      'invalid-argument',
      'Unsupported subscription product ID.'
    );
  }
  if (purchaseToken.length < 8) {
    throw new BackendValidationError(
      'invalid-argument',
      'Invalid purchase token.'
    );
  }

  const nowMs = (deps.nowMs ?? Date.now)();
  const tokenHash = hashPurchaseToken(purchaseToken);

  const playData = await fetchPlaySubscription(
    deps.playApi,
    EXPECTED_PACKAGE_NAME,
    purchaseToken
  );

  const entitlement = mapPlaySubscriptionToEntitlement({
    playData,
    productId,
    purchaseTokenHash: tokenHash,
    nowMs,
  });

  const claimResult = await deps.store.claimTokenAndWriteEntitlement({
    tokenHash,
    uid,
    productId,
    entitlement,
  });

  if (claimResult.conflictOwnerUid) {
    throw new BackendValidationError(
      'permission-denied',
      'Purchase token is already linked to another user account.'
    );
  }

  if (
    entitlement.active &&
    playData.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING'
  ) {
    try {
      await deps.playApi.acknowledgeSubscription(
        EXPECTED_PACKAGE_NAME,
        productId,
        purchaseToken
      );
    } catch (err) {
      if (err instanceof BackendValidationError) throw err;
      throw new BackendValidationError(
        'unavailable',
        'Unable to acknowledge purchase with Google Play.'
      );
    }
  }

  return { verified: true, entitlement };
}

export interface DecodedRtdnPayload {
  packageName?: string;
  subscriptionNotification?: {
    version?: string;
    notificationType?: number;
    purchaseToken?: string;
    subscriptionId?: string;
  };
}

export async function processPlayRtdnCore(
  messageId: string,
  rawBase64Data: string,
  deps: VerifySubscriptionDeps
): Promise<{
  processed: boolean;
  reason?: string;
  entitlement?: EntitlementRecord;
}> {
  if (!messageId || !rawBase64Data) {
    throw new BackendValidationError('invalid-argument', 'Empty RTDN message.');
  }

  let payload: DecodedRtdnPayload;
  try {
    const jsonText = Buffer.from(rawBase64Data, 'base64').toString('utf8');
    payload = JSON.parse(jsonText) as DecodedRtdnPayload;
  } catch {
    throw new BackendValidationError('invalid-argument', 'Malformed RTDN JSON.');
  }

  if (payload.packageName !== EXPECTED_PACKAGE_NAME) {
    throw new BackendValidationError(
      'invalid-argument',
      'RTDN package name mismatch.'
    );
  }

  const subNotif = payload.subscriptionNotification;
  const purchaseToken = subNotif?.purchaseToken?.trim() ?? '';
  const productId = subNotif?.subscriptionId?.trim() ?? '';

  if (!purchaseToken || productId !== EXPECTED_PRODUCT_ID) {
    throw new BackendValidationError(
      'invalid-argument',
      'Missing or unsupported subscription notification details.'
    );
  }

  const nowMs = (deps.nowMs ?? Date.now)();
  const alreadyProcessed = await deps.store.isRtdnProcessed(messageId);
  if (alreadyProcessed) {
    return { processed: false, reason: 'duplicate_message' };
  }

  const tokenHash = hashPurchaseToken(purchaseToken);
  let owner = await deps.store.getTokenOwner(tokenHash);

  const playData = await fetchPlaySubscription(
    deps.playApi,
    EXPECTED_PACKAGE_NAME,
    purchaseToken
  );

  const linkedToken =
    typeof playData.linkedPurchaseToken === 'string'
      ? playData.linkedPurchaseToken.trim()
      : '';
  let claimToken: { tokenHash: string; productId: string } | undefined;

  if (linkedToken.length >= 8) {
    const linkedTokenHash = hashPurchaseToken(linkedToken);
    const linkedOwner = await deps.store.getTokenOwner(linkedTokenHash);
    if (owner && linkedOwner && linkedOwner.uid !== owner.uid) {
      throw new BackendValidationError(
        'permission-denied',
        'Purchase token is already linked to another user account.'
      );
    }
    if (!owner && linkedOwner?.uid) {
      owner = linkedOwner;
      claimToken = { tokenHash, productId };
    }
  }

  if (!owner) {
    return { processed: false, reason: 'unknown_token_owner' };
  }

  const entitlement = mapPlaySubscriptionToEntitlement({
    playData,
    productId,
    purchaseTokenHash: tokenHash,
    nowMs,
  });

  const commitResult = await deps.store.commitRtdnEntitlementAtomically({
    messageId,
    uid: owner.uid,
    entitlement,
    processedAtMs: nowMs,
    claimToken,
  });

  if (!commitResult.applied) {
    return { processed: false, reason: commitResult.reason };
  }

  return { processed: true, entitlement };
}

export async function restoreEntitlementCore(
  uid: string | undefined | null,
  input: {
    purchases?: Array<{ productId?: unknown; purchaseToken?: unknown }>;
  },
  deps: VerifySubscriptionDeps
): Promise<{
  restored: boolean;
  entitlement: EntitlementRecord | null;
  reason: string;
}> {
  if (!uid || typeof uid !== 'string' || uid.trim().length === 0) {
    throw new BackendValidationError(
      'unauthenticated',
      'Firebase Authentication is required.'
    );
  }

  const candidates = Array.isArray(input.purchases) ? input.purchases : [];
  let unavailableError: BackendValidationError | null = null;
  let permissionDeniedError: BackendValidationError | null = null;

  for (const item of candidates) {
    const productId = typeof item.productId === 'string' ? item.productId.trim() : '';
    const purchaseToken =
      typeof item.purchaseToken === 'string' ? item.purchaseToken.trim() : '';
    if (productId !== EXPECTED_PRODUCT_ID || purchaseToken.length < 8) {
      continue;
    }

    const tokenHash = hashPurchaseToken(purchaseToken);
    const existingOwner = await deps.store.getTokenOwner(tokenHash);
    if (existingOwner && existingOwner.uid !== uid) {
      permissionDeniedError ??= new BackendValidationError(
        'permission-denied',
        'Purchase belongs to a different account.'
      );
      continue;
    }

    try {
      const result = await verifyPlaySubscriptionCore(
        uid,
        { productId, purchaseToken },
        deps
      );
      if (result.entitlement.active) {
        return {
          restored: true,
          entitlement: result.entitlement,
          reason: 'verified_from_play',
        };
      }
    } catch (err) {
      if (err instanceof BackendValidationError) {
        if (err.code === 'unavailable') {
          unavailableError ??= err;
        } else if (err.code === 'permission-denied') {
          permissionDeniedError ??= err;
        }
        continue;
      }
      unavailableError ??= new BackendValidationError(
        'unavailable',
        'Unable to verify purchase with Google Play.'
      );
    }
  }

  if (unavailableError) {
    throw unavailableError;
  }
  if (permissionDeniedError) {
    throw permissionDeniedError;
  }

  const existing = await deps.store.getEntitlement(uid);
  return {
    restored: false,
    entitlement: existing,
    reason: 'no_active_purchase',
  };
}
