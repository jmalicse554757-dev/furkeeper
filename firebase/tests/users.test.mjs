// users/{uid}: BR-02, BR-05, BR-36, BR-37, Master Plan 15.5.
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  deleteDoc, deleteField, doc, getDoc, setDoc, Timestamp, updateDoc, writeBatch,
} from 'firebase/firestore';
import {
  ALICE, BOB, POLICY, consentData, dbAs, dbSignedOut, seedUser, settingsData, useTestEnv, userData,
} from './helpers.mjs';

const t = useTestEnv();

/** Sign-up batch: consent + user doc together (BR-02). */
function signUpBatch(db, user, userOverrides = {}, version = POLICY) {
  const batch = writeBatch(db);
  batch.set(doc(db, `users/${user.uid}/consents/${version}`), consentData());
  batch.set(doc(db, `users/${user.uid}`), userData(user, userOverrides));
  return batch.commit();
}

describe('users: signed out', () => {
  it('cannot read a user doc', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(getDoc(doc(dbSignedOut(t.env), 'users/alice')));
  });

  it('cannot create a user doc', async () => {
    await assertFails(signUpBatch(dbSignedOut(t.env), ALICE));
  });
});

describe('users: create (BR-02)', () => {
  it('allows user doc + consent in the same batch', async () => {
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE), ALICE));
  });

  // Pin (A1 F4): email sign-up writes this batch BEFORE the verification
  // email is sent, so create must not need email_verified. BR-04 gates only
  // PDF sharing and Download my data (see exports.test.mjs).
  it('allows an unverified email account to create its user doc (BR-04 is PDF + export only)', async () => {
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE, { email_verified: false }), ALICE));
  });

  it('allows a user doc without settings', async () => {
    const db = dbAs(t.env, ALICE);
    const batch = writeBatch(db);
    batch.set(doc(db, `users/alice/consents/${POLICY}`), consentData());
    const { settings, ...noSettings } = userData(ALICE);
    batch.set(doc(db, 'users/alice'), noSettings);
    await assertSucceeds(batch.commit());
  });

  it('denies a user doc with no consent', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), 'users/alice'), userData(ALICE)));
  });

  it('denies when the consent is for a different policy version', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {}, 'v0.9'));
  });

  it("denies creating another user's doc", async () => {
    await assertFails(signUpBatch(dbAs(t.env, BOB), ALICE));
  });

  it('denies a role field', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { role: 'admin' }));
  });

  it('denies petCount or lastPetId at sign-up (a new user has no pets, BR-07)', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { petCount: 0 }));
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { petCount: 20 }));
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { lastPetId: 'Pet1aaaaaaaaaaaaaaaa' }));
  });

  it('denies an admin field', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { admin: true }));
  });

  it('denies a verified field', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { verified: true }));
  });

  it('denies an email that is not the sign-in email', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { email: 'someone@example.com' }));
  });

  it('denies a name over 50 characters', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { name: 'a'.repeat(51) }));
  });

  it('allows a name of exactly 50 characters', async () => {
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE), ALICE, { name: 'a'.repeat(50) }));
  });

  // Rules size() counts UTF-16 code units (probe 2026-11-13): 'é' = 1,
  // '🐶' = 2. The app cuts names the same way (utils/text_limits.dart).
  it('allows 25 emoji (50 UTF-16 units)', async () => {
    const name = '🐶'.repeat(25);
    assert.equal(name.length, 50); // JS length = UTF-16 units
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE), ALICE, { name }));
  });

  it('denies 26 emoji (52 UTF-16 units)', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { name: '🐶'.repeat(26) }));
  });

  it('allows 50 accented letters (1 unit each)', async () => {
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE), ALICE, { name: 'é'.repeat(50) }));
  });

  it('denies an empty name', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { name: '' }));
  });

  it('denies a createdAt that is not the server time', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      createdAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00Z')),
    }));
  });

  it('denies a missing policyVersion', async () => {
    const db = dbAs(t.env, ALICE);
    const { policyVersion, ...rest } = userData(ALICE);
    await assertFails(setDoc(doc(db, 'users/alice'), rest));
  });
});

describe('users: settings validation', () => {
  it('denies an extra settings key', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      settings: settingsData({ analytics: true }),
    }));
  });

  it('denies a bad time format', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      settings: settingsData({ remindAt: '25:00' }),
    }));
  });

  it('denies an unknown buddy', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      settings: settingsData({ buddy: 'dragon' }),
    }));
  });

  it('allows buddy "none" (BR-27)', async () => {
    await assertSucceeds(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      settings: settingsData({ buddy: 'none' }),
    }));
  });

  it('denies tips that is not a bool', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, {
      settings: settingsData({ tips: 'yes' }),
    }));
  });

  it('denies settings that is not a map', async () => {
    await assertFails(signUpBatch(dbAs(t.env, ALICE), ALICE, { settings: 'mochi' }));
  });
});

describe('users: read (BR-37)', () => {
  it('owner can read own doc', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), 'users/alice')));
  });

  it("user B cannot read user A's doc", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(getDoc(doc(dbAs(t.env, BOB), 'users/alice')));
  });
});

describe('users: update', () => {
  it('owner can change name', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { name: 'Alicia' }));
  });

  it('owner can change settings', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), {
      'settings.buddy': 'none',
      'settings.remindAt': '09:30',
    }));
  });

  it('denies a bad settings value on update', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { 'settings.crash': 'no' }));
  });

  it('denies changing email', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { email: 'new@example.com' }));
  });

  it('denies changing createdAt', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { createdAt: Timestamp.now() }));
  });

  it('denies adding a role field', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { role: 'admin' }));
  });

  it('denies removing name', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { name: deleteField() }));
  });

  it('denies a name over 50 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { name: 'a'.repeat(51) }));
  });

  it("user B cannot update user A's doc", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), 'users/alice'), { name: 'Hacked' }));
  });
});

describe('users: new policy version (BR-05)', () => {
  it('denies a new policyVersion without its consent', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { policyVersion: 'v2.0' }));
  });

  it('allows a new policyVersion with its consent in the same batch', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    const batch = writeBatch(db);
    batch.set(doc(db, 'users/alice/consents/v2.0'), consentData());
    batch.update(doc(db, 'users/alice'), { policyVersion: 'v2.0' });
    await assertSucceeds(batch.commit());
  });
});

describe('users: delete (BR-36)', () => {
  it('owner cannot delete own doc', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(deleteDoc(doc(dbAs(t.env, ALICE), 'users/alice')));
  });

  it('even an admin cannot delete from the client', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(deleteDoc(doc(dbAs(t.env, BOB, { admin: true }), 'users/alice')));
  });
});
