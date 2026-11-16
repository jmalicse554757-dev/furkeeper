// Shared setup for the Rules tests.
// Run with `npm run test:rules`: the emulator sets FIRESTORE_EMULATOR_HOST.
// Project id "demo-furkeeper" means these tests never touch a real project.
import { readFileSync } from 'node:fs';
import { before, after, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, serverTimestamp, setDoc, setLogLevel, Timestamp } from 'firebase/firestore';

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
