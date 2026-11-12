// Deny by default (15.5): paths not opened yet stay closed.
import { describe, it } from 'node:test';
import { assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';
import { ALICE, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

describe('other paths: denied for now', () => {
  it('owner cannot read users/{uid}/pets yet', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), 'users/alice/pets/p1')));
  });

  it('owner cannot write users/{uid}/pets yet', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice/pets/p1'), { name: 'Kaido' }));
  });

  it('owner cannot write an unknown subcollection', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice/anything/x'), { a: 1 }));
  });

  it('signed-in user cannot read or write a random top-level path', async () => {
    const db = dbAs(t.env, ALICE);
    await assertFails(getDoc(doc(db, 'random/x')));
    await assertFails(setDoc(doc(db, 'random/x'), { a: 1 }));
  });

  it('clinics stay closed until M6', async () => {
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), 'clinics/c1')));
  });

  it('signed-out user cannot read or write a random top-level path', async () => {
    const db = dbSignedOut(t.env);
    await assertFails(getDoc(doc(db, 'random/x')));
    await assertFails(setDoc(doc(db, 'random/x'), { a: 1 }));
  });
});
