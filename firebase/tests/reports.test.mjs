// reports/{id}, feedback/{id} and counters/{uid}_{day}: M9, BR-31–33.
// Text limits are UTF-16 units: '🐶' counts 2.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, increment, query, serverTimestamp, setDoc,
  Timestamp, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { ALICE, BOB, dbAs, dbSignedOut, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

// A client time that can never equal request.time (Timestamp.now() can land in
// the same millisecond on the local emulator and pass by chance).
const CLIENT_TIME = Timestamp.fromMillis(Date.now() - 60_000);
const DOG = '🐶';

/** Same key as the Rules and lib/utils/manila_day.dart (UTC+8). */
function manilaDay(date = new Date()) {
  return new Date(date.getTime() + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function counterId(user, day = manilaDay()) {
  return `${user.uid}_${day}`;
}

function device(overrides = {}) {
  return { appVersion: '1.0.0 (1)', androidVersion: '14', model: 'Pixel 8', ...overrides };
}

function report(user, overrides = {}) {
  return {
    uid: user.uid,
    category: 'reminders',
    text: 'The 8:00 reminder did not ring.',
    device: device(),
    status: 'new',
    history: [],
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

function feedback(user, overrides = {}) {
  return {
    uid: user.uid,
    rating: 5,
    likes: ['reminders', 'vet_map'],
    text: 'Love it',
    canEmail: false,
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

/** The app's send batch: the doc + today's counter +1 (merge). */
function sendBatch(db, user, kind, id, data, { counter = counterId(user), bump = null } = {}) {
  const batch = writeBatch(db);
  batch.set(doc(db, `${kind === 'reports' ? 'reports' : 'feedback'}/${id}`), data);
  if (bump !== false) {
    batch.set(doc(db, `counters/${counter}`), bump ?? { [kind]: increment(1) }, { merge: true });
  }
  return batch.commit();
}

const sendReport = (db, user, id, data = report(user), opts = {}) =>
  sendBatch(db, user, 'reports', id, data, opts);
const sendFeedback = (db, user, id, data = feedback(user), opts = {}) =>
  sendBatch(db, user, 'feedback', id, data, opts);

async function seedCounter(user, data, day = manilaDay()) {
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `counters/${counterId(user, day)}`), data);
  });
}

async function seedReport(id, data) {
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `reports/${id}`), { ...data, createdAt: Timestamp.now() });
  });
}

describe('reports: create (Codex C1 shape, BR-33)', () => {
  it('the app batch (C1 shape + counter +1) is allowed; every category', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    let n = 0;
    for (const category of ['crash', 'reminders', 'wrong_data', 'clinic_info', 'login']) {
      await assertSucceeds(sendReport(db, ALICE, `r${n++}`, report(ALICE, { category })));
    }
    // 'other' needs a fresh day's room: 5 used, so check it on Bob.
    await seedUser(t.env, BOB);
    await assertSucceeds(sendReport(dbAs(t.env, BOB), BOB, 'rb', report(BOB, { category: 'other' })));
  });

  it('only the 6 categories', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    for (const category of ['wrong_info', '', 'severity_high', 'Crash', 3]) {
      await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { category })));
    }
  });

  it('no ref, screenshotPath, severity or other extra keys; no missing keys', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { ref: 'FK-0001' })));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { screenshotPath: 'a.png' })));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { severity: 'high' })));
    for (const key of ['uid', 'category', 'text', 'device', 'status', 'history', 'createdAt']) {
      const data = report(ALICE);
      delete data[key];
      await assertFails(sendReport(db, ALICE, 'r1', data));
    }
  });

  it('status "new", empty history, server createdAt', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { status: 'fixed' })));
    await assertFails(
      sendReport(db, ALICE, 'r1', report(ALICE, { history: [{ status: 'new', at: Timestamp.now() }] })),
    );
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE, { createdAt: CLIENT_TIME })));
  });

  it('own uid only; signed out and no user doc are denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(sendReport(dbAs(t.env, ALICE), ALICE, 'r1', report(BOB)));
    await assertFails(sendReport(dbSignedOut(t.env), ALICE, 'r1', report(ALICE)));
    // Bob has no user doc (and so no consent, BR-02).
    await assertFails(sendReport(dbAs(t.env, BOB), BOB, 'r1', report(BOB)));
  });

  it('text: 1..1000 UTF-16 units, not only spaces (emoji count 2)', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendReport(db, ALICE, 'r0', report(ALICE, { text: '' })));
    await assertFails(sendReport(db, ALICE, 'r0', report(ALICE, { text: '   ' })));
    await assertSucceeds(sendReport(db, ALICE, 'r1', report(ALICE, { text: 'a'.repeat(1000) })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { text: 'a'.repeat(1001) })));
    await assertSucceeds(sendReport(db, ALICE, 'r3', report(ALICE, { text: DOG.repeat(500) })));
    await assertFails(sendReport(db, ALICE, 'r4', report(ALICE, { text: DOG.repeat(500) + 'a' })));
  });

  it('device: exactly appVersion, androidVersion, model; 20/20/60 units', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(
      sendReport(db, ALICE, 'r1', report(ALICE, {
        device: device({ appVersion: 'a'.repeat(20), androidVersion: 'b'.repeat(20), model: DOG.repeat(30) }),
      })),
    );
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: device({ appVersion: 'a'.repeat(21) }) })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: device({ androidVersion: 'b'.repeat(21) }) })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: device({ model: DOG.repeat(30) + 'x' }) })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: device({ model: '' }) })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: device({ serial: 'X1' }) })));
    const noModel = device();
    delete noModel.model;
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: noModel })));
    await assertFails(sendReport(db, ALICE, 'r2', report(ALICE, { device: 'Pixel 8' })));
  });
});

describe('reports: daily limit (BR-32) via counters/{uid}_{day}', () => {
  it('5 a day; the 6th is denied', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    for (let i = 1; i <= 5; i++) {
      await assertSucceeds(sendReport(db, ALICE, `r${i}`));
    }
    await assertFails(sendReport(db, ALICE, 'r6'));
  });

  it('a report without the counter bump, or +2, is denied', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE), { bump: false }));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE), { bump: { reports: increment(2) } }));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE), { bump: { feedback: increment(1) } }));
  });

  it("only today's Manila day counter counts", async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    const yesterday = manilaDay(new Date(Date.now() - 24 * 3600 * 1000));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE), { counter: counterId(ALICE, yesterday) }));
    await assertFails(sendReport(db, ALICE, 'r1', report(ALICE), { counter: counterId(BOB) }));
  });

  it('yesterday at 5 does not block today', async () => {
    await seedUser(t.env, ALICE);
    await seedCounter(ALICE, { reports: 5 }, manilaDay(new Date(Date.now() - 24 * 3600 * 1000)));
    await assertSucceeds(sendReport(dbAs(t.env, ALICE), ALICE, 'r1'));
  });
});

describe('reports: read own only, no update or delete', () => {
  it('reads and lists own; not others; signed out cannot', async () => {
    await seedReport('ra', report(ALICE));
    await seedReport('rb', report(BOB));
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(getDoc(doc(db, 'reports/ra')));
    await assertFails(getDoc(doc(db, 'reports/rb')));
    await assertSucceeds(getDocs(query(collection(db, 'reports'), where('uid', '==', ALICE.uid))));
    await assertFails(getDocs(collection(db, 'reports')));
    await assertFails(getDoc(doc(dbSignedOut(t.env), 'reports/ra')));
  });

  it('the owner cannot update or delete (status, ref, history are admin only)', async () => {
    await seedReport('ra', report(ALICE));
    const db = dbAs(t.env, ALICE);
    await assertFails(updateDoc(doc(db, 'reports/ra'), { status: 'fixed' }));
    await assertFails(updateDoc(doc(db, 'reports/ra'), { ref: 'FK-0001' }));
    await assertFails(updateDoc(doc(db, 'reports/ra'), { text: 'edited' }));
    await assertFails(deleteDoc(doc(db, 'reports/ra')));
  });
});

describe('feedback: create only (BR-32)', () => {
  it('the app batch is allowed; empty text and no likes are fine', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(sendFeedback(db, ALICE, 'f1'));
    await assertSucceeds(sendFeedback(db, ALICE, 'f2', feedback(ALICE, { text: '', likes: [], rating: 1 })));
    await assertSucceeds(
      sendFeedback(db, ALICE, 'f3', feedback(ALICE, {
        likes: ['reminders', 'vet_map', 'buddies', 'share_pdf', 'clean_design'],
        canEmail: true,
      })),
    );
  });

  it('rating is an int 1–5', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    for (const rating of [0, 6, 4.5, '5', null]) {
      await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { rating })));
    }
  });

  it('likes: only the 5 chips, each once', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { likes: ['dark_mode'] })));
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { likes: ['reminders', 'reminders'] })));
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { likes: 'reminders' })));
    await assertFails(
      sendFeedback(db, ALICE, 'f1', feedback(ALICE, {
        likes: ['reminders', 'vet_map', 'buddies', 'share_pdf', 'clean_design', 'reminders'],
      })),
    );
  });

  it('text: 0..500 UTF-16 units (emoji count 2)', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { text: 'a'.repeat(500) })));
    await assertFails(sendFeedback(db, ALICE, 'f2', feedback(ALICE, { text: 'a'.repeat(501) })));
    await assertSucceeds(sendFeedback(db, ALICE, 'f3', feedback(ALICE, { text: DOG.repeat(250) })));
    await assertFails(sendFeedback(db, ALICE, 'f4', feedback(ALICE, { text: DOG.repeat(250) + 'a' })));
  });

  it('exact keys, own uid, server createdAt, canEmail bool, needs a user doc', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { email: 'a@b.c' })));
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(BOB)));
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { createdAt: CLIENT_TIME })));
    await assertFails(sendFeedback(db, ALICE, 'f1', feedback(ALICE, { canEmail: 'yes' })));
    for (const key of ['uid', 'rating', 'likes', 'text', 'canEmail', 'createdAt']) {
      const data = feedback(ALICE);
      delete data[key];
      await assertFails(sendFeedback(db, ALICE, 'f1', data));
    }
    await assertFails(sendFeedback(dbAs(t.env, BOB), BOB, 'f1', feedback(BOB)));
    await assertFails(sendFeedback(dbSignedOut(t.env), ALICE, 'f1', feedback(ALICE)));
  });

  it('5 a day; the 6th is denied; reports have their own 5', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    for (let i = 1; i <= 5; i++) {
      await assertSucceeds(sendFeedback(db, ALICE, `f${i}`));
    }
    await assertFails(sendFeedback(db, ALICE, 'f6'));
    await assertSucceeds(sendReport(db, ALICE, 'r1'));
  });

  it('a feedback without the counter bump is denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(sendFeedback(dbAs(t.env, ALICE), ALICE, 'f1', feedback(ALICE), { bump: false }));
  });

  it('nobody reads, updates or deletes feedback', async () => {
    await t.env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'feedback/f1'), { ...feedback(ALICE), createdAt: Timestamp.now() });
    });
    const db = dbAs(t.env, ALICE);
    await assertFails(getDoc(doc(db, 'feedback/f1')));
    await assertFails(updateDoc(doc(db, 'feedback/f1'), { rating: 1 }));
    await assertFails(deleteDoc(doc(db, 'feedback/f1')));
  });
});

describe('counters/{uid}_{day} on their own', () => {
  it('owner reads own counters; not others', async () => {
    await seedCounter(ALICE, { reports: 2 });
    await seedCounter(BOB, { reports: 1 });
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), `counters/${counterId(ALICE)}`)));
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), `counters/${counterId(BOB)}`)));
    await assertFails(getDoc(doc(dbSignedOut(t.env), `counters/${counterId(ALICE)}`)));
  });

  it('+1 on one field only, today only, up to 5; no set back, no delete', async () => {
    const db = dbAs(t.env, ALICE);
    const ref = doc(db, `counters/${counterId(ALICE)}`);
    await assertFails(setDoc(ref, { reports: 2 }));
    await assertFails(setDoc(ref, { reports: 1, feedback: 1 }));
    await assertFails(setDoc(ref, { exports: 1 }));
    await assertSucceeds(setDoc(ref, { reports: 1 }));
    await assertFails(updateDoc(ref, { reports: 0 }));
    await assertFails(updateDoc(ref, { reports: 3 }));
    await assertSucceeds(updateDoc(ref, { feedback: 1 }));
    await assertFails(deleteDoc(ref));
    await seedCounter(ALICE, { reports: 5, feedback: 5 });
    await assertFails(updateDoc(ref, { reports: 6 }));
    await assertFails(updateDoc(ref, { feedback: 6 }));
    const old = doc(db, `counters/${counterId(ALICE, '2020-01-01')}`);
    await assertFails(setDoc(old, { reports: 1 }));
  });

  // Pin (A1 F6, accepted): a bump isn't tied to a report or feedback doc
  // (random ids, and exports write no doc), so an owner can fill their own
  // counter. That only blocks themselves; other users are unaffected (C13
  // covers writing someone else's counter). See the comment in the Rules.
  it('owner can fill their own counter with no report: only they are blocked', async () => {
    await seedUser(t.env, ALICE);
    await seedUser(t.env, BOB);
    const alice = dbAs(t.env, ALICE);
    const ref = doc(alice, `counters/${counterId(ALICE)}`);
    await assertSucceeds(setDoc(ref, { reports: 1 }));
    for (let n = 2; n <= 5; n++) {
      await assertSucceeds(updateDoc(ref, { reports: n }));
    }
    await assertFails(sendReport(alice, ALICE, 'a6'));
    await assertSucceeds(sendReport(dbAs(t.env, BOB), BOB, 'b1'));
  });
});
