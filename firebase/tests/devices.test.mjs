// users/{uid}/devices/{deviceId}: BR-06 device list, BR-02 consent first, BR-37.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, serverTimestamp, setDoc, Timestamp, updateDoc } from 'firebase/firestore';
import {
  ALICE, BOB, RECENT, STALE, dbAs, dbSignedOut, deviceData, seedDevice, seedUser, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();
// Device ids are 20 random letters/digits made on the phone (BR-06).
const DEV_1 = 'Dev1aaaaaaaaaaaaaaaa';
const DEV_2 = 'Dev2bbbbbbbbbbbbbbbb';
const path = `users/alice/devices/${DEV_1}`;

describe('devices: create', () => {
  it('denies a device when the user doc does not exist (BR-02)', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData()));
  });

  it('allows a valid device once the user doc exists', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData()));
  });

  it('denies an extra field (fcmToken is Phase 2)', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData({ fcmToken: 'abc' })));
  });

  it('denies a missing field', async () => {
    await seedUser(t.env, ALICE);
    const { revoked, ...rest } = deviceData();
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), rest));
  });

  it('denies a model over 100 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData({ model: 'm'.repeat(101) })));
  });

  it('denies an appVersion over 20 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData({ appVersion: '1'.repeat(21) })));
  });

  it('denies a signedInAt that is not a timestamp', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData({ signedInAt: '2026-11-12' })));
  });

  it('denies revoked that is not a bool', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData({ revoked: 'yes' })));
  });

  it("user B cannot create a device under user A", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, BOB, RECENT), path), deviceData()));
  });
});

describe('devices: owner actions (BR-06)', () => {
  it('owner can read own device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), path)));
  });

  it('owner can update lastSeenAt', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), path), { lastSeenAt: serverTimestamp() }));
  });

  it('owner can mark a device revoked', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: true }));
  });

  it('denies a bad value on update', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: 1 }));
  });

  it('owner can delete own device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertSucceeds(deleteDoc(doc(dbAs(t.env, ALICE), path)));
  });
});

describe('devices: other users (BR-37)', () => {
  it("user B cannot read user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertFails(getDoc(doc(dbAs(t.env, BOB), path)));
  });

  it("user B cannot revoke user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), path), { revoked: true }));
  });

  it("user B cannot delete user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await assertFails(deleteDoc(doc(dbAs(t.env, BOB), path)));
  });

  it('signed-out user cannot read or write a device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    const db = dbSignedOut(t.env);
    await assertFails(getDoc(doc(db, path)));
    await assertFails(setDoc(doc(db, `users/alice/devices/${DEV_2}`), deviceData()));
  });
});

describe('devices: M10 id format and times (BR-06)', () => {
  const PAST = Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'));

  it('denies ids that are not 20 letters/digits', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE, RECENT);
    for (const id of ['device-1', 'short', 'Dev1aaaaaaaaaaaaaaa', 'Dev1aaaaaaaaaaaaaaaaa', 'Dev1aaaaaaaaaaaaaa_a']) {
      await assertFails(setDoc(doc(db, `users/alice/devices/${id}`), deviceData()), id);
    }
  });

  it('a new device must use the server time and start not revoked', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE, RECENT);
    await assertFails(setDoc(doc(db, path), deviceData({ signedInAt: PAST })));
    await assertFails(setDoc(doc(db, path), deviceData({ lastSeenAt: PAST })));
    await assertFails(setDoc(doc(db, path), deviceData({ revoked: true })));
  });

  it('check-in: lastSeenAt now, with model/appVersion; not an old time', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    const ref = doc(dbAs(t.env, ALICE), path);
    await assertSucceeds(updateDoc(ref, { lastSeenAt: serverTimestamp(), appVersion: '1.0.1' }));
    await assertFails(updateDoc(ref, { lastSeenAt: PAST }));
    await assertFails(updateDoc(ref, { appVersion: '1.0.2' })); // no lastSeenAt
  });

  it('revoke: revoked true only, not mixed; cannot un-revoke on its own', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    const ref = doc(dbAs(t.env, ALICE), path);
    await assertFails(updateDoc(ref, { revoked: true, model: 'Other' }));
    await assertSucceeds(updateDoc(ref, { revoked: true }));
    await assertFails(updateDoc(ref, { revoked: false }));
    await assertFails(updateDoc(ref, { revoked: false, lastSeenAt: serverTimestamp() }));
  });

  it('a fresh sign-in on that phone un-revokes it (both times now, recent sign-in)', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: true });
    const ref = doc(dbAs(t.env, ALICE, RECENT), path);
    await assertSucceeds(
      setDoc(ref, deviceData({ model: 'Pixel 9' })), // signedInAt + lastSeenAt = server time
    );
    await assertFails(updateDoc(ref, { signedInAt: PAST, lastSeenAt: serverTimestamp() }));
  });

  it('a revoked phone with an old token cannot un-revoke itself', async () => {
    // Token refreshes keep the old auth_time, so only a real new sign-in
    // (within 5 minutes) can bring a revoked device back.
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: true });
    const stale = doc(dbAs(t.env, ALICE, STALE), path);
    await assertFails(setDoc(stale, deviceData()));
    await assertFails(
      updateDoc(stale, { revoked: false, signedInAt: serverTimestamp(), lastSeenAt: serverTimestamp() }),
    );
    // The default mock token (auth_time 0) can't either.
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData()));
  });

  it('a new device needs a recent sign-in', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE, STALE), path), deviceData()));
    await assertSucceeds(setDoc(doc(dbAs(t.env, ALICE, RECENT), path), deviceData()));
  });

  it('check-in and revoke need no recent sign-in (old token is fine)', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, DEV_1);
    await seedDevice(t.env, ALICE, DEV_2);
    const db = dbAs(t.env, ALICE, STALE);
    await assertSucceeds(updateDoc(doc(db, path), { lastSeenAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db, `users/alice/devices/${DEV_2}`), { revoked: true }));
  });
});
