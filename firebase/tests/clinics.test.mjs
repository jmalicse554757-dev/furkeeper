// clinics/{id} and clinics/{id}/flags/{uid}: M6, BR-21, BR-24, BR-39.
// Note limits are UTF-16 units: '🐶' counts 2.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, GeoPoint, serverTimestamp, setDoc, Timestamp,
  updateDoc,
} from 'firebase/firestore';
import { ALICE, BOB, dbAs, dbSignedOut, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

// A client time that can never equal request.time (Timestamp.now() can land in
// the same millisecond on the local emulator and pass by chance).
const CLIENT_TIME = Timestamp.fromMillis(Date.now() - 60_000);
const CLINIC = 'clinics/c1';
const FLAG = `${CLINIC}/flags/alice`;
const DOG = '🐶';

function clinicData(overrides = {}) {
  return {
    name: 'Sample Animal Hospital',
    kind: 'vet',
    source: 'admin',
    geo: { geohash: 'wcrjx0zzz', point: new GeoPoint(7.07, 125.61) },
    open247: true,
    species: ['dog', 'cat'],
    verified: true,
    lastChecked: Timestamp.now(),
    updatedAt: Timestamp.now(),
    ...overrides,
  };
}

async function seedClinic() {
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), CLINIC), clinicData());
  });
}

function flag(overrides = {}) {
  return { reason: 'wrong_phone', createdAt: serverTimestamp(), ...overrides };
}

describe('clinics: read and write (BR-21, BR-39)', () => {
  it('signed-in users read and list; signed out cannot', async () => {
    await seedClinic();
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), CLINIC)));
    await assertSucceeds(getDocs(collection(dbAs(t.env, ALICE), 'clinics')));
    await assertFails(getDoc(doc(dbSignedOut(t.env), CLINIC)));
  });

  it('users never write clinics (create, update, delete)', async () => {
    await seedClinic();
    const db = dbAs(t.env, ALICE);
    await assertFails(setDoc(doc(db, 'clinics/c2'), clinicData()));
    await assertFails(updateDoc(doc(db, CLINIC), { verified: false }));
    await assertFails(updateDoc(doc(db, CLINIC), { flags: 1 }));
    await assertFails(deleteDoc(doc(db, CLINIC)));
  });

  it('the admin claim may write', async () => {
    const admin = dbAs(t.env, BOB, { admin: true });
    await assertSucceeds(setDoc(doc(admin, 'clinics/c2'), clinicData()));
  });
});

describe('clinics: report wrong info (BR-24)', () => {
  it('a user adds one flag (own uid as the id)', async () => {
    await seedClinic();
    await assertSucceeds(setDoc(doc(dbAs(t.env, ALICE), FLAG), flag()));
  });

  it('with a note: 200 units / 100 emoji ok; 201, 100 emoji + 1, "" denied', async () => {
    await seedClinic();
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(setDoc(doc(db, FLAG), flag({ note: 'n'.repeat(200) })));
    const bob = dbAs(t.env, BOB);
    await assertFails(setDoc(doc(bob, `${CLINIC}/flags/bob`), flag({ note: 'n'.repeat(201) })));
    await assertFails(setDoc(doc(bob, `${CLINIC}/flags/bob`), flag({ note: DOG.repeat(100) + 'x' })));
    await assertFails(setDoc(doc(bob, `${CLINIC}/flags/bob`), flag({ note: '' })));
    await assertSucceeds(setDoc(doc(bob, `${CLINIC}/flags/bob`), flag({ note: DOG.repeat(100) })));
  });

  it("not someone else's id, unknown reason, extra key, client time", async () => {
    await seedClinic();
    const db = dbAs(t.env, ALICE);
    await assertFails(setDoc(doc(db, `${CLINIC}/flags/bob`), flag()));
    await assertFails(setDoc(doc(db, FLAG), flag({ reason: 'rude_staff' })));
    await assertFails(setDoc(doc(db, FLAG), flag({ uid: 'alice' })));
    await assertFails(setDoc(doc(db, FLAG), flag({ createdAt: CLIENT_TIME })));
  });

  it('no flag on a clinic that does not exist; signed out denied', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'clinics/nope/flags/alice'), flag()));
    await seedClinic();
    await assertFails(setDoc(doc(dbSignedOut(t.env), FLAG), flag()));
  });

  it('a flag cannot be changed or removed; only its owner reads it', async () => {
    await seedClinic();
    const db = dbAs(t.env, ALICE);
    await setDoc(doc(db, FLAG), flag());
    await assertFails(updateDoc(doc(db, FLAG), { reason: 'closed' }));
    await assertFails(deleteDoc(doc(db, FLAG)));
    await assertSucceeds(getDoc(doc(db, FLAG)));
    await assertFails(getDoc(doc(dbAs(t.env, BOB), FLAG)));
    await assertFails(getDocs(collection(dbAs(t.env, BOB), `${CLINIC}/flags`)));
  });

  it('adminLog stays closed to users', async () => {
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), 'adminLog/x')));
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'adminLog/x'), { a: 1 }));
  });
});
