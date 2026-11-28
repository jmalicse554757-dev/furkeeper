// Deny by default (15.5): paths not opened yet stay closed.
import { describe, it } from 'node:test';
import { assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';
import { ALICE, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

// Pets and records are opened in M3: see pets.test.mjs and records.test.mjs.
describe('other paths: denied for now', () => {
  it('owner cannot write an unknown subcollection', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice/anything/x'), { a: 1 }));
  });

  it('signed-in user cannot read or write a random top-level path', async () => {
    const db = dbAs(t.env, ALICE);
    await assertFails(getDoc(doc(db, 'random/x')));
    await assertFails(setDoc(doc(db, 'random/x'), { a: 1 }));
  });

  // reports, feedback and counters opened in M9: see reports.test.mjs.
  it('adminLog stays closed to the app (Admin SDK only)', async () => {
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), 'adminLog/x')));
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'adminLog/x'), { a: 1 }));
  });

  it('signed-out user cannot read or write a random top-level path', async () => {
    const db = dbSignedOut(t.env);
    await assertFails(getDoc(doc(db, 'random/x')));
    await assertFails(setDoc(doc(db, 'random/x'), { a: 1 }));
  });
});
