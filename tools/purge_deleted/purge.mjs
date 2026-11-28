// BR-36: erase accounts 30 days after "Delete account" (Phase 1: no Cloud
// Functions, so the admin runs this weekly from the laptop).
//
//   npm run purge-deleted -- --project furkeeper-dev            (dry run: who and why)
//   npm run purge-deleted -- --project furkeeper-dev --apply    (asks you to type the project id)
//
// Purged: users/{uid}.deletionRequestedAt is 30+ days old AND the user has not
// signed in after asking (Auth lastSignInTime). Admin accounts are skipped.
// Per user, in this order: Auth user ("user-not-found" = already done) →
// counters/{uid}_* → clinics/*/flags/{uid} → reports/feedback uid → "deleted"
// (text kept, Master Plan 16.1) → users/{uid} subcollections → users/{uid}
// LAST, so a run that stops half-way is finished by the next run. Then one
// adminLog entry: uid, request date and counts only (no name or email).
import { createInterface } from 'node:readline/promises';
import { pathToFileURL } from 'node:url';
import { getAuth } from 'firebase-admin/auth';
import { FieldPath, Timestamp } from 'firebase-admin/firestore';
import {
  adminIdentity,
  chunks,
  logEntry,
  modeLine,
  openDb,
  parseArgs,
  printSome,
} from '../lib/admin.mjs';
import {
  GRACE_PERIOD_MS,
  planPurgeUsers,
  purgeOneUser,
  signedInAfterRequest,
} from './plan.mjs';

function userNotFound(error) {
  return error?.code === 'auth/user-not-found';
}

async function getAuthUserOrNull(auth, uid) {
  try {
    return await auth.getUser(uid);
  } catch (error) {
    if (userNotFound(error)) return null;
    throw error;
  }
}

function dateText(value) {
  const date = value instanceof Date
    ? value
    : typeof value?.toDate === 'function'
      ? value.toDate()
      : new Date(value);
  return date.toISOString();
}

/** Deletes [refs] in batches of at most 500; returns how many. */
async function deleteRefs(db, refs) {
  for (const group of chunks(refs, 500)) {
    const batch = db.batch();
    for (const ref of group) batch.delete(ref);
    await batch.commit();
  }
  return refs.length;
}

async function deleteCounters(db, uid) {
  const prefix = `${uid}_`;
  const snapshot = await db
    .collection('counters')
    .where(FieldPath.documentId(), '>=', prefix)
    .where(FieldPath.documentId(), '<=', `${prefix}`)
    .get();
  return deleteRefs(db, snapshot.docs.filter((d) => d.id.startsWith(prefix)).map((d) => d.ref));
}

/**
 * clinics/{clinicId}/flags/{uid}. A collection-group documentId filter needs a full
 * path, so the (small) flags group is read and matched by id.
 */
async function deleteClinicFlags(db, uid) {
  const snapshot = await db.collectionGroup('flags').select().get();
  const refs = snapshot.docs
    .filter((d) => d.id === uid && d.ref.parent.parent?.parent.id === 'clinics')
    .map((d) => d.ref);
  return deleteRefs(db, refs);
}

/** reports/feedback keep their text; only the owner link is removed. */
async function anonymizeCollection(db, collectionName, uid) {
  const snapshot = await db.collection(collectionName).where('uid', '==', uid).get();
  for (const group of chunks(snapshot.docs, 500)) {
    const batch = db.batch();
    for (const doc of group) batch.update(doc.ref, { uid: 'deleted' });
    await batch.commit();
  }
  return snapshot.size;
}

/** Counts the documents under [ref] (pets → records, consents, devices, notifications…). */
async function countTree(ref) {
  const counts = {};
  async function walk(docRef) {
    for (const col of await docRef.listCollections()) {
      const snap = await col.select().get();
      counts[col.id] = (counts[col.id] ?? 0) + snap.size;
      for (const d of snap.docs) await walk(d.ref);
    }
  }
  await walk(ref);
  return counts;
}

/** Everything outside Auth; the users doc is deleted last. Returns counts. */
export async function eraseFirestore(db, uid) {
  const userRef = db.collection('users').doc(uid);
  const removed = {
    counters: await deleteCounters(db, uid),
    clinicFlags: await deleteClinicFlags(db, uid),
    reportsAnonymized: await anonymizeCollection(db, 'reports', uid),
    feedbackAnonymized: await anonymizeCollection(db, 'feedback', uid),
    ...(await countTree(userRef)),
  };
  for (const col of await userRef.listCollections()) await db.recursiveDelete(col);
  await userRef.delete();
  removed.userDoc = 1;
  return removed;
}

async function confirmProject(project, count) {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  try {
    const answer = await rl.question(
      `Type the project id (${project}) to erase ${count} account(s), or anything else to stop: `,
    );
    return answer.trim() === project;
  } finally {
    rl.close();
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  const db = openDb(args.project);
  const auth = getAuth();
  const now = new Date();
  const cutoff = Timestamp.fromDate(new Date(now.getTime() - GRACE_PERIOD_MS));
  const userSnapshot = await db
    .collection('users')
    .where('deletionRequestedAt', '<=', cutoff)
    .get();
  const candidates = planPurgeUsers(
    userSnapshot.docs.map((doc) => ({
      uid: doc.id,
      deletionRequestedAt: doc.get('deletionRequestedAt'),
    })),
    now,
  );

  const toPurge = [];
  for (const candidate of candidates) {
    const user = await getAuthUserOrNull(auth, candidate.uid);
    if (user?.customClaims?.admin) {
      console.log(`  skip ${candidate.uid}: admin account`);
    } else if (signedInAfterRequest(user, candidate.requestedAt)) {
      console.log(
        `  skip ${candidate.uid}: signed in ${user.metadata.lastSignInTime}, after asking to delete ` +
          `(${dateText(candidate.requestedAt)}); the app should clear deletionRequestedAt`,
      );
    } else {
      toPurge.push(candidate);
    }
  }

  console.log(`${args.apply ? 'Erasing' : 'Would erase'} ${toPurge.length} account(s):`);
  printSome(
    toPurge.map(({ uid, requestedAt }) => `${uid} · asked to delete ${dateText(requestedAt)}`),
    args,
  );
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to erase.');
    return;
  }
  if (!toPurge.length) return;
  if (!(await confirmProject(args.project, toPurge.length))) {
    console.log('Stopped: the project id did not match. Nothing was erased.');
    return;
  }

  let purged = 0;
  for (const candidate of toPurge) {
    const result = await purgeOneUser(candidate.uid, {
      getAuthUser: (uid) => getAuthUserOrNull(auth, uid),
      getDeletionRequestedAt: async (uid) => {
        const fresh = await db.collection('users').doc(uid).get();
        return fresh.exists ? fresh.get('deletionRequestedAt') ?? null : null;
      },
      now: () => new Date(),
      deleteAuthUser: (uid) => auth.deleteUser(uid),
      eraseFirestore: (uid) => eraseFirestore(db, uid),
      writeAdminLog: async (uid, requestedAt, removed) => {
        await db.collection('adminLog').add(
          logEntry(by, 'purge_account', { uid, requestedAt, removed }),
        );
      },
    });

    if (result.status === 'admin') {
      console.log(`  skip ${candidate.uid}: admin account`);
    } else if (result.status === 'cancelled') {
      console.log(`  skip ${candidate.uid}: request cancelled or under 30 days old`);
    } else if (result.status === 'signed_in') {
      console.log(`  skip ${candidate.uid}: signed in after asking to delete`);
    } else {
      purged++;
      console.log(`  erased ${candidate.uid}: ${JSON.stringify(result.removed)}`);
    }
  }
  console.log(`Done: erased ${purged} account(s).`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
