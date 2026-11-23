import { pathToFileURL } from 'node:url';
import { getAuth } from 'firebase-admin/auth';
import { FieldPath, FieldValue, Timestamp } from 'firebase-admin/firestore';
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

async function deleteDocs(db, docs) {
  for (const group of chunks(docs, 500)) {
    const batch = db.batch();
    for (const doc of group) batch.delete(doc.ref);
    await batch.commit();
  }
}

async function deleteCounters(db, uid) {
  const prefix = `${uid}_`;
  const snapshot = await db
    .collection('counters')
    .where(FieldPath.documentId(), '>=', prefix)
    .where(FieldPath.documentId(), '<=', `${prefix}\uf8ff`)
    .get();
  await deleteDocs(
    db,
    snapshot.docs.filter((doc) => doc.id.startsWith(prefix)),
  );
}

async function deleteClinicFlags(db, uid) {
  const snapshot = await db
    .collectionGroup('flags')
    .where(FieldPath.documentId(), '==', uid)
    .get();
  const flags = snapshot.docs.filter(
    (doc) => doc.ref.parent.parent?.parent.id === 'clinics',
  );
  await deleteDocs(db, flags);
}

async function anonymizeCollection(db, collectionName, uid) {
  const snapshot = await db.collection(collectionName).where('uid', '==', uid).get();
  for (const group of chunks(snapshot.docs, 500)) {
    const batch = db.batch();
    for (const doc of group) batch.update(doc.ref, { uid: 'deleted' });
    await batch.commit();
  }
}

/** Keep the user root until all external data cleanup succeeds, so a rerun can find it. */
async function eraseFirestore(db, uid) {
  await deleteCounters(db, uid);
  await deleteClinicFlags(db, uid);
  await anonymizeCollection(db, 'reports', uid);
  await anonymizeCollection(db, 'feedback', uid);
  await db.recursiveDelete(db.collection('users').doc(uid));
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const by = await adminIdentity();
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

  const adminUids = [];
  const nonAdmins = [];
  for (const candidate of candidates) {
    const user = await getAuthUserOrNull(auth, candidate.uid);
    if (user?.customClaims?.admin) adminUids.push(candidate.uid);
    else nonAdmins.push(candidate);
  }

  console.log(modeLine(args));
  for (const uid of adminUids) console.log(`Skipped ${uid}: admin account.`);
  if (!args.apply) {
    console.log(`Would erase ${nonAdmins.length} account(s) after the 30-day grace period.`);
    printSome(
      nonAdmins.map(({ uid, requestedAt }) => `${uid} · requested ${dateText(requestedAt)}`),
      args,
    );
    return;
  }

  console.log(`About to erase ${nonAdmins.length} accounts:`);
  for (const { uid } of nonAdmins) console.log(`  ${uid}`);

  for (const candidate of nonAdmins) {
    const result = await purgeOneUser(candidate.uid, {
      getAuthUser: (uid) => getAuthUserOrNull(auth, uid),
      getDeletionRequestedAt: async (uid) => {
        const fresh = await db.collection('users').doc(uid).get();
        return fresh.exists ? fresh.get('deletionRequestedAt') ?? null : null;
      },
      now: () => new Date(),
      deleteAuthUser: (uid) => auth.deleteUser(uid),
      eraseFirestore: (uid) => eraseFirestore(db, uid),
      writeAdminLog: async (uid, requestedAt) => {
        await db.collection('adminLog').add(
          logEntry(by, 'purge_account', { uid, requestedAt }),
        );
      },
    });

    if (result.status === 'admin') {
      console.log(`Skipped ${candidate.uid}: admin account.`);
    } else if (result.status === 'cancelled') {
      console.log(`Skipped ${candidate.uid}: deletion request was cancelled or is under 30 days old.`);
    } else {
      console.log(`Purged ${candidate.uid}.`);
    }
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
