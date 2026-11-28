// Shared setup for the Rules tests.
// Run with `npm run test:rules`: the emulator sets FIRESTORE_EMULATOR_HOST.
// Project id "demo-furkeeper" means these tests never touch a real project.
import { readFileSync } from 'node:fs';
import { before, after, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc, increment, serverTimestamp, setDoc, setLogLevel, Timestamp, updateDoc, writeBatch,
} from 'firebase/firestore';

// Denied writes are expected here; don't flood the log with SDK warnings.
setLogLevel('error');

export const POLICY = 'v1.0';

export const ALICE = { uid: 'alice', email: 'alice@example.com' };
export const BOB = { uid: 'bob', email: 'bob@example.com' };

/** Starts one test environment per file and clears data before each test. */
export function useTestEnv() {
  const holder = { env: null };
  before(async () => {
    holder.env = await initializeTestEnvironment({
      projectId: 'demo-furkeeper',
      firestore: {
        rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      },
    });
  });
  beforeEach(async () => {
    await holder.env.clearFirestore();
  });
  after(async () => {
    await holder.env.cleanup();
  });
  return holder;
}

/** Firestore for a signed-in user (token has the email, like real sign-in). */
export function dbAs(env, user, extraClaims = {}) {
  return env
    .authenticatedContext(user.uid, { email: user.email, email_verified: true, ...extraClaims })
    .firestore();
}

/** Token claims for a sign-in `secondsAgo` seconds ago (15.4 #4 re-login checks). */
export function signedInAgo(secondsAgo) {
  return { auth_time: Math.floor(Date.now() / 1000) - secondsAgo };
}

/** Signed in just now (well inside the 5-minute window). */
export const RECENT = signedInAgo(5);

/** Signed in 10 minutes ago (outside the 5-minute window). */
export const STALE = signedInAgo(600);

export function dbSignedOut(env) {
  return env.unauthenticatedContext().firestore();
}

export function consentData(overrides = {}) {
  return {
    terms: true,
    dataProcessing: true,
    crash: false,
    tips: true,
    acceptedAt: serverTimestamp(),
    ...overrides,
  };
}

export function settingsData(overrides = {}) {
  return {
    remindAt: '08:00',
    quietFrom: '22:00',
    quietTo: '07:00',
    buddy: 'mochi',
    tips: true,
    crash: false,
    ...overrides,
  };
}

export function userData(user, overrides = {}) {
  return {
    name: 'Alice',
    email: user.email,
    createdAt: serverTimestamp(),
    policyVersion: POLICY,
    settings: settingsData(),
    ...overrides,
  };
}

export function deviceData(overrides = {}) {
  return {
    model: 'Pixel 8',
    appVersion: '1.0.0',
    signedInAt: serverTimestamp(),
    lastSeenAt: serverTimestamp(),
    revoked: false,
    ...overrides,
  };
}

/** Writes a user doc + its consent with Rules off (test setup only). */
export async function seedUser(env, user) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `users/${user.uid}/consents/${POLICY}`), consentData({ acceptedAt: Timestamp.now() }));
    await setDoc(doc(db, `users/${user.uid}`), userData(user, { createdAt: Timestamp.now() }));
  });
}

/** Random-looking 20-character pet ids, like Firestore auto-ids. */
export const PET_1 = 'Pet1aaaaaaaaaaaaaaaa';
export const PET_2 = 'Pet2bbbbbbbbbbbbbbbb';
export const PET_3 = 'Pet3cccccccccccccccc';

/** A full pet as the app creates it (server timestamps for createdAt/updatedAt). */
export function petData(overrides = {}) {
  return {
    name: 'Kaido',
    species: 'dog',
    breed: 'Aspin',
    motherBreed: 'Shih Tzu',
    fatherBreed: 'Aspin',
    sex: 'male',
    birthday: Timestamp.fromDate(new Date('2023-03-14T00:00:00+08:00')),
    weightKg: 12.5,
    allergies: 'Chicken',
    passedAway: false,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

/** Only the required pet keys. */
export function minimalPetData(overrides = {}) {
  return {
    name: 'Muning',
    species: 'cat',
    passedAway: false,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

/**
 * The app's add-pet batch (BR-07): the pet + the user's counter (+1) pointing at it.
 * `counter` overrides the user-doc update, e.g. to try a bypass.
 */
export function addPetBatch(db, user, petId, pet = petData(), counter = null) {
  const batch = writeBatch(db);
  batch.set(doc(db, `users/${user.uid}/pets/${petId}`), pet);
  batch.update(doc(db, `users/${user.uid}`), counter ?? { petCount: increment(1), lastPetId: petId });
  return batch.commit();
}

/** The app's delete-pet batch (BR-09): records, the pet, the counter (-1). */
export function deletePetBatch(db, user, petId, { recordIds = [], counter = null } = {}) {
  const batch = writeBatch(db);
  for (const id of recordIds) {
    batch.delete(doc(db, `users/${user.uid}/pets/${petId}/records/${id}`));
  }
  batch.delete(doc(db, `users/${user.uid}/pets/${petId}`));
  batch.update(doc(db, `users/${user.uid}`), counter ?? { petCount: increment(-1), lastPetId: petId });
  return batch.commit();
}

/**
 * Writes a pet with Rules off and sets the user's petCount to `petCount`
 * (test setup only). Use after seedUser.
 */
export async function seedPet(env, user, petId, { petCount = 1, ...overrides } = {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Timestamp.now();
    await setDoc(
      doc(db, `users/${user.uid}/pets/${petId}`),
      petData({ createdAt: now, updatedAt: now, ...overrides }),
    );
    await updateDoc(doc(db, `users/${user.uid}`), { petCount, lastPetId: petId });
  });
}

/** Sets the user's petCount with Rules off (test setup only). */
export async function seedPetCount(env, user, petCount) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `users/${user.uid}`), { petCount });
  });
}

/** Writes a health record with Rules off (records open for writes in M4). */
export async function seedRecord(env, user, petId, recordId) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `users/${user.uid}/pets/${petId}/records/${recordId}`), {
      type: 'vaccine',
      title: 'Anti-rabies',
    });
  });
}

/** Writes a device doc with Rules off (test setup only). */
export async function seedDevice(env, user, deviceId) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const now = Timestamp.now();
    await setDoc(
      doc(ctx.firestore(), `users/${user.uid}/devices/${deviceId}`),
      deviceData({ signedInAt: now, lastSeenAt: now }),
    );
  });
}
