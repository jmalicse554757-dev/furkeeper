// users/{uid}/devices/{deviceId}: BR-06 device list, BR-02 consent first, BR-37.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';
import {
  ALICE, BOB, dbAs, dbSignedOut, deviceData, seedDevice, seedUser, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();
const path = 'users/alice/devices/device-1';

describe('devices: create', () => {
  it('denies a device when the user doc does not exist (BR-02)', async () => {
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData()));
  });

  it('allows a valid device once the user doc exists', async () => {
    await seedUser(t.env, ALICE);
    await assertSucceeds(setDoc(doc(dbAs(t.env, ALICE), path), deviceData()));
  });

  it('denies an extra field (fcmToken is Phase 2)', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData({ fcmToken: 'abc' })));
  });

  it('denies a missing field', async () => {
    await seedUser(t.env, ALICE);
    const { revoked, ...rest } = deviceData();
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), rest));
  });

  it('denies a model over 100 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData({ model: 'm'.repeat(101) })));
  });

  it('denies an appVersion over 20 characters', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData({ appVersion: '1'.repeat(21) })));
  });

  it('denies a signedInAt that is not a timestamp', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData({ signedInAt: '2026-11-12' })));
  });

  it('denies revoked that is not a bool', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), path), deviceData({ revoked: 'yes' })));
  });

  it("user B cannot create a device under user A", async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, BOB), path), deviceData()));
  });
});

describe('devices: owner actions (BR-06)', () => {
  it('owner can read own device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), path)));
  });

  it('owner can update lastSeenAt', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), path), { lastSeenAt: serverTimestamp() }));
  });

  it('owner can mark a device revoked', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertSucceeds(updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: true }));
  });

  it('denies a bad value on update', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), path), { revoked: 1 }));
  });

  it('owner can delete own device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertSucceeds(deleteDoc(doc(dbAs(t.env, ALICE), path)));
  });
});

describe('devices: other users (BR-37)', () => {
  it("user B cannot read user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertFails(getDoc(doc(dbAs(t.env, BOB), path)));
  });

  it("user B cannot revoke user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertFails(updateDoc(doc(dbAs(t.env, BOB), path), { revoked: true }));
  });

  it("user B cannot delete user A's device", async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    await assertFails(deleteDoc(doc(dbAs(t.env, BOB), path)));
  });

  it('signed-out user cannot read or write a device', async () => {
    await seedUser(t.env, ALICE);
    await seedDevice(t.env, ALICE, 'device-1');
    const db = dbSignedOut(t.env);
    await assertFails(getDoc(doc(db, path)));
    await assertFails(setDoc(doc(db, 'users/alice/devices/device-2'), deviceData()));
  });
});
