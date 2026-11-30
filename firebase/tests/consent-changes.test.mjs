// users/{uid}/consentChanges/{id}: BR-34 log of the optional switches
// (Privacy and your data 28), written with the settings change in one batch.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDocs, serverTimestamp, setDoc, Timestamp, updateDoc, writeBatch,
} from 'firebase/firestore';
import { ALICE, BOB, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

function change(overrides = {}) {
  return { key: 'crash', value: true, at: serverTimestamp(), ...overrides };
}

/** The app's switch batch: settings.{key} = value + the log doc. */
function switchBatch(db, user, id, { key = 'crash', value = true, log = {} } = {}) {
  const batch = writeBatch(db);
  batch.update(doc(db, `users/${user.uid}`), { [`settings.${key}`]: value });
  batch.set(doc(db, `users/${user.uid}/consentChanges/${id}`), change({ key, value, ...log }));
  return batch.commit();
}

describe('consentChanges: create (BR-34)', () => {
  it('the switch batch is allowed for crash and tips, on and off', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(switchBatch(db, ALICE, 'c1', { key: 'crash', value: true }));
    await assertSucceeds(switchBatch(db, ALICE, 'c2', { key: 'crash', value: false }));
    await assertSucceeds(switchBatch(db, ALICE, 'c3', { key: 'tips', value: false }));
    await assertSucceeds(switchBatch(db, ALICE, 'c4', { key: 'tips', value: true }));
  });

  it('denied when the log does not match the setting after the batch', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(switchBatch(db, ALICE, 'c1', { key: 'crash', value: true, log: { value: false } }));
    // A log alone, saying crash is on while the setting stays off.
    await assertFails(setDoc(doc(db, 'users/alice/consentChanges/c2'), change({ value: true })));
  });

  it('only crash or tips (required consents have no switch)', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    for (const key of ['terms', 'dataProcessing', 'buddy']) {
      await assertFails(setDoc(doc(db, `users/alice/consentChanges/${key}`), change({ key })));
    }
  });

  it('value must be a bool; at must be the server time; no extra or missing keys', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(switchBatch(db, ALICE, 'c1', { log: { value: 'yes' } }));
    await assertFails(
      switchBatch(db, ALICE, 'c2', { log: { at: Timestamp.fromDate(new Date('2026-01-01')) } }),
    );
    await assertFails(switchBatch(db, ALICE, 'c3', { log: { note: 'hi' } }));
    const batch = writeBatch(db);
    batch.update(doc(db, 'users/alice'), { 'settings.crash': true });
    batch.set(doc(db, 'users/alice/consentChanges/c4'), { key: 'crash', value: true });
    await assertFails(batch.commit());
  });

  it('denied before the user doc exists', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice/consentChanges/c1'), change()));
  });

  it("user B cannot write into user A's log", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, BOB), 'users/alice/consentChanges/c1'), change()));
  });
});

describe('consentChanges: append-only, owner reads', () => {
  it('no update or delete, even by the owner', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await switchBatch(db, ALICE, 'c1');
    const ref = doc(db, 'users/alice/consentChanges/c1');
    await assertFails(updateDoc(ref, { value: false }));
    await assertFails(deleteDoc(ref));
  });

  it('owner can list own log; others and signed-out users cannot', async () => {
    await seedUser(t.env, ALICE);
    await switchBatch(dbAs(t.env, ALICE), ALICE, 'c1');
    await assertSucceeds(getDocs(collection(dbAs(t.env, ALICE), 'users/alice/consentChanges')));
    await assertFails(getDocs(collection(dbAs(t.env, BOB), 'users/alice/consentChanges')));
    await assertFails(getDocs(collection(dbSignedOut(t.env), 'users/alice/consentChanges')));
  });
});
