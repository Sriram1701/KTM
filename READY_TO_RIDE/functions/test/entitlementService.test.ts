import assert from 'node:assert/strict';
import test from 'node:test';
import {
  EXPECTED_PACKAGE_NAME,
  EXPECTED_PRODUCT_ID,
  hashPurchaseToken,
  processPlayRtdnCore,
  restoreEntitlementCore,
  shouldApplyEntitlementUpdate,
  verifyPlaySubscriptionCore,
} from '../src/entitlementService';
import {
  BackendValidationError,
  EntitlementRecord,
  EntitlementStore,
  PlayDeveloperApiClient,
  PlaySubscriptionV2Response,
  PurchaseTokenIndexRecord,
} from '../src/types';

class InMemoryEntitlementStore implements EntitlementStore {
  readonly tokens = new Map<string, PurchaseTokenIndexRecord>();
  readonly entitlements = new Map<string, EntitlementRecord>();
  readonly processedRtdn = new Set<string>();

  async claimTokenAndWriteEntitlement(params: {
    tokenHash: string;
    uid: string;
    productId: string;
    entitlement: EntitlementRecord;
  }): Promise<{ conflictOwnerUid?: string; skippedStale?: boolean }> {
    const existing = this.tokens.get(params.tokenHash);
    if (existing && existing.uid !== params.uid) {
      return { conflictOwnerUid: existing.uid };
    }
    this.tokens.set(params.tokenHash, {
      uid: params.uid,
      productId: params.productId,
      updatedAtMs: params.entitlement.updatedAt,
    });
    const currentEntitlement = this.entitlements.get(params.uid);
    if (!shouldApplyEntitlementUpdate(currentEntitlement, params.entitlement)) {
      return { skippedStale: true };
    }
    this.entitlements.set(params.uid, params.entitlement);
    return {};
  }

  async getTokenOwner(tokenHash: string): Promise<PurchaseTokenIndexRecord | null> {
    return this.tokens.get(tokenHash) ?? null;
  }

  async getEntitlement(uid: string): Promise<EntitlementRecord | null> {
    return this.entitlements.get(uid) ?? null;
  }

  async writeEntitlement(uid: string, entitlement: EntitlementRecord): Promise<void> {
    this.entitlements.set(uid, entitlement);
  }

  async isRtdnProcessed(messageId: string): Promise<boolean> {
    return this.processedRtdn.has(messageId);
  }

  async commitRtdnEntitlementAtomically(params: {
    messageId: string;
    uid: string;
    entitlement: EntitlementRecord;
    processedAtMs: number;
    claimToken?: {
      tokenHash: string;
      productId: string;
    };
  }): Promise<{ applied: boolean; reason?: 'duplicate_message' | 'stale_update' }> {
    if (this.processedRtdn.has(params.messageId)) {
      return { applied: false, reason: 'duplicate_message' };
    }
    if (params.claimToken) {
      const existingToken = this.tokens.get(params.claimToken.tokenHash);
      if (existingToken && existingToken.uid !== params.uid) {
        throw new BackendValidationError(
          'permission-denied',
          'Purchase token is already linked to another user account.'
        );
      }
    }
    const existing = this.entitlements.get(params.uid);
    if (!shouldApplyEntitlementUpdate(existing, params.entitlement)) {
      this.processedRtdn.add(params.messageId);
      return { applied: false, reason: 'stale_update' };
    }
    if (params.claimToken) {
      this.tokens.set(params.claimToken.tokenHash, {
        uid: params.uid,
        productId: params.claimToken.productId,
        updatedAtMs: params.entitlement.updatedAt,
      });
    }
    this.entitlements.set(params.uid, params.entitlement);
    this.processedRtdn.add(params.messageId);
    return { applied: true };
  }

  async markRtdnProcessedIfNew(messageId: string): Promise<boolean> {
    if (this.processedRtdn.has(messageId)) return false;
    this.processedRtdn.add(messageId);
    return true;
  }
}

class MockPlayApiClient implements PlayDeveloperApiClient {
  getCalls = 0;
  acknowledgeCalls = 0;
  nextResponse: PlaySubscriptionV2Response | Error = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: true },
      },
    ],
  };

  async getSubscriptionV2(): Promise<PlaySubscriptionV2Response> {
    this.getCalls++;
    if (this.nextResponse instanceof Error) {
      throw this.nextResponse;
    }
    return this.nextResponse;
  }

  async acknowledgeSubscription(): Promise<void> {
    this.acknowledgeCalls++;
  }
}

const FIXED_NOW = 1_750_000_000_000;
const VALID_TOKEN = 'mock-play-purchase-token-1234567890';

test('1. Unauthenticated verification request is rejected', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await assert.rejects(
    () =>
      verifyPlaySubscriptionCore(
        null,
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'unauthenticated'
  );
  assert.equal(playApi.getCalls, 0);
});

test('2. Invalid product ID is rejected', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await assert.rejects(
    () =>
      verifyPlaySubscriptionCore(
        'uid-1',
        { productId: 'wrong_product', purchaseToken: VALID_TOKEN },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'invalid-argument'
  );
});

test('3. Invalid purchase token is rejected', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await assert.rejects(
    () =>
      verifyPlaySubscriptionCore(
        'uid-1',
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: 'bad' },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'invalid-argument'
  );
});

test('4. Expired subscription writes inactive expired entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW - 60_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: false },
      },
    ],
  };

  const res = await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.entitlement.active, false);
  assert.equal(res.entitlement.status, 'expired');
  assert.equal(playApi.acknowledgeCalls, 0);
});

test('5. Active subscription grants entitlement, hashes token, and acknowledges pending purchase', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  const res = await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.verified, true);
  assert.equal(res.entitlement.active, true);
  assert.equal(res.entitlement.status, 'active');
  assert.equal(res.entitlement.purchaseTokenHash, hashPurchaseToken(VALID_TOKEN));
  assert.notEqual(res.entitlement.purchaseTokenHash, VALID_TOKEN);
  assert.equal(playApi.acknowledgeCalls, 1);
});

test('6. Cancelled but still valid subscription remains active until expiry', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_CANCELED',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW + 86_400_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: false },
      },
    ],
  };

  const res = await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.entitlement.active, true);
  assert.equal(res.entitlement.status, 'canceled');
  assert.equal(res.entitlement.autoRenewing, false);
});

test('7. Revoked subscription immediately deactivates entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_REVOKED',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW + 86_400_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: false },
      },
    ],
  };

  const res = await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.entitlement.active, false);
  assert.equal(res.entitlement.status, 'revoked');
});

test('8. Duplicate purchase token linked to another UID is rejected', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-owner-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  await assert.rejects(
    () =>
      verifyPlaySubscriptionCore(
        'uid-attacker-2',
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'permission-denied'
  );
  assert.equal(store.entitlements.has('uid-attacker-2'), false);
});

test('9. Invalid RTDN payload is rejected safely', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  const badBase64 = Buffer.from(
    JSON.stringify({ packageName: 'com.wrong.app' }),
    'utf8'
  ).toString('base64');

  await assert.rejects(
    () =>
      processPlayRtdnCore('msg-invalid', badBase64, {
        playApi,
        store,
        nowMs: () => FIXED_NOW,
      }),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'invalid-argument'
  );
  assert.equal(playApi.getCalls, 0);
});

test('10. Duplicate RTDN notification is ignored idempotently after first processing', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: VALID_TOKEN,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const first = await processPlayRtdnCore('msg-100', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 1000,
  });
  assert.equal(first.processed, true);

  const second = await processPlayRtdnCore('msg-100', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 2000,
  });
  assert.equal(second.processed, false);
  assert.equal(second.reason, 'duplicate_message');
});

test('11. Restore with no purchases returns restored=false cleanly', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  const res = await restoreEntitlementCore(
    'uid-1',
    { purchases: [] },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.restored, false);
  assert.equal(res.reason, 'no_active_purchase');
  assert.equal(playApi.getCalls, 0);
});

test('12. Restore with a valid subscription revalidates and restores entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  const res = await restoreEntitlementCore(
    'uid-1',
    {
      purchases: [{ productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN }],
    },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.restored, true);
  assert.equal(res.entitlement?.active, true);
  assert.equal(res.reason, 'verified_from_play');
});

test('13. Play API failure during RTDN does NOT mark message processed and throws sanitized error', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  playApi.nextResponse = new Error(
    `GaxiosError: request to https://androidpublisher.googleapis.com/${VALID_TOKEN} failed with secret-key`
  );

  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: VALID_TOKEN,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  await assert.rejects(
    () =>
      processPlayRtdnCore('msg-retry-1', rtdnData, {
        playApi,
        store,
        nowMs: () => FIXED_NOW + 1000,
      }),
    (err: unknown) =>
      err instanceof BackendValidationError &&
      err.code === 'unavailable' &&
      !err.message.includes(VALID_TOKEN) &&
      !err.message.includes('secret-key')
  );

  // Must remain unprocessed so Pub/Sub retry succeeds once Play API recovers.
  assert.equal(store.processedRtdn.has('msg-retry-1'), false);

  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_100_000_000_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: true },
      },
    ],
  };

  const retryResult = await processPlayRtdnCore('msg-retry-1', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 2000,
  });
  assert.equal(retryResult.processed, true);
  assert.equal(store.processedRtdn.has('msg-retry-1'), true);
});

test('14. Restore sanitizes Google Play API errors', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = new Error(`Raw googleapis failure with token=${VALID_TOKEN}`);

  await assert.rejects(
    () =>
      restoreEntitlementCore(
        'uid-1',
        { purchases: [{ productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN }] },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError &&
      err.code === 'unavailable' &&
      !err.message.includes(VALID_TOKEN) &&
      !err.message.includes('Raw googleapis')
  );
});

test('15. Stale RTDN does not overwrite newer verified entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  // Newer verification at FIXED_NOW + 5000 sets revoked state.
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_REVOKED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
      },
    ],
  };
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW + 5000 }
  );

  // Delayed RTDN with older verification timestamp FIXED_NOW + 1000 arrives later.
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: true },
      },
    ],
  };
  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: VALID_TOKEN,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const staleRes = await processPlayRtdnCore('msg-stale-1', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 1000,
  });
  assert.equal(staleRes.processed, false);
  assert.equal(staleRes.reason, 'stale_update');
  assert.equal(store.processedRtdn.has('msg-stale-1'), true);
  assert.equal((await store.getEntitlement('uid-1'))?.status, 'revoked');
  assert.equal((await store.getEntitlement('uid-1'))?.active, false);
});

test('16. Concurrent duplicate RTDN messages are handled atomically', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: VALID_TOKEN,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const [r1, r2] = await Promise.all([
    processPlayRtdnCore('msg-concurrent-1', rtdnData, {
      playApi,
      store,
      nowMs: () => FIXED_NOW + 1000,
    }),
    processPlayRtdnCore('msg-concurrent-1', rtdnData, {
      playApi,
      store,
      nowMs: () => FIXED_NOW + 1000,
    }),
  ]);

  const appliedCount = [r1, r2].filter((r) => r.processed).length;
  assert.equal(appliedCount, 1);
  assert.equal(
    [r1, r2].some((r) => !r.processed && r.reason === 'duplicate_message'),
    true
  );
});

test('17. Older concurrent verifyPlaySubscription does not overwrite newer state', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  // Newer state written at FIXED_NOW + 10_000
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW).toISOString(),
      },
    ],
  };
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW + 10_000 }
  );

  // Older verification at FIXED_NOW + 1000 finishes late
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: true },
      },
    ],
  };
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW + 1000 }
  );

  const current = await store.getEntitlement('uid-1');
  assert.equal(current?.status, 'expired');
  assert.equal(current?.active, false);
});

test('18. Delayed old-token EXPIRED RTDN does not overwrite newer active token entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const oldToken = 'mock-old-token-1234567890';
  const newToken = 'mock-new-token-0987654321';

  // 1. User claims oldToken initially
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: oldToken },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  // 2. User purchases replacement newToken
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: newToken },
    { playApi, store, nowMs: () => FIXED_NOW + 5000 }
  );

  // 3. Delayed EXPIRED RTDN arrives later for oldToken with newer wall-clock nowMs
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW + 1000).toISOString(),
      },
    ],
  };
  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 13,
        purchaseToken: oldToken,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const rtdnRes = await processPlayRtdnCore('msg-old-expired-1', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 20_000,
  });

  assert.equal(rtdnRes.processed, false);
  assert.equal(rtdnRes.reason, 'stale_update');
  const current = await store.getEntitlement('uid-1');
  assert.equal(current?.active, true);
  assert.equal(current?.status, 'active');
  assert.equal(current?.purchaseTokenHash, hashPurchaseToken(newToken));
  // Old token ownership record must remain intact so another UID cannot claim it
  assert.equal((await store.getTokenOwner(hashPurchaseToken(oldToken)))?.uid, 'uid-1');
});

test('19. Delayed old-token REVOKED RTDN does not overwrite newer active token, while same-token revocation still revokes', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const oldToken = 'mock-old-token-revoked-123';
  const newToken = 'mock-new-token-active-456';

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: oldToken },
    { playApi, store, nowMs: () => FIXED_NOW }
  );
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: newToken },
    { playApi, store, nowMs: () => FIXED_NOW + 5000 }
  );

  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_REVOKED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
      },
    ],
  };

  // Delayed REVOKED RTDN for oldToken must NOT deactivate newToken
  const oldRtdn = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 12,
        purchaseToken: oldToken,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const oldRes = await processPlayRtdnCore('msg-old-revoked-1', oldRtdn, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 10_000,
  });
  assert.equal(oldRes.processed, false);
  assert.equal(oldRes.reason, 'stale_update');
  assert.equal((await store.getEntitlement('uid-1'))?.active, true);

  // Legitimate REVOKED RTDN for same active newToken MUST revoke access
  const newRtdn = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 12,
        purchaseToken: newToken,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const newRes = await processPlayRtdnCore('msg-new-revoked-1', newRtdn, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 15_000,
  });
  assert.equal(newRes.processed, true);
  assert.equal((await store.getEntitlement('uid-1'))?.active, false);
  assert.equal((await store.getEntitlement('uid-1'))?.status, 'revoked');
});

test('20. Restore continues past failed/conflicting first candidate and succeeds on later active candidate', async () => {
  const store = new InMemoryEntitlementStore();
  const otherUidToken = 'mock-other-uid-token-111';
  const expiredToken = 'mock-expired-token-222';
  const activeToken = 'mock-active-token-333';

  const playApi: PlayDeveloperApiClient = {
    async getSubscriptionV2(_pkg, token) {
      if (token === expiredToken) {
        return {
          subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
          lineItems: [
            {
              productId: EXPECTED_PRODUCT_ID,
              expiryTime: new Date(FIXED_NOW - 10_000).toISOString(),
            },
          ],
        };
      }
      return {
        subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
        acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
        lineItems: [
          {
            productId: EXPECTED_PRODUCT_ID,
            expiryTime: new Date(2_000_000_000_000).toISOString(),
            autoRenewingPlan: { autoRenewEnabled: true },
          },
        ],
      };
    },
    async acknowledgeSubscription() {},
  };

  // Claim otherUidToken under uid-other
  await verifyPlaySubscriptionCore(
    'uid-other',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: otherUidToken },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const res = await restoreEntitlementCore(
    'uid-1',
    {
      purchases: [
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: otherUidToken },
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: expiredToken },
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: activeToken },
      ],
    },
    { playApi, store, nowMs: () => FIXED_NOW + 1000 }
  );

  assert.equal(res.restored, true);
  assert.equal(res.reason, 'verified_from_play');
  assert.equal(res.entitlement?.active, true);
  assert.equal(res.entitlement?.purchaseTokenHash, hashPurchaseToken(activeToken));
});

test('21. Restore with Google Play API unavailable throws unavailable instead of returning no_active_purchase', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = new Error(`Play outage for ${VALID_TOKEN}`);

  await assert.rejects(
    () =>
      restoreEntitlementCore(
        'uid-1',
        {
          purchases: [
            { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
            { productId: EXPECTED_PRODUCT_ID, purchaseToken: 'mock-second-token-999' },
          ],
        },
        { playApi, store, nowMs: () => FIXED_NOW }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError &&
      err.code === 'unavailable' &&
      !err.message.includes(VALID_TOKEN)
  );
});

test('22. Restore preserves cross-UID permission-denied when all candidates fail with ownership conflict', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-owner',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  await assert.rejects(
    () =>
      restoreEntitlementCore(
        'uid-attacker',
        { purchases: [{ productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN }] },
        { playApi, store, nowMs: () => FIXED_NOW + 1000 }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'permission-denied'
  );
});

test('23. Restore returns no_active_purchase when all candidates are invalid or expired', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW - 5000).toISOString(),
      },
    ],
  };

  const res = await restoreEntitlementCore(
    'uid-1',
    {
      purchases: [
        { productId: 'wrong_product', purchaseToken: VALID_TOKEN },
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: 'short' },
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
      ],
    },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  assert.equal(res.restored, false);
  assert.equal(res.reason, 'no_active_purchase');
  assert.equal(res.entitlement?.active, false);
});

test('24. Linked token B RTDN arriving before client verification resolves to Token A owner and preserves old token ownership', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const tokenA = 'mock-linked-token-A-11111';
  const tokenB = 'mock-linked-token-B-22222';

  // Token A claimed by uid-1
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenA },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  // Token B RTDN arrives before Flutter calls verifyPlaySubscription; Play returns linkedPurchaseToken: tokenA
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    linkedPurchaseToken: tokenA,
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_100_000_000_000).toISOString(),
        autoRenewingPlan: { autoRenewEnabled: true },
      },
    ],
  };

  const rtdnData = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: tokenB,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const res = await processPlayRtdnCore('msg-linked-b-1', rtdnData, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 5000,
  });

  assert.equal(res.processed, true);
  assert.equal(res.entitlement?.active, true);
  assert.equal(res.entitlement?.purchaseTokenHash, hashPurchaseToken(tokenB));
  assert.equal((await store.getTokenOwner(hashPurchaseToken(tokenB)))?.uid, 'uid-1');
  // Old token A ownership must remain intact
  assert.equal((await store.getTokenOwner(hashPurchaseToken(tokenA)))?.uid, 'uid-1');
});

test('25. Token B receives EXPIRED after replacing Token A and deactivates entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const tokenA = 'mock-replace-token-A-111';
  const tokenB = 'mock-replace-token-B-222';

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenA },
    { playApi, store, nowMs: () => FIXED_NOW }
  );
  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenB },
    { playApi, store, nowMs: () => FIXED_NOW + 5000 }
  );

  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    linkedPurchaseToken: tokenA,
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW + 6000).toISOString(),
      },
    ],
  };
  const rtdnB = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 13,
        purchaseToken: tokenB,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const res = await processPlayRtdnCore('msg-b-expired-1', rtdnB, {
    playApi,
    store,
    nowMs: () => FIXED_NOW + 10_000,
  });

  assert.equal(res.processed, true);
  assert.equal((await store.getEntitlement('uid-1'))?.active, false);
  assert.equal((await store.getEntitlement('uid-1'))?.status, 'expired');
});

test('26. Unknown unrelated Token C cannot claim ownership', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const tokenC = 'mock-unknown-token-C-333';

  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
      },
    ],
  };

  const rtdnC = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: tokenC,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  const res = await processPlayRtdnCore('msg-unknown-c-1', rtdnC, {
    playApi,
    store,
    nowMs: () => FIXED_NOW,
  });

  assert.equal(res.processed, false);
  assert.equal(res.reason, 'unknown_token_owner');
  assert.equal(await store.getTokenOwner(hashPurchaseToken(tokenC)), null);
});

test('27. Cross-UID linked-token ownership conflict is rejected', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  const tokenA = 'mock-victim-token-A-111';
  const tokenB = 'mock-attacker-token-B-222';

  await verifyPlaySubscriptionCore(
    'uid-victim',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenA },
    { playApi, store, nowMs: () => FIXED_NOW }
  );
  await verifyPlaySubscriptionCore(
    'uid-attacker',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenB },
    { playApi, store, nowMs: () => FIXED_NOW + 1000 }
  );

  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    linkedPurchaseToken: tokenA,
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
      },
    ],
  };

  const rtdnB = Buffer.from(
    JSON.stringify({
      packageName: EXPECTED_PACKAGE_NAME,
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: tokenB,
        subscriptionId: EXPECTED_PRODUCT_ID,
      },
    }),
    'utf8'
  ).toString('base64');

  await assert.rejects(
    () =>
      processPlayRtdnCore('msg-cross-uid-linked-1', rtdnB, {
        playApi,
        store,
        nowMs: () => FIXED_NOW + 2000,
      }),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'permission-denied'
  );
});

test('28. Empty restore with cached active entitlement does not return restored=true and does not delete entitlement', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const res = await restoreEntitlementCore(
    'uid-1',
    { purchases: [] },
    { playApi, store, nowMs: () => FIXED_NOW + 5000 }
  );

  assert.equal(res.restored, false);
  assert.equal(res.reason, 'no_active_purchase');
  // Existing entitlement in Firestore must not be deleted or overwritten
  const persisted = await store.getEntitlement('uid-1');
  assert.equal(persisted?.active, true);
  assert.equal(persisted?.status, 'active');
});

test('29. Empty restore with cached expired entitlement does not grant access', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(FIXED_NOW - 10_000).toISOString(),
      },
    ],
  };

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const res = await restoreEntitlementCore(
    'uid-1',
    { purchases: [] },
    { playApi, store, nowMs: () => FIXED_NOW + 1000 }
  );

  assert.equal(res.restored, false);
  assert.equal(res.reason, 'no_active_purchase');
  assert.equal(res.entitlement?.active, false);
});

test('30. Empty restore with cached revoked entitlement does not grant access', async () => {
  const store = new InMemoryEntitlementStore();
  const playApi = new MockPlayApiClient();
  playApi.nextResponse = {
    subscriptionState: 'SUBSCRIPTION_STATE_REVOKED',
    lineItems: [
      {
        productId: EXPECTED_PRODUCT_ID,
        expiryTime: new Date(2_000_000_000_000).toISOString(),
      },
    ],
  };

  await verifyPlaySubscriptionCore(
    'uid-1',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: VALID_TOKEN },
    { playApi, store, nowMs: () => FIXED_NOW }
  );

  const res = await restoreEntitlementCore(
    'uid-1',
    { purchases: [] },
    { playApi, store, nowMs: () => FIXED_NOW + 1000 }
  );

  assert.equal(res.restored, false);
  assert.equal(res.reason, 'no_active_purchase');
  assert.equal(res.entitlement?.active, false);
  assert.equal(res.entitlement?.status, 'revoked');
});
