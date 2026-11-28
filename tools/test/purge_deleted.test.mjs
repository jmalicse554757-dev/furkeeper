import test from 'node:test';
import assert from 'node:assert/strict';

import {
  cleanupPlan,
  isPurgeEligible,
  planPurgeUsers,
  purgeOneUser,
  signedInAfterRequest,
} from '../purge_deleted/plan.mjs';
import { eraseFirestore } from '../purge_deleted/purge.mjs';

const now = new Date('2026-11-23T12:00:00.000Z');
const day = 24 * 60 * 60 * 1000;

function makeEraseFirestoreDb({ counterIds, userCollections }) {
  const events = [];
  const counterDocs = counterIds.map((id) => ({ id, ref: { id } }));
  const userRef = {
    listCollections: async () => userCollections,
    delete: async () => events.push('users-doc'),
  };
  const emptyQuery = {
    where() { return this; },
    select() { return this; },
    get: async () => ({ docs: [], size: 0 }),
  };
  const db = {
    collection(name) {
      if (name === 'users') return { doc: () => userRef };
      if (name === 'counters') {
        return {
          where() { return this; },
          get: async () => ({ docs: counterDocs }),
        };
      }
      return { where: () => emptyQuery };
    },
    collectionGroup: () => ({ select: () => ({ get: async () => ({ docs: [] }) }) }),
    batch() {
      const refs = [];
      return {
        delete(ref) { refs.push(ref); },
        update() {},
        commit: async () => {
          for (const ref of refs) events.push(`counter:${ref.id}`);
        },
      };
    },
    recursiveDelete: async (collection) => events.push(`subcollection:${collection.id}`),
  };
  return { db, events };
}

function userSubcollection(id, documentIds) {
  const docs = documentIds.map((docId) => ({
    id: docId,
    ref: { listCollections: async () => [] },
  }));
  return {
    id,
    select: () => ({ get: async () => ({ docs, size: docs.length }) }),
  };
}

test('29 days is too soon; exactly 30 and 31 days are eligible', () => {
  assert.equal(isPurgeEligible(new Date(now.getTime() - 29 * day), now), false);
  assert.equal(isPurgeEligible(new Date(now.getTime() - 30 * day), now), true);
  assert.equal(isPurgeEligible(new Date(now.getTime() - 31 * day), now), true);

  assert.deepEqual(
    planPurgeUsers(
      [
        { uid: '29d', deletionRequestedAt: new Date(now.getTime() - 29 * day) },
        { uid: '30d', deletionRequestedAt: new Date(now.getTime() - 30 * day) },
        { uid: '31d', deletionRequestedAt: new Date(now.getTime() - 31 * day) },
      ],
      now,
    ).map(({ uid }) => uid),
    ['31d', '30d'],
  );
});

test('a missing deletion request date is never eligible', () => {
  assert.equal(isPurgeEligible(null, now), false);
  assert.deepEqual(planPurgeUsers([{ uid: 'no-date' }], now), []);
});

test('admin accounts are skipped before recheck or deletion', async () => {
  const calls = [];
  const result = await purgeOneUser('admin-uid', {
    getAuthUser: async () => ({ customClaims: { admin: true } }),
    getDeletionRequestedAt: async () => calls.push('recheck'),
    now: () => now,
    deleteAuthUser: async () => calls.push('auth-delete'),
    eraseFirestore: async () => calls.push('firestore'),
    writeAdminLog: async () => calls.push('log'),
  });

  assert.deepEqual(result, { status: 'admin' });
  assert.deepEqual(calls, []);
});

test('cleanup plan includes every required Firestore location', () => {
  assert.deepEqual(cleanupPlan('u-1'), {
    authUser: { uid: 'u-1', action: 'delete first' },
    userTree: { path: 'users/u-1', action: 'recursiveDelete last' },
    counters: { collection: 'counters', documentIdPrefix: 'u-1_', action: 'delete' },
    clinicFlags: { path: 'clinics/*/flags/u-1', action: 'delete' },
    reports: { collection: 'reports', matchUid: 'u-1', replaceUid: 'deleted' },
    feedback: { collection: 'feedback', matchUid: 'u-1', replaceUid: 'deleted' },
  });
});

test('purge order is Auth, Firestore data, then admin log', async () => {
  const calls = [];
  const requestedAt = new Date(now.getTime() - 31 * day);
  const result = await purgeOneUser('u-2', {
    getAuthUser: async () => {
      calls.push('auth-check');
      return { customClaims: {} };
    },
    getDeletionRequestedAt: async () => {
      calls.push('recheck');
      return requestedAt;
    },
    now: () => now,
    deleteAuthUser: async () => calls.push('auth-delete'),
    eraseFirestore: async () => calls.push('firestore-data'),
    writeAdminLog: async () => calls.push('admin-log'),
  });

  assert.equal(result.status, 'purged');
  assert.deepEqual(calls, [
    'auth-check',
    'recheck',
    'auth-delete',
    'firestore-data',
    'admin-log',
  ]);
});

test('a newer request at the pre-delete recheck cancels the purge', async () => {
  const calls = [];
  const renewedRequest = new Date(now.getTime() - 29 * day);
  const result = await purgeOneUser('u-3', {
    getAuthUser: async () => ({ customClaims: {} }),
    getDeletionRequestedAt: async () => renewedRequest,
    now: () => now,
    deleteAuthUser: async () => calls.push('auth-delete'),
    eraseFirestore: async () => calls.push('firestore-data'),
    writeAdminLog: async () => calls.push('admin-log'),
  });

  assert.deepEqual(result, { status: 'cancelled' });
  assert.deepEqual(calls, []);
});

test('an already-missing Auth user does not stop Firestore cleanup or logging', async () => {
  const calls = [];
  const requestedAt = new Date(now.getTime() - 31 * day);
  const result = await purgeOneUser('u-4', {
    getAuthUser: async () => null,
    getDeletionRequestedAt: async () => requestedAt,
    now: () => now,
    deleteAuthUser: async () => {
      const error = new Error('missing');
      error.code = 'auth/user-not-found';
      throw error;
    },
    eraseFirestore: async () => calls.push('firestore-data'),
    writeAdminLog: async () => calls.push('admin-log'),
  });

  assert.equal(result.status, 'purged');
  assert.deepEqual(calls, ['firestore-data', 'admin-log']);
});

test('signed in after asking to delete → kept; before, never or no Auth user → not kept', () => {
  const requestedAt = new Date(now.getTime() - 40 * day);
  const after = { metadata: { lastSignInTime: new Date(now.getTime() - 10 * day).toUTCString() } };
  const before = { metadata: { lastSignInTime: new Date(now.getTime() - 41 * day).toUTCString() } };
  assert.equal(signedInAfterRequest(after, requestedAt), true);
  assert.equal(signedInAfterRequest(before, requestedAt), false);
  assert.equal(signedInAfterRequest({ metadata: {} }, requestedAt), false);
  assert.equal(signedInAfterRequest(null, requestedAt), false);
});

test('a sign-in after the request skips the user before anything is deleted', async () => {
  const calls = [];
  const requestedAt = new Date(now.getTime() - 40 * day);
  const result = await purgeOneUser('u-3', {
    getAuthUser: async () => ({ metadata: { lastSignInTime: new Date(now.getTime() - day).toUTCString() } }),
    getDeletionRequestedAt: async () => requestedAt,
    now: () => now,
    deleteAuthUser: async () => calls.push('auth-delete'),
    eraseFirestore: async () => calls.push('firestore-data'),
    writeAdminLog: async () => calls.push('admin-log'),
  });
  assert.equal(result.status, 'signed_in');
  assert.deepEqual(calls, []);
});

test('the admin log gets uid, request date and the removed counts only', async () => {
  let logged;
  const requestedAt = new Date(now.getTime() - 31 * day);
  const removed = { counters: 2, clinicFlags: 1, reportsAnonymized: 1, feedbackAnonymized: 0, pets: 1, records: 3, userDoc: 1 };
  await purgeOneUser('u-4', {
    getAuthUser: async () => null, // already deleted by a run that stopped half-way
    getDeletionRequestedAt: async () => requestedAt,
    now: () => now,
    deleteAuthUser: async () => { throw Object.assign(new Error('gone'), { code: 'auth/user-not-found' }); },
    eraseFirestore: async () => removed,
    writeAdminLog: async (...a) => { logged = a; },
  });
  assert.deepEqual(logged, ['u-4', requestedAt, removed]);
});

test('eraseFirestore recursively deletes consentChanges and devices before the user doc', async () => {
  const { db, events } = makeEraseFirestoreDb({
    counterIds: [],
    userCollections: [
      userSubcollection('consentChanges', ['change-1']),
      userSubcollection('devices', ['device-1']),
    ],
  });

  const removed = await eraseFirestore(db, 'u-consent-devices');

  assert.equal(removed.consentChanges, 1);
  assert.equal(removed.devices, 1);
  assert.deepEqual(events, [
    'subcollection:consentChanges',
    'subcollection:devices',
    'users-doc',
  ]);
});

test('eraseFirestore deletes exports-only uid counters and leaves another uid untouched', async () => {
  const { db, events } = makeEraseFirestoreDb({
    counterIds: ['u-export_2026-11-28', 'another-user_2026-11-28'],
    userCollections: [],
  });

  const removed = await eraseFirestore(db, 'u-export');

  assert.equal(removed.counters, 1);
  assert.ok(events.includes('counter:u-export_2026-11-28'));
  assert.ok(!events.includes('counter:another-user_2026-11-28'));
  assert.equal(events.at(-1), 'users-doc');
});
