import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { defineSecret } from 'firebase-functions/params';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { onMessagePublished } from 'firebase-functions/v2/pubsub';
import { deleteUserAccountCore } from './accountDeletionService';
import {
  processPlayRtdnCore,
  restoreEntitlementCore,
  verifyPlaySubscriptionCore,
} from './entitlementService';
import { FirestoreEntitlementStore } from './firestoreStore';
import { GooglePlayApiClient } from './playApiClient';
import { BackendValidationError } from './types';

initializeApp();

const playServiceAccountSecret = defineSecret('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON');
const RTDN_TOPIC = 'play-billing-rtdn';

function mapToHttpsError(err: unknown): HttpsError {
  if (err instanceof BackendValidationError) {
    return new HttpsError(err.code, err.message);
  }
  return new HttpsError('internal', 'Internal entitlement verification error.');
}

export const verifyPlaySubscription = onCall(
  {
    region: 'asia-south1',
    secrets: [playServiceAccountSecret],
    enforceAppCheck: process.env.ENFORCE_APP_CHECK === 'true',
  },
  async (request) => {
    try {
      const db = getFirestore();
      const store = new FirestoreEntitlementStore(db);
      const playApi = new GooglePlayApiClient(playServiceAccountSecret.value());
      return await verifyPlaySubscriptionCore(
        request.auth?.uid,
        (request.data ?? {}) as { productId?: unknown; purchaseToken?: unknown },
        { playApi, store }
      );
    } catch (err) {
      throw mapToHttpsError(err);
    }
  }
);

export const restoreEntitlement = onCall(
  {
    region: 'asia-south1',
    secrets: [playServiceAccountSecret],
    enforceAppCheck: process.env.ENFORCE_APP_CHECK === 'true',
  },
  async (request) => {
    try {
      const db = getFirestore();
      const store = new FirestoreEntitlementStore(db);
      const playApi = new GooglePlayApiClient(playServiceAccountSecret.value());
      return await restoreEntitlementCore(
        request.auth?.uid,
        (request.data ?? {}) as {
          purchases?: Array<{ productId?: unknown; purchaseToken?: unknown }>;
        },
        { playApi, store }
      );
    } catch (err) {
      throw mapToHttpsError(err);
    }
  }
);

export const playRtdnWebhook = onMessagePublished(
  {
    topic: RTDN_TOPIC,
    region: 'asia-south1',
    secrets: [playServiceAccountSecret],
  },
  async (event) => {
    const db = getFirestore();
    const store = new FirestoreEntitlementStore(db);
    const playApi = new GooglePlayApiClient(playServiceAccountSecret.value());
    const messageId = event.id;
    const rawBase64 = event.data.message.data ?? '';

    await processPlayRtdnCore(messageId, rawBase64, { playApi, store });
  }
);

export const deleteUserAccount = onCall(
  {
    region: 'asia-south1',
    enforceAppCheck: process.env.ENFORCE_APP_CHECK === 'true',
  },
  async (request) => {
    try {
      const db = getFirestore();
      const store = new FirestoreEntitlementStore(db);
      const auth = getAuth();
      return await deleteUserAccountCore(request.auth?.uid, {
        store,
        auth: {
          deleteAuthUser: (uid) => auth.deleteUser(uid),
        },
      });
    } catch (err) {
      throw mapToHttpsError(err);
    }
  }
);
