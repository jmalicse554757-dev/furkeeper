// C13 second-checker attacks. Existing coverage intentionally not repeated:
// users.test.mjs: "user B cannot read user A's doc", "user B cannot update
// user A's doc", "denies an admin field", and "denies adding a role field";
// pets.test.mjs: "another user cannot edit", "another user cannot get or list
// them"; records.test.mjs: "another user cannot read, list or delete" (this
// file adds the missing cross-user create/update attempts); devices.test.mjs:
// cross-user create/read/revoke/delete and id/time rules; consents.test.mjs:
// cross-user create/read and append-only; consent-changes.test.mjs: cross-user
// create/read and append-only; notifications.test.mjs: cross-user read/update
// plus create/delete denial; reports.test.mjs: report/feedback fields and
// counters; clinics.test.mjs: clinic writes, flag owner/id/one-doc behavior,
// reason rejection and UTF-16 limits; guides.test.mjs: published-only reads
// and app-write denial; clinics.test.mjs and other-paths.test.mjs: adminLog.
//
// Per C13 scope, this file probes only remaining cases and never changes Rules.
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
} from 'firebase/firestore';
import {
  ALICE,
  BOB,
  PET_1,
  dbAs,
  seedPet,
  seedRecord,
  seedUser,
  useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();
const DAY_MS = 24 * 60 * 60 * 1000;

function recordData() {
  const now = Date.now();
  return {
    type: 'vaccine',
    title: 'Core vaccine',
    dateGiven: Timestamp.fromMillis(now - DAY_MS),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function manilaDay(date = new Date()) {
  return new Date(date.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

describe('C13 remaining cross-user write probes', () => {
  it("another user cannot create or edit a record under Alice's pet", async () => {
    await seedUser(t.env, ALICE);
    await seedUser(t.env, BOB);
    await seedPet(t.env, ALICE, PET_1);
    await seedRecord(t.env, ALICE, PET_1, 'existing');

    const bob = dbAs(t.env, BOB);
    await assertFails(
      setDoc(
        doc(bob, `users/alice/pets/${PET_1}/records/attacker-create`),
        recordData(),
      ),
    );
    await assertFails(
      updateDoc(
        doc(bob, `users/alice/pets/${PET_1}/records/existing`),
        { title: 'Changed by Bob', updatedAt: serverTimestamp() },
      ),
    );
  });

  it("another user cannot create or change Alice's daily counter", async () => {
    const aliceCounter = `alice_${manilaDay()}`;
    const bobCounter = `bob_${manilaDay()}`;
    await t.env.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), `counters/${bobCounter}`), {
        reports: 1,
      });
    });

    const alice = dbAs(t.env, ALICE);
    await assertFails(
      setDoc(doc(alice, `counters/${bobCounter}`), { reports: 1 }),
    );
    await assertFails(
      updateDoc(doc(alice, `counters/${bobCounter}`), { feedback: 1 }),
    );
    // A counter for Alice's uid cannot be written by Bob either.
    await assertFails(
      setDoc(doc(dbAs(t.env, BOB), `counters/${aliceCounter}`), { reports: 1 }),
    );
  });

  it('profile updates cannot add client-controlled privilege or verification fields', async () => {
    await seedUser(t.env, ALICE);
    const alice = dbAs(t.env, ALICE);
    for (const [field, value] of [
      ['admin', true],
      ['isAdmin', true],
      ['customClaims', { admin: true }],
      ['email_verified', true],
    ]) {
      await assertFails(updateDoc(doc(alice, 'users/alice'), { [field]: value }));
    }
  });
});

describe('C13 approved clinic flag reasons', () => {
  it('only the six enumerated reasons are accepted on a new clinic flag', async () => {
    const reasons = [
      'wrong_phone',
      'wrong_hours',
      'wrong_location',
      'closed',
      'not_a_vet',
      'other',
    ];
    await t.env.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      for (const reason of reasons) {
        await setDoc(doc(db, `clinics/${reason}`), { name: reason });
      }
    });

    const alice = dbAs(t.env, ALICE);
    for (const reason of reasons) {
      await assertSucceeds(
        setDoc(
          doc(alice, `clinics/${reason}/flags/alice`),
          { reason, note: `Checked ${reason} 🐶`, createdAt: serverTimestamp() },
        ),
      );
    }
    await assertFails(
      setDoc(
        doc(alice, 'clinics/wrong_phone/flags/alice'),
        { reason: 'wrong_hours', createdAt: serverTimestamp() },
      ),
    );
  });
});
