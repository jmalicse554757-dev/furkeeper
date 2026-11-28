// M10 users/{uid} changes: phone + city (MP 11), delete request (BR-36,
// 15.4 #4 re-login) and email sync after verifyBeforeUpdateEmail.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteField, doc, serverTimestamp, Timestamp, updateDoc, writeBatch } from 'firebase/firestore';
import {
  ALICE, BOB, POLICY, RECENT, STALE, consentData, dbAs, seedUser, signedInAgo, userData, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();
const DOG = '🐶';

function aliceDoc(claims = {}) {
  return doc(dbAs(t.env, ALICE, claims), 'users/alice');
}

describe('users: phone (Edit profile 30, BR-25)', () => {
  for (const ok of ['0917 123 4521', '+63 917-123-4521', '(082) 123-4567', '0'.repeat(20)]) {
    it(`allows "${ok}"`, async () => {
      await seedUser(t.env, ALICE);
      await assertSucceeds(updateDoc(aliceDoc(), { phone: ok }));
    });
  }

  it('denies 21 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { phone: '0'.repeat(21) }));
  });

  it('denies letters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { phone: '0917 CALL ME' }));
  });

  it('denies an emoji (the emoji case)', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { phone: `0917${DOG}` }));
  });

  it('denies an empty phone', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { phone: '' }));
  });

  it('denies a phone that is not a string', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { phone: 9171234521 }));
  });

  it('allows removing the phone', async () => {
    await seedUser(t.env, ALICE);
    await updateDoc(aliceDoc(), { phone: '0917 123 4521' });
    await assertSucceeds(updateDoc(aliceDoc(), { phone: deleteField() }));
  });
});

describe('users: city (Edit profile 30)', () => {
  it('allows a place name', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(aliceDoc(), { city: 'Davao City' }));
  });

  it('allows 60 UTF-16 units, denies 61', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(aliceDoc(), { city: 'a'.repeat(60) }));
    await assertFails(updateDoc(aliceDoc(), { city: 'a'.repeat(61) }));
  });

  it('allows 30 emoji (60 units), denies 31 (62 units)', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(aliceDoc(), { city: DOG.repeat(30) }));
    await assertFails(updateDoc(aliceDoc(), { city: DOG.repeat(31) }));
  });

  it('denies an empty city', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(), { city: '' }));
  });

  it('allows removing the city', async () => {
    await seedUser(t.env, ALICE);
    await updateDoc(aliceDoc(), { city: 'Davao City' });
    await assertSucceeds(updateDoc(aliceDoc(), { city: deleteField() }));
  });

  it('allows name, phone and city in one profile save', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(
      updateDoc(aliceDoc(), { name: 'Alice M.', phone: '0917 123 4521', city: 'Davao City' }),
    );
  });

  it("user B cannot set user A's phone or city", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), 'users/alice'), { city: 'Davao City' }));
  });
});

describe('users: delete request (BR-36)', () => {
  it('allows setting deletionRequestedAt to the server time after a recent sign-in', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(aliceDoc(RECENT), { deletionRequestedAt: serverTimestamp() }));
  });

  it('allows it right at the edge of the 5-minute window', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(
      updateDoc(aliceDoc(signedInAgo(290)), { deletionRequestedAt: serverTimestamp() }),
    );
  });

  it('denies it when the last sign-in was more than 5 minutes ago', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(STALE), { deletionRequestedAt: serverTimestamp() }));
  });

  it('denies it with no auth_time in the token', async () => {
    await seedUser(t.env, ALICE);
    // The mock token's default auth_time is 0 (1970).
    await assertFails(updateDoc(aliceDoc(), { deletionRequestedAt: serverTimestamp() }));
  });

  it('denies any time other than the server time', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      updateDoc(aliceDoc(RECENT), {
        deletionRequestedAt: Timestamp.fromDate(new Date('2026-10-01T00:00:00Z')),
      }),
    );
  });

  it('denies a value that is not a timestamp', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(aliceDoc(RECENT), { deletionRequestedAt: true }));
  });

  it('denies mixing it with a name or settings change', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      updateDoc(aliceDoc(RECENT), { deletionRequestedAt: serverTimestamp(), name: 'Bye' }),
    );
    await assertFails(
      updateDoc(aliceDoc(RECENT), {
        deletionRequestedAt: serverTimestamp(),
        'settings.tips': false,
      }),
    );
  });

  it('allows clearing it (sign-in during the grace period), no re-login needed', async () => {
    await seedUser(t.env, ALICE);
    await updateDoc(aliceDoc(RECENT), { deletionRequestedAt: serverTimestamp() });
    await assertSucceeds(updateDoc(aliceDoc(STALE), { deletionRequestedAt: deleteField() }));
  });

  it("user B cannot request or cancel user A's deletion", async () => {
    await seedUser(t.env, ALICE);
    const bobsView = doc(dbAs(t.env, BOB, RECENT), 'users/alice');
    await assertFails(updateDoc(bobsView, { deletionRequestedAt: serverTimestamp() }));
    await updateDoc(aliceDoc(RECENT), { deletionRequestedAt: serverTimestamp() });
    await assertFails(updateDoc(bobsView, { deletionRequestedAt: deleteField() }));
  });

  it('denies a delete request at sign-up', async () => {
    const db = dbAs(t.env, ALICE, RECENT);
    const batch = writeBatch(db);
    batch.set(doc(db, `users/alice/consents/${POLICY}`), consentData());
    batch.set(
      doc(db, 'users/alice'),
      userData(ALICE, { deletionRequestedAt: serverTimestamp() }),
    );
    await assertFails(batch.commit());
  });
});

describe('users: email update (after verifyBeforeUpdateEmail)', () => {
  const NEW_EMAIL = 'alice.new@example.com';

  it("allows copying the sign-in token's new email", async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(updateDoc(aliceDoc({ email: NEW_EMAIL }), { email: NEW_EMAIL }));
  });

  it('denies an email that is not the one in the token', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      updateDoc(aliceDoc({ email: NEW_EMAIL }), { email: 'someone.else@example.com' }),
    );
  });

  it('denies mixing the email update with a name change', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      updateDoc(aliceDoc({ email: NEW_EMAIL }), { email: NEW_EMAIL, name: 'Alice New' }),
    );
  });

  it("user B cannot change user A's email, even to B's own token email", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), 'users/alice'), { email: BOB.email }));
  });
});
