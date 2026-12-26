export type EntitlementStatus =
  | 'active'
  | 'grace'
  | 'canceled'
  | 'expired'
  | 'revoked';

export interface EntitlementRecord {
  active: boolean;
  productId: string;
  status: EntitlementStatus;
  store: 'google_play';
  expiresAtMs: number;
  autoRenewing: boolean;
  purchaseTokenHash: string;
  lastVerifiedAtMs: number;
  updatedAt: number;
}

export interface PurchaseTokenIndexRecord {
  uid: string;
  productId: string;
  updatedAtMs: number;
}

export interface PlaySubscriptionLineItem {
  productId?: string | null;
  expiryTime?: string | null;
  autoRenewingPlan?: {
    autoRenewEnabled?: boolean | null;
  } | null;
}

export interface PlaySubscriptionV2Response {
  subscriptionState?: string | null;
  acknowledgementState?: string | null;
  linkedPurchaseToken?: string | null;
  lineItems?: PlaySubscriptionLineItem[] | null;
}

export interface PlayDeveloperApiClient {
  getSubscriptionV2(
    packageName: string,
    purchaseToken: string
  ): Promise<PlaySubscriptionV2Response>;
  acknowledgeSubscription(
    packageName: string,
    productId: string,
    purchaseToken: string
  ): Promise<void>;
}

export interface EntitlementStore {
  claimTokenAndWriteEntitlement(params: {
    tokenHash: string;
    uid: string;
    productId: string;
    entitlement: EntitlementRecord;
  }): Promise<{ conflictOwnerUid?: string; skippedStale?: boolean }>;
  getTokenOwner(tokenHash: string): Promise<PurchaseTokenIndexRecord | null>;
  getEntitlement(uid: string): Promise<EntitlementRecord | null>;
  writeEntitlement(uid: string, entitlement: EntitlementRecord): Promise<void>;
  isRtdnProcessed(messageId: string): Promise<boolean>;
  commitRtdnEntitlementAtomically(params: {
    messageId: string;
    uid: string;
    entitlement: EntitlementRecord;
    processedAtMs: number;
    claimToken?: {
      tokenHash: string;
      productId: string;
    };
  }): Promise<{ applied: boolean; reason?: 'duplicate_message' | 'stale_update' }>;
  markRtdnProcessedIfNew(messageId: string, processedAtMs: number): Promise<boolean>;
}

export class BackendValidationError extends Error {
  constructor(
    public readonly code:
      | 'unauthenticated'
      | 'invalid-argument'
      | 'permission-denied'
      | 'not-found'
      | 'unavailable',
    message: string
  ) {
    super(message);
    this.name = 'BackendValidationError';
  }
}
