// users/{uid}/notifications/{id}: M5 "Updates". Admin scripts write them;
// the owner reads them and can change only `read`.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, Timestamp, updateDoc,
} from 'firebase/firestore';
import { ALICE, BOB, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();
const PATH = 'users/alice/notifications/n1';

function notificationData(overrides = {}) {
  return {
    kind: 'update',
    title: 'Your report FK-0042 is in review',
    body: 'Thanks! The team is checking it.',
    read: false,
    createdAt: Timestamp.now(),
    ...overrides,
  };
}

/** Seeds one notification as the admin would (Rules off). */
async function seedNotification(overrides = {}) {
  await seedUser(t.env, ALICE);
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), PATH), notificationData(overrides));
  });
}

describe('notifications: read', () => {
  it('owner can get and list', async () => {
    await seedNotification();
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(getDoc(doc(db, PATH)));
    await assertSucceeds(getDocs(collection(db, 'users/alice/notifications')));
  });

  it('another user or signed out cannot read', async () => {
    await seedNotification();
    await assertFails(getDoc(doc(dbAs(t.env, BOB), PATH)));
    await assertFails(getDocs(collection(dbAs(t.env, BOB), 'users/alice/notifications')));
    await assertFails(getDoc(doc(dbSignedOut(t.env), PATH)));
  });
});

describe('notifications: write', () => {
  it('owner marks read and unread', async () => {
    await seedNotification();
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(updateDoc(doc(db, PATH), { read: true }));
    await assertSucceeds(updateDoc(doc(db, PATH), { read: false }));
  });

  it('only `read` may change, and only to a bool', async () => {
    await seedNotification();
    const db = dbAs(t.env, ALICE);
    await assertFails(updateDoc(doc(db, PATH), { read: 'yes' }));
    await assertFails(updateDoc(doc(db, PATH), { read: true, title: 'Changed' }));
    await assertFails(updateDoc(doc(db, PATH), { extra: 1 }));
    await assertFails(updateDoc(doc(db, PATH), { createdAt: serverTimestamp() }));
  });

  it('the app can never create or delete', async () => {
    await seedNotification();
    const db = dbAs(t.env, ALICE);
    await assertFails(setDoc(doc(db, 'users/alice/notifications/n2'), notificationData()));
    await assertFails(deleteDoc(doc(db, PATH)));
  });

  it('another user cannot mark read', async () => {
    await seedNotification();
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), PATH), { read: true }));
  });
});
