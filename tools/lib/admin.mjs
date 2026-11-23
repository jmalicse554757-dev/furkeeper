// Shared setup for the admin scripts. They run on the laptop only.
//
// Login, in this order:
//   1. Application Default Credentials from `gcloud auth application-default
//      login` (Joshua's own Google account; no key file at all).
//   2. Fallback: a service-account key file outside the repo, path in
//      GOOGLE_APPLICATION_CREDENTIALS (Google's libraries use it first when set).
//   3. The Firestore emulator when FIRESTORE_EMULATOR_HOST is set (tests).
// Tokens and keys are never printed, saved or copied.
//
// Every script is a dry run unless --apply is passed (BR-40: real writes are
// deliberate and always logged in adminLog).
import { readFileSync } from 'node:fs';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

export const LOGIN_HELP =
  'No Google login found for the admin scripts. In PowerShell run:\n' +
  '  gcloud auth application-default login\n' +
  '  gcloud auth application-default set-quota-project furkeeper-dev\n' +
  '(see tools/README.md, "One-time setup").';

export function parseArgs(argv) {
  const args = { apply: false, project: null, file: null, prod: false, list: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--apply') args.apply = true;
    else if (a === '--dry-run') args.apply = false; // the default; kept so old commands still work
    else if (a === '--list') args.list = true;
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

/** "DRY RUN" banner, or nothing for --apply. */
export function modeLine(args) {
  return args.apply
    ? `APPLY: writing to ${args.project}.`
    : `DRY RUN on ${args.project}: nothing is written. Add --apply to write.`;
}

/**
 * Who is writing, for adminLog: the logged-in Google account (ADC), the
 * service account's email (key file), or "emulator". Also checks that a login
 * exists before anything is read or written.
 */
export async function adminIdentity() {
  if (process.env.FIRESTORE_EMULATOR_HOST) return 'emulator';
  const keyPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (keyPath) {
    try {
      return JSON.parse(readFileSync(keyPath, 'utf8')).client_email ?? 'service-account';
    } catch {
      throw new Error(
        'GOOGLE_APPLICATION_CREDENTIALS is set but the file can\'t be read. ' +
          'Fix the path, or remove it to use the gcloud login:\n' +
          '  Remove-Item Env:GOOGLE_APPLICATION_CREDENTIALS',
      );
    }
  }
  let token;
  try {
    token = (await applicationDefault().getAccessToken()).access_token;
  } catch {
    throw new Error(LOGIN_HELP);
  }
  // Google's own endpoint says which account the token belongs to.
  try {
    const res = await fetch('https://oauth2.googleapis.com/tokeninfo', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: `access_token=${encodeURIComponent(token)}`,
    });
    if (res.ok) {
      const info = await res.json();
      if (info.email) return info.email;
    }
  } catch {
    // Offline or blocked: still logged in, just no name for the log.
  }
  return 'gcloud-user';
}

export function openDb(project) {
  // With ADC (gcloud login) or the key file, Google's libraries find the
  // login themselves; the emulator needs none.
  const app = process.env.FIRESTORE_EMULATOR_HOST
    ? initializeApp({ projectId: project })
    : initializeApp({ credential: applicationDefault(), projectId: project });
  return getFirestore(app);
}

/** BR-40: every admin change is logged with who, what and when. */
export function logEntry(by, action, details) {
  return { by, action, ...details, at: FieldValue.serverTimestamp() };
}

/** Splits [items] into lists of at most [size]. */
export function chunks(items, size) {
  const out = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

/**
 * Writes [ops] ({ref, data}) in batches of at most 500 (Firestore's limit).
 * Callers put each adminLog entry in the same batch as the writes it
 * describes, so nothing is written without its log.
 */
export async function commitBatches(db, batches) {
  for (const ops of batches) {
    if (ops.length > 500) throw new Error('A batch can hold at most 500 writes.');
    const batch = db.batch();
    for (const op of ops) batch.set(op.ref, op.data);
    await batch.commit();
  }
}

/** Prints up to 20 lines, or all with --list. */
export function printSome(lines, args) {
  const shown = args.list ? lines : lines.slice(0, 20);
  for (const l of shown) console.log(`  ${l}`);
  if (shown.length < lines.length) {
    console.log(`  … and ${lines.length - shown.length} more (add --list to see all).`);
  }
}
