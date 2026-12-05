// C13 target-by-target Rules probes. These focus on the current second-checker
// request. Existing suite coverage: users.test.mjs (user create/update/read,
// privilege fields); pets.test.mjs (pet read/write); records.test.mjs (record
// validation/read/delete); consents.test.mjs (consent create-only); devices.test.mjs
// (BR-06 and ids); reports.test.mjs (report/feedback fields, counters, daily
// limits); clinics.test.mjs (flags and clinic writes); notifications.test.mjs;
// guides.test.mjs; other-paths.test.mjs (adminLog and catch-all). Cases below
// exercise these specified attack combinations together under C13.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  GeoPoint,
  increment,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import {
  ALICE,
  BOB,
  PET_1,
  POLICY,
  RECENT,
  dbAs,
  deviceData,
  seedDevice,
  seedPet,
  seedRecord,
  seedUser,
  useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();
const DEVICE_ID = 'Dev1aaaaaaaaaaaaaaaa';

function manilaDay(date = new Date()) {
  return new Date(date.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

function report(user, overrides = {}) {
  return {
    uid: user.uid,
    category: 'reminders',
    text: 'Reminder did not ring.',
    device: { appVersion: '1.0.0', androidVersion: '14', model: 'Pixel 8' },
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
    likes: ['reminders'],
    text: 'Helpful app',
    canEmail: false,
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

function dailyBatch(db, user, collectionName, id, data, counterValue = 1) {
  const batch = writeBatch(db);
  batch.set(doc(db, `${collectionName}/${id}`), data);
  batch.set(
    doc(db, `counters/${user.uid}_${manilaDay()}`),
    { [collectionName]: counterValue === 1 ? increment(1) : counterValue },
    { merge: true },
  );
  return batch.commit();
}

async function seedCounter(uid, field, value) {
  await t.env.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), `counters/${uid}_${manilaDay()}`),
      { [field]: value },
    );
  });
}

function flag(reason = 'wrong_phone', note = 'Checked', createdAt = serverTimestamp()) {
  return { reason, note, createdAt };
}

async function seedClinic(path = 'clinics/c1') {
  await t.env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), {
      name: 'Sample clinic',
      kind: 'vet',
      source: 'admin',
      geo: { geohash: 'wcrjx0zzz', point: new GeoPoint(7.07, 125.61) },
      open247: false,
      species: ['dog'],
      verified: true,
      updatedAt: Timestamp.now(),
    });
  });
}

async function seedNotification() {
  await t.env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users/alice/notifications/n1'), {
      kind: 'update',
      title: 'Report status changed',
      body: 'Your report is in review.',
      read: false,
      createdAt: Timestamp.now(),
    });
  });
}

async function seedGuide(path, published) {
  await t.env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), {
      species: 'dog',
      title: 'Guide',
      published,
      reviewedBy: published ? 'Vet' : '',
      reviewedAt: published ? Timestamp.now() : '',
    });
  });
}

describe('C13 consent, device, and cross-user access attacks', () => {
  it('consents are create-only and another user cannot read them', async () => {
    await seedUser(t.env, ALICE);
    const alice = dbAs(t.env, ALICE);
    const other = dbAs(t.env, BOB);
    const path = `users/alice/consents/${POLICY}`;

    await assertFails(updateDoc(doc(alice, path), { tips: false }));
    await assertFails(deleteDoc(doc(alice, path)));
    await assertFails(getDoc(doc(other, path)));
  });

  it('device ids are validated and another user cannot read or update a device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEVICE_ID);
    const alice = dbAs(t.env, ALICE, RECENT);
    const bob = dbAs(t.env, BOB, RECENT);

    await assertFails(
      setDoc(doc(alice, 'users/alice/devices/not-a-20-char-id'), deviceData()),
    );
    await assertFails(getDoc(doc(bob, `users/alice/devices/${DEVICE_ID}`)));
    await assertFails(
      updateDoc(doc(bob, `users/alice/devices/${DEVICE_ID}`), { revoked: true }),
    );
  });

  it('other users cannot read users, pets, records, or notifications', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await seedNotification();

    const bob = dbAs(t.env, BOB);
    await assertFails(getDoc(doc(bob, 'users/alice')));
    await assertFails(getDoc(doc(bob, `users/alice/pets/${PET_1}`)));
    await assertFails(
      getDoc(doc(bob, `users/alice/pets/${PET_1}/records/r1`)),
    );
    await assertFails(getDoc(doc(bob, 'users/alice/notifications/n1')));
  });
});

describe('C13 reports, feedback, and daily counter attacks', () => {
  it('reports reject unknown fields, oversized emoji text, wrong uid, and over-limit counters', async () => {
    await seedUser(t.env, ALICE);
    const alice = dbAs(t.env, ALICE);
    await assertSucceeds(dailyBatch(alice, ALICE, 'reports', 'valid', report(ALICE)));
    await assertFails(
      dailyBatch(alice, ALICE, 'reports', 'extra', report(ALICE, { admin: true })),
    );
    await assertFails(
      dailyBatch(
        alice,
        ALICE,
        'reports',
        'too-long',
        report(ALICE, { text: 'x'.repeat(999) + '🐶' }),
      ),
    );
    await assertFails(
      dailyBatch(alice, ALICE, 'reports', 'wrong-uid', report(BOB)),
    );

    await seedCounter(ALICE.uid, 'reports', 5);
    await assertFails(
      dailyBatch(alice, ALICE, 'reports', 'over-limit', report(ALICE)),
    );
  });

  it('feedback rejects unknown fields, oversized emoji text, wrong uid, and over-limit counters', async () => {
    await seedUser(t.env, ALICE);
    const alice = dbAs(t.env, ALICE);
    await assertSucceeds(
      dailyBatch(alice, ALICE, 'feedback', 'valid', feedback(ALICE)),
    );
    await assertFails(
      dailyBatch(alice, ALICE, 'feedback', 'extra', feedback(ALICE, { email: 'x@y.z' })),
    );
    await assertFails(
      dailyBatch(
        alice,
        ALICE,
        'feedback',
        'too-long',
        feedback(ALICE, { text: 'x'.repeat(499) + '🐶' }),
      ),
    );
    await assertFails(
      dailyBatch(alice, ALICE, 'feedback', 'wrong-uid', feedback(BOB)),
    );

    await seedCounter(ALICE.uid, 'feedback', 5);
    await assertFails(
      dailyBatch(alice, ALICE, 'feedback', 'over-limit', feedback(ALICE)),
    );
  });
});

describe('C13 clinic flag and notification attacks', () => {
  it('clinic flags reject a 201-unit emoji note, update, delete, and another user read', async () => {
    await seedClinic();
    const alice = dbAs(t.env, ALICE);
    const bob = dbAs(t.env, BOB);
    const path = 'clinics/c1/flags/alice';

    await assertFails(
      setDoc(
        doc(alice, path),
        flag('wrong_phone', 'a'.repeat(199) + '🐶'),
      ),
    );
    await setDoc(doc(alice, path), flag());
    await assertFails(updateDoc(doc(alice, path), { reason: 'closed' }));
    await assertFails(deleteDoc(doc(alice, path)));
    await assertFails(getDoc(doc(bob, path)));
  });

  it('notifications allow only read changes; owner cannot create/delete', async () => {
    await seedUser(t.env, ALICE);
    await seedNotification();
    const alice = dbAs(t.env, ALICE);
    const path = 'users/alice/notifications/n1';

    await assertSucceeds(updateDoc(doc(alice, path), { read: true }));
    for (const update of [
      { title: 'Changed' },
      { body: 'Changed' },
      { kind: 'admin' },
      { createdAt: serverTimestamp() },
      { read: true, title: 'Mixed update' },
    ]) {
      await assertFails(updateDoc(doc(alice, path), update));
    }
    await assertFails(
      setDoc(doc(alice, 'users/alice/notifications/n2'), {
        kind: 'update',
        title: 'Injected',
        body: 'Injected',
        read: false,
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(deleteDoc(doc(alice, path)));
  });
});

describe('C13 guide, adminLog, and clinic write attacks', () => {
  it('guides require published-filter reads and deny client writes including admin claims', async () => {
    await seedGuide('guides/published', true);
    await seedGuide('guides/draft', false);
    const alice = dbAs(t.env, ALICE);
    const adminClaim = dbAs(t.env, BOB, { admin: true });

    await assertSucceeds(getDoc(doc(alice, 'guides/published')));
    await assertFails(getDoc(doc(alice, 'guides/draft')));
    await assertFails(getDocs(collection(alice, 'guides')));
    await assertFails(
      getDocs(query(collection(alice, 'guides'), where('species', '==', 'dog'))),
    );
    await assertFails(
      setDoc(doc(adminClaim, 'guides/attacker'), { published: true }),
    );
  });

  it('adminLog denies client read/write even with an admin claim', async () => {
    const alice = dbAs(t.env, ALICE);
    const adminClaim = dbAs(t.env, BOB, { admin: true });

    await assertFails(getDoc(doc(alice, 'adminLog/x')));
    await assertFails(setDoc(doc(alice, 'adminLog/x'), { action: 'fake' }));
    await assertFails(getDoc(doc(adminClaim, 'adminLog/x')));
    await assertFails(
      setDoc(doc(adminClaim, 'adminLog/x'), { action: 'fake' }),
    );
  });

  it('a non-admin cannot create, update, or delete a clinic', async () => {
    await seedClinic();
    const alice = dbAs(t.env, ALICE);

    await assertFails(
      setDoc(doc(alice, 'clinics/attacker'), { name: 'Fake clinic' }),
    );
    await assertFails(
      updateDoc(doc(alice, 'clinics/c1'), { verified: false }),
    );
    await assertFails(deleteDoc(doc(alice, 'clinics/c1')));
  });
});
