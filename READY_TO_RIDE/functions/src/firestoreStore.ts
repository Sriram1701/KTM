import { Firestore } from 'firebase-admin/firestore';
import { AccountDeletionStore } from './accountDeletionService';
import { shouldApplyEntitlementUpdate } from './entitlementService';
import {
  BackendValidationError,
  EntitlementRecord,
  EntitlementStore,
  PurchaseTokenIndexRecord,
} from './types';

export class FirestoreEntitlementStore
  implements EntitlementStore, AccountDeletionStore
{
  constructor(private readonly db: Firestore) {}

  async claimTokenAndWriteEntitlement(params: {
    tokenHash: string;
    uid: string;
    productId: string;
    entitlement: EntitlementRecord;
  }): Promise<{ conflictOwnerUid?: string; skippedStale?: boolean }> {
    const tokenRef = this.db.collection('purchase_tokens').doc(params.tokenHash);
    const entitlementRef = this.db
      .collection('users')
      .doc(params.uid)
      .collection('entitlements')
      .doc('ad_free');

    return this.db.runTransaction(async (tx) => {
      const tokenSnap = await tx.get(tokenRef);
      if (tokenSnap.exists) {
        const existing = tokenSnap.data() as PurchaseTokenIndexRecord;
        if (existing.uid && existing.uid !== params.uid) {
          return { conflictOwnerUid: existing.uid };
        }
      }

      const entitlementSnap = await tx.get(entitlementRef);
      const existingEntitlement = entitlementSnap.exists
        ? (entitlementSnap.data() as EntitlementRecord)
        : null;

      tx.set(tokenRef, {
        uid: params.uid,
        productId: params.productId,
        updatedAtMs: params.entitlement.updatedAt,
      });

      if (!shouldApplyEntitlementUpdate(existingEntitlement, params.entitlement)) {
        return { skippedStale: true };
      }

      tx.set(entitlementRef, params.entitlement, { merge: false });
      return {};
    });
  }

  async getTokenOwner(tokenHash: string): Promise<PurchaseTokenIndexRecord | null> {
    const snap = await this.db.collection('purchase_tokens').doc(tokenHash).get();
    if (!snap.exists) return null;
    return snap.data() as PurchaseTokenIndexRecord;
  }

  async getEntitlement(uid: string): Promise<EntitlementRecord | null> {
    const snap = await this.db
      .collection('users')
      .doc(uid)
      .collection('entitlements')
      .doc('ad_free')
      .get();
    if (!snap.exists) return null;
    return snap.data() as EntitlementRecord;
  }

  async writeEntitlement(uid: string, entitlement: EntitlementRecord): Promise<void> {
    await this.db
      .collection('users')
      .doc(uid)
      .collection('entitlements')
      .doc('ad_free')
      .set(entitlement, { merge: false });
  }

  async isRtdnProcessed(messageId: string): Promise<boolean> {
    const snap = await this.db.collection('processed_rtdn').doc(messageId).get();
    return snap.exists;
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
    const rtdnRef = this.db.collection('processed_rtdn').doc(params.messageId);
    const entitlementRef = this.db
      .collection('users')
      .doc(params.uid)
      .collection('entitlements')
      .doc('ad_free');
    const tokenRef = params.claimToken
      ? this.db.collection('purchase_tokens').doc(params.claimToken.tokenHash)
      : null;

    return this.db.runTransaction(async (tx) => {
      const rtdnSnap = await tx.get(rtdnRef);
      if (rtdnSnap.exists) {
        return { applied: false, reason: 'duplicate_message' };
      }

      if (tokenRef) {
        const tokenSnap = await tx.get(tokenRef);
        if (tokenSnap.exists) {
          const existingToken = tokenSnap.data() as PurchaseTokenIndexRecord;
          if (existingToken.uid && existingToken.uid !== params.uid) {
            throw new BackendValidationError(
              'permission-denied',
              'Purchase token is already linked to another user account.'
            );
          }
        }
      }

      const entitlementSnap = await tx.get(entitlementRef);
      const existingEntitlement = entitlementSnap.exists
        ? (entitlementSnap.data() as EntitlementRecord)
        : null;

      if (!shouldApplyEntitlementUpdate(existingEntitlement, params.entitlement)) {
        tx.set(rtdnRef, { processedAtMs: params.processedAtMs });
        return { applied: false, reason: 'stale_update' };
      }

      if (tokenRef && params.claimToken) {
        tx.set(tokenRef, {
          uid: params.uid,
          productId: params.claimToken.productId,
          updatedAtMs: params.entitlement.updatedAt,
        });
      }
      tx.set(entitlementRef, params.entitlement, { merge: false });
      tx.set(rtdnRef, { processedAtMs: params.processedAtMs });
      return { applied: true };
    });
  }

  async markRtdnProcessedIfNew(
    messageId: string,
    processedAtMs: number
  ): Promise<boolean> {
    const docRef = this.db.collection('processed_rtdn').doc(messageId);
    return this.db.runTransaction(async (tx) => {
      const snap = await tx.get(docRef);
      if (snap.exists) return false;
      tx.set(docRef, { processedAtMs });
      return true;
    });
  }

  async deleteUserFirestoreData(uid: string): Promise<void> {
    const userRef = this.db.collection('users').doc(uid);
    await this.db.recursiveDelete(userRef);
  }
}
