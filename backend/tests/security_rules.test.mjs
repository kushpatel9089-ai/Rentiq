/**
 * Security Rules verification suite for Firestore (`firestore.rules`) & Storage (`storage.rules`).
 *
 * Run against Firebase Local Emulator Suite once `firebase-tools` is installed:
 *   npm i -D @firebase/rules-unit-testing mocha
 *   firebase emulators:exec --only firestore,storage "npx mocha backend/tests/security_rules.test.mjs"
 */

import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

let testEnv;

describe('Rentiq Firestore & Storage Security Rules', function () {
  before(async function () {
    testEnv = await initializeTestEnvironment({
      projectId: 'demo-rentiq-rules',
      firestore: {
        rules: fs.readFileSync('firestore.rules', 'utf8'),
      },
      storage: {
        rules: fs.readFileSync('storage.rules', 'utf8'),
      },
    });
  });

  after(async function () {
    if (testEnv) await testEnv.cleanup();
  });

  beforeEach(async function () {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.collection('users').doc('u_alice').set({
        name: 'Alice',
        email: 'alice@rentiq.in',
        kycStatus: 'pending',
        status: 'active',
        depositHeld: 0,
      });
      await db.collection('products').doc('p_live').set({
        title: 'Sony Camera',
        providerId: 'prv_1',
        status: 'live',
      });
      await db.collection('products').doc('p_pending').set({
        title: 'Pending Drone',
        providerId: 'prv_1',
        status: 'pending_review',
      });
      await db.collection('bookings').doc('b_1').set({
        userId: 'u_alice',
        providerId: 'prv_1',
        stage: 'confirmed',
      });
      await db.collection('chats').doc('c_1').set({
        participants: ['u_alice', 'prv_1'],
        lastMessage: 'Hello',
      });
    });
  });

  it('denies client writes to server-only collections (otp_requests, wallets, withdrawals, bookings)', async function () {
    const aliceDb = testEnv.authenticatedContext('u_alice').firestore();
    await assertFails(aliceDb.collection('otp_requests').doc('x').set({ codeHash: 'abc' }));
    await assertFails(aliceDb.collection('wallets').doc('u_alice').set({ availableBalance: 99999 }));
    await assertFails(aliceDb.collection('withdrawals').doc('w1').set({ amount: 5000 }));
    await assertFails(aliceDb.collection('bookings').doc('b_2').set({ userId: 'u_alice', totalAmount: 1 }));
  });

  it('prevents users from self-approving kycStatus or reading another user profile', async function () {
    const aliceDb = testEnv.authenticatedContext('u_alice').firestore();
    const bobDb = testEnv.authenticatedContext('u_bob').firestore();
    await assertFails(aliceDb.collection('users').doc('u_alice').update({ kycStatus: 'verified' }));
    await assertSucceeds(aliceDb.collection('users').doc('u_alice').update({ name: 'Alice K' }));
    await assertFails(bobDb.collection('users').doc('u_alice').get());
  });

  it('shows only live products to renters, while providers read their own pending listings', async function () {
    const aliceDb = testEnv.authenticatedContext('u_alice').firestore();
    const provDb = testEnv.authenticatedContext('prv_1').firestore();
    await assertSucceeds(aliceDb.collection('products').doc('p_live').get());
    await assertFails(aliceDb.collection('products').doc('p_pending').get());
    await assertSucceeds(provDb.collection('products').doc('p_pending').get());
  });

  it('scopes bookings and chat participants strictly', async function () {
    const aliceDb = testEnv.authenticatedContext('u_alice').firestore();
    const bobDb = testEnv.authenticatedContext('u_bob').firestore();
    await assertSucceeds(aliceDb.collection('bookings').doc('b_1').get());
    await assertFails(bobDb.collection('bookings').doc('b_1').get());
    await assertSucceeds(aliceDb.collection('chats').doc('c_1').get());
    await assertFails(bobDb.collection('chats').doc('c_1').get());
    await assertSucceeds(
      aliceDb.collection('chats').doc('c_1').collection('messages').add({
        senderUid: 'u_alice',
        text: 'Pickup at 10 AM?',
      }),
    );
    await assertFails(
      bobDb.collection('chats').doc('c_1').collection('messages').add({
        senderUid: 'u_bob',
        text: 'Unauthorized inject',
      }),
    );
  });

  it('restricts private kyc/{uid} storage uploads/reads to owner and admins', async function () {
    const aliceStorage = testEnv.authenticatedContext('u_alice').storage();
    const bobStorage = testEnv.authenticatedContext('u_bob').storage();
    const png = new Uint8Array([137, 80, 78, 71]);
    await assertSucceeds(
      aliceStorage.ref('kyc/u_alice/front.png').put(png, { contentType: 'image/png' }).then(),
    );
    await assertFails(
      bobStorage.ref('kyc/u_alice/front.png').getDownloadURL(),
    );
  });
});
