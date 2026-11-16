// users/{uid}/consents/{version}: append-only (BR-02, BR-34, 12.1).
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, Timestamp, updateDoc } from 'firebase/firestore';
import { ALICE, BOB, POLICY, consentData, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();
const path = `users/alice/consents/${POLICY}`;

describe('consents: create', () => {
  it('owner can create a valid consent', async () => {
    await assertSucceeds(setDoc(doc(dbAs(t.env, ALICE), path), consentData()));
  });

  it('denies terms = false', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData({ terms: false })));
  });

  it('denies missing dataProcessing', async () => {
    const { dataProcessing, ...rest } = consentData();
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), rest));
  });

  it('denies dataProcessing = false', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData({ dataProcessing: false })));
  });

  it('denies an extra field (analytics, removed 2026-10-27)', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData({ analytics: true })));
  });

  it('denies crash that is not a bool', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData({ crash: 'no' })));
  });

  it('denies an acceptedAt that is not the server time', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData({
      acceptedAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00Z')),
    })));
  });

  it('denies a version id with a bad character', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice/consents/v1 0!'), consentData()));
  });

  it('denies a version id over 40 characters', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), `users/alice/consents/${'v'.repeat(41)}`), consentData()));
  });

  it("user B cannot create a consent under user A", async () => {
    await assertFails(setDoc(doc(dbAs(t.env, BOB), path), consentData()));
  });

  it('signed-out user cannot create a consent', async () => {
    await assertFails(setDoc(doc(dbSignedOut(t.env), path), consentData()));
  });
});

describe('consents: read', () => {
  it('owner can read own consent', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), path)));
  });

  it("user B cannot read user A's consent", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(getDoc(doc(dbAs(t.env, BOB), path)));
  });

  it('signed-out user cannot read a consent', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(getDoc(doc(dbSignedOut(t.env), path)));
  });
});

describe('consents: append-only', () => {
  it('owner cannot update a consent', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), path), { tips: false }));
  });

  it('owner cannot overwrite a consent with set()', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), consentData()));
  });

  it('owner cannot delete a consent', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(deleteDoc(doc(dbAs(t.env, ALICE), path)));
  });
});
