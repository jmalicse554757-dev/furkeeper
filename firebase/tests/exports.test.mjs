// counters/{uid}_{day}.exports: Download my data (Privacy and your data 28).
// BR-35 once a day, BR-04 verified email, 15.4 #4 sign-in in the last 5 minutes.
// The file itself is built on the phone; only this counter is written.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, increment, setDoc, updateDoc } from 'firebase/firestore';
import { ALICE, BOB, RECENT, STALE, dbAs, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

/** Same key as the Rules and lib/utils/manila_day.dart (UTC+8). */
function manilaDay(date = new Date()) {
  return new Date(date.getTime() + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function counterRef(db, user, day = manilaDay()) {
  return doc(db, `counters/${user.uid}_${day}`);
}

/** The app's write: today's counter, exports +1 (merge). */
function bumpExports(db, user, day) {
  return setDoc(counterRef(db, user, day), { exports: increment(1) }, { merge: true });
}

async function seedCounter(user, data) {
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(counterRef(ctx.firestore(), user), data);
  });
}

describe('exports: once a day (BR-35)', () => {
  it('the first export today is allowed (verified email + recent sign-in)', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(bumpExports(dbAs(t.env, ALICE, RECENT), ALICE));
  });

  it('a second export the same day is denied', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE, RECENT);
    await bumpExports(db, ALICE);
    await assertFails(bumpExports(db, ALICE));
  });

  it('allowed on a day that already has reports or feedback', async () => {
    await seedUser(t.env, ALICE);
    await seedCounter(ALICE, { reports: 3, feedback: 1 });
    await assertSucceeds(bumpExports(dbAs(t.env, ALICE, RECENT), ALICE));
  });

  it('exports can only be 1: not set to 2, not mixed with another field', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE, RECENT);
    await assertFails(setDoc(counterRef(db, ALICE), { exports: 2 }));
    await assertFails(setDoc(counterRef(db, ALICE), { exports: 1, reports: 1 }));
    await seedCounter(ALICE, { reports: 1 });
    await assertFails(updateDoc(counterRef(db, ALICE), { exports: 1, reports: 2 }));
  });

  it("only today's Manila day; not another user's counter", async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE, RECENT);
    const yesterday = manilaDay(new Date(Date.now() - 24 * 3600 * 1000));
    await assertFails(bumpExports(db, ALICE, yesterday));
    await assertFails(setDoc(counterRef(db, BOB), { exports: 1 }));
  });
});

describe('exports: verified email and re-login (BR-04, 15.4 #4)', () => {
  it('denied when the email is not verified', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      bumpExports(dbAs(t.env, ALICE, { ...RECENT, email_verified: false }), ALICE),
    );
  });

  it('denied when the last sign-in was more than 5 minutes ago', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(bumpExports(dbAs(t.env, ALICE, STALE), ALICE));
  });

  it('denied before the user doc exists (BR-02)', async () => {
    await assertFails(bumpExports(dbAs(t.env, ALICE, RECENT), ALICE));
  });

  it('reports and feedback counters still need no re-login', async () => {
    await seedUser(t.env, ALICE);
    await seedCounter(ALICE, { exports: 1 });
    // The re-login check is only for exports: a reports +1 on the same day's
    // counter needs none (a bump on its own only uses up the user's quota).
    await assertSucceeds(
      updateDoc(counterRef(dbAs(t.env, ALICE, STALE), ALICE), { reports: increment(1) }),
    );
  });
});
