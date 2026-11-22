// Shared setup for the admin scripts. They run on the laptop with the
// admin service-account key (path in GOOGLE_APPLICATION_CREDENTIALS, a file
// outside the repo) or against the Firestore emulator
// (FIRESTORE_EMULATOR_HOST). The key is never printed or copied.
import { readFileSync } from 'node:fs';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

export function parseArgs(argv) {
  const args = { dryRun: false, project: null, file: null, prod: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') args.dryRun = true;
    else if (a === '--project') args.project = argv[++i];
    else if (a === '--file') args.file = argv[++i];
    else if (a === '--i-mean-prod') args.prod = true;
    else throw new Error(`Unknown option: ${a}`);
  }
  if (!args.project) throw new Error('Pass --project furkeeper-dev (or the prod id).');
  if (args.project.includes('prod') && !args.prod) {
    throw new Error('This looks like prod. Add --i-mean-prod if you are sure.');
  }
  return args;
}

/** Who wrote it, for adminLog (the service account's email, never a key). */
export function adminIdentity() {
  if (process.env.FIRESTORE_EMULATOR_HOST) return 'emulator';
  const path = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!path) {
    throw new Error(
      'Set GOOGLE_APPLICATION_CREDENTIALS to the admin key file (outside the repo).',
    );
  }
  try {
    return JSON.parse(readFileSync(path, 'utf8')).client_email ?? 'admin-script';
  } catch {
    throw new Error('Could not read the key file at GOOGLE_APPLICATION_CREDENTIALS.');
  }
}

export function openDb(project) {
  const app = process.env.FIRESTORE_EMULATOR_HOST
    ? initializeApp({ projectId: project })
    : initializeApp({ credential: applicationDefault(), projectId: project });
  return getFirestore(app);
}

/** BR-40: every admin change is logged with who, what and when. */
export function logEntry(by, action, details) {
  return { by, action, ...details, at: FieldValue.serverTimestamp() };
}

/** Writes [docs] ({ref, data, merge}) in batches of 400. */
export async function writeInBatches(db, docs) {
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    for (const d of docs.slice(i, i + 400)) batch.set(d.ref, d.data, { merge: d.merge ?? false });
    await batch.commit();
  }
}
