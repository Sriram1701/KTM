import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { FirestoreEntitlementStore } from '../src/firestoreStore';

const RULES_PATH = resolve(__dirname, '../../../firestore.rules');
const PROJECT_ID = 'ready-to-navigate';

let testEnv: RulesTestEnvironment;

function parseEmulatorHostPort(): { host: string; port: number } {
  const raw = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080';
  const [host, portStr] = raw.split(':');
  return {
    host: host || '127.0.0.1',
    port: Number(portStr) || 8080,
  };
}

before(async () => {
  const { host, port } = parseEmulatorHostPort();
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(RULES_PATH, 'utf8'),
      host,
      port,
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

test('1. Authenticated owner can read own ad_free entitlement', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/uid-a/entitlements/ad_free'), {
      active: true,
      status: 'active',
    });
  });

  const db = testEnv.authenticatedContext('uid-a').firestore();
  const snap = await assertSucceeds(
    getDoc(doc(db, 'users/uid-a/entitlements/ad_free'))
  );
  assert.equal(snap.exists(), true);
  assert.equal(snap.data()?.active, true);
});

test('2. User A cannot read User B entitlement', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/uid-b/entitlements/ad_free'), {
      active: true,
      status: 'active',
    });
  });

  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(getDoc(doc(db, 'users/uid-b/entitlements/ad_free')));
});

test('3. Unauthenticated user cannot read any entitlement', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/uid-a/entitlements/ad_free'), {
      active: true,
      status: 'active',
    });
  });

  const db = testEnv.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'users/uid-a/entitlements/ad_free')));
});

test('4. Client create on entitlement is denied even for owner', async () => {
  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(
    setDoc(doc(db, 'users/uid-a/entitlements/ad_free'), {
      active: true,
      status: 'active',
    })
  );
});

test('5. Client update on entitlement is denied even for owner', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/uid-a/entitlements/ad_free'), {
      active: false,
      status: 'expired',
    });
  });

  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(
    updateDoc(doc(db, 'users/uid-a/entitlements/ad_free'), {
      active: true,
      status: 'active',
    })
  );
});

test('6. Client delete on entitlement is denied even for owner', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/uid-a/entitlements/ad_free'), {
      active: true,
      status: 'active',
    });
  });

  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(deleteDoc(doc(db, 'users/uid-a/entitlements/ad_free')));
});

test('7. Server-only collections purchase_tokens and processed_rtdn deny client read and write', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'purchase_tokens/hash-1'), { uid: 'uid-a' });
    await setDoc(doc(ctx.firestore(), 'processed_rtdn/msg-1'), { processedAtMs: 1 });
  });

  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(getDoc(doc(db, 'purchase_tokens/hash-1')));
  await assertFails(setDoc(doc(db, 'purchase_tokens/hash-2'), { uid: 'uid-a' }));
  await assertFails(getDoc(doc(db, 'processed_rtdn/msg-1')));
  await assertFails(setDoc(doc(db, 'processed_rtdn/msg-2'), { processedAtMs: 2 }));
});

test('8. Unrelated path is denied by default-deny rule', async () => {
  const db = testEnv.authenticatedContext('uid-a').firestore();
  await assertFails(setDoc(doc(db, 'other_collection/doc1'), { foo: 'bar' }));
  await assertFails(getDoc(doc(db, 'other_collection/doc1')));
});

test('9. FirestoreEntitlementStore.deleteUserFirestoreData deletes only target user nested docs and preserves other users & purchase_tokens', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/uid-a'), { profile: 'a' });
    await setDoc(doc(db, 'users/uid-a/entitlements/ad_free'), { active: true });
    await setDoc(doc(db, 'users/uid-b/entitlements/ad_free'), { active: true });
    await setDoc(doc(db, 'purchase_tokens/hash-uid-a'), { uid: 'uid-a' });
    await setDoc(doc(db, 'processed_rtdn/msg-1'), { processedAtMs: 1 });
  });

  const adminApp = getApps().length
    ? getApps()[0]
    : initializeApp({ projectId: PROJECT_ID });
  const adminDb = getFirestore(adminApp);
  const store = new FirestoreEntitlementStore(adminDb);

  await store.deleteUserFirestoreData('uid-a');

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    assert.equal((await getDoc(doc(db, 'users/uid-a'))).exists(), false);
    assert.equal(
      (await getDoc(doc(db, 'users/uid-a/entitlements/ad_free'))).exists(),
      false
    );
    assert.equal(
      (await getDoc(doc(db, 'users/uid-b/entitlements/ad_free'))).exists(),
      true
    );
    assert.equal((await getDoc(doc(db, 'purchase_tokens/hash-uid-a'))).exists(), true);
    assert.equal((await getDoc(doc(db, 'processed_rtdn/msg-1'))).exists(), true);
  });
});
