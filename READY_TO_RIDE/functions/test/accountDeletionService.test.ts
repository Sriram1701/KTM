import assert from 'node:assert/strict';
import test from 'node:test';
import {
  AccountDeletionStore,
  AuthUserDeleter,
  deleteUserAccountCore,
} from '../src/accountDeletionService';
import {
  EXPECTED_PRODUCT_ID,
  hashPurchaseToken,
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

class InMemoryDeletionTestStore implements EntitlementStore, AccountDeletionStore {
  readonly userDocs = new Map<string, Record<string, unknown>>();
  readonly entitlements = new Map<string, EntitlementRecord>();
  readonly nestedDocs = new Map<string, Record<string, unknown>>();
  readonly tokens = new Map<string, PurchaseTokenIndexRecord>();
  readonly processedRtdn = new Set<string>();
  failNextDelete = false;
  deleteCalls: string[] = [];

  async deleteUserFirestoreData(uid: string): Promise<void> {
    this.deleteCalls.push(uid);
    if (this.failNextDelete) {
      this.failNextDelete = false;
      throw new Error('Firestore transient failure for ' + uid);
    }
    this.userDocs.delete(uid);
    this.entitlements.delete(uid);
    for (const key of Array.from(this.nestedDocs.keys())) {
      if (key.startsWith(`users/${uid}/`)) {
        this.nestedDocs.delete(key);
      }
    }
  }

  async claimTokenAndWriteEntitlement(params: {
    tokenHash: string;
    uid: string;
    productId: string;
    entitlement: EntitlementRecord;
  }): Promise<{ conflictOwnerUid?: string }> {
    const existing = this.tokens.get(params.tokenHash);
    if (existing && existing.uid !== params.uid) {
      return { conflictOwnerUid: existing.uid };
    }
    this.tokens.set(params.tokenHash, {
      uid: params.uid,
      productId: params.productId,
      updatedAtMs: params.entitlement.updatedAt,
    });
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

  async commitRtdnEntitlementAtomically(): Promise<{ applied: boolean }> {
    return { applied: true };
  }

  async markRtdnProcessedIfNew(): Promise<boolean> {
    return true;
  }
}

class InMemoryAuthDeleter implements AuthUserDeleter {
  readonly existingUids = new Set<string>();
  readonly deletedOrder: string[] = [];
  failNextWith: unknown = null;

  async deleteAuthUser(uid: string): Promise<void> {
    if (this.failNextWith) {
      const err = this.failNextWith;
      this.failNextWith = null;
      throw err;
    }
    if (!this.existingUids.has(uid)) {
      const notFound = new Error('User not found') as Error & { code?: string };
      notFound.code = 'auth/user-not-found';
      throw notFound;
    }
    this.existingUids.delete(uid);
    this.deletedOrder.push(uid);
  }
}

const FIXED_NOW = 1_750_000_000_000;

test('1. Unauthenticated deleteUserAccount request is rejected', async () => {
  const store = new InMemoryDeletionTestStore();
  const auth = new InMemoryAuthDeleter();

  for (const invalidUid of [null, undefined, '', '   ']) {
    await assert.rejects(
      () => deleteUserAccountCore(invalidUid, { store, auth }),
      (err: unknown) =>
        err instanceof BackendValidationError && err.code === 'unauthenticated'
    );
  }
  assert.equal(store.deleteCalls.length, 0);
  assert.equal(auth.deletedOrder.length, 0);
});

test('2. User deletes only own account, nested collections, and preserves other user and purchase_tokens', async () => {
  const store = new InMemoryDeletionTestStore();
  const auth = new InMemoryAuthDeleter();
  auth.existingUids.add('uid-a');
  auth.existingUids.add('uid-b');

  store.userDocs.set('uid-a', { created: true });
  store.userDocs.set('uid-b', { created: true });
  store.nestedDocs.set('users/uid-a/entitlements/ad_free', { active: true });
  store.nestedDocs.set('users/uid-a/profile/prefs', { theme: 'dark' });
  store.nestedDocs.set('users/uid-b/entitlements/ad_free', { active: true });

  const tokenA = 'mock-play-token-uid-a-12345';
  const playApi: PlayDeveloperApiClient = {
    async getSubscriptionV2(): Promise<PlaySubscriptionV2Response> {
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

  await verifyPlaySubscriptionCore(
    'uid-a',
    { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenA },
    { playApi, store, nowMs: () => FIXED_NOW }
  );
  store.processedRtdn.add('msg-keep-1');

  const res = await deleteUserAccountCore('uid-a', { store, auth });
  assert.deepEqual(res, { deleted: true, alreadyDeleted: false });

  // uid-a data & Auth deleted
  assert.equal(store.userDocs.has('uid-a'), false);
  assert.equal(store.entitlements.has('uid-a'), false);
  assert.equal(store.nestedDocs.has('users/uid-a/entitlements/ad_free'), false);
  assert.equal(store.nestedDocs.has('users/uid-a/profile/prefs'), false);
  assert.equal(auth.existingUids.has('uid-a'), false);

  // uid-b data & Auth untouched
  assert.equal(store.userDocs.has('uid-b'), true);
  assert.equal(store.nestedDocs.has('users/uid-b/entitlements/ad_free'), true);
  assert.equal(auth.existingUids.has('uid-b'), true);

  // Purchase token anti-fraud record & RTDN idempotency preserved
  assert.equal(
    (await store.getTokenOwner(hashPurchaseToken(tokenA)))?.uid,
    'uid-a'
  );
  assert.equal(store.processedRtdn.has('msg-keep-1'), true);

  // Another UID still cannot claim uid-a's purchase token after account deletion
  await assert.rejects(
    () =>
      verifyPlaySubscriptionCore(
        'uid-b',
        { productId: EXPECTED_PRODUCT_ID, purchaseToken: tokenA },
        { playApi, store, nowMs: () => FIXED_NOW + 1000 }
      ),
    (err: unknown) =>
      err instanceof BackendValidationError && err.code === 'permission-denied'
  );
});

test('3. Repeated deletion request is idempotent when Auth user is already deleted', async () => {
  const store = new InMemoryDeletionTestStore();
  const auth = new InMemoryAuthDeleter();
  auth.existingUids.add('uid-repeat');

  const first = await deleteUserAccountCore('uid-repeat', { store, auth });
  assert.deepEqual(first, { deleted: true, alreadyDeleted: false });

  const second = await deleteUserAccountCore('uid-repeat', { store, auth });
  assert.deepEqual(second, { deleted: true, alreadyDeleted: true });
});

test('4. Firestore cleanup failure aborts before deleting Firebase Auth user and allows safe retry', async () => {
  const store = new InMemoryDeletionTestStore();
  const auth = new InMemoryAuthDeleter();
  auth.existingUids.add('uid-retry-fs');
  store.userDocs.set('uid-retry-fs', { ok: true });
  store.failNextDelete = true;

  await assert.rejects(
    () => deleteUserAccountCore('uid-retry-fs', { store, auth }),
    (err: unknown) =>
      err instanceof BackendValidationError &&
      err.code === 'unavailable' &&
      !err.message.includes('uid-retry-fs')
  );

  // Auth user MUST still exist so the user can retry
  assert.equal(auth.existingUids.has('uid-retry-fs'), true);

  const retry = await deleteUserAccountCore('uid-retry-fs', { store, auth });
  assert.deepEqual(retry, { deleted: true, alreadyDeleted: false });
  assert.equal(auth.existingUids.has('uid-retry-fs'), false);
  assert.equal(store.userDocs.has('uid-retry-fs'), false);
});

test('5. Firebase Auth deletion failure reports error without claiming success and succeeds on retry', async () => {
  const store = new InMemoryDeletionTestStore();
  const auth = new InMemoryAuthDeleter();
  auth.existingUids.add('uid-retry-auth');
  store.nestedDocs.set('users/uid-retry-auth/entitlements/ad_free', { active: false });
  auth.failNextWith = new Error('Internal Auth Admin outage secret-detail');

  await assert.rejects(
    () => deleteUserAccountCore('uid-retry-auth', { store, auth }),
    (err: unknown) =>
      err instanceof BackendValidationError &&
      err.code === 'unavailable' &&
      !err.message.includes('secret-detail')
  );

  assert.equal(auth.existingUids.has('uid-retry-auth'), true);

  const retry = await deleteUserAccountCore('uid-retry-auth', { store, auth });
  assert.deepEqual(retry, { deleted: true, alreadyDeleted: false });
  assert.equal(auth.existingUids.has('uid-retry-auth'), false);
});
