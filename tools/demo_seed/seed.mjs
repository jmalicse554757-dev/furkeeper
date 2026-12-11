// Seeds a few sample pets and records into a test account, so Monday's CRUD
// check and the demo video have real-looking data. Laptop only.
//
//   npm run demo-seed -- --project furkeeper-dev --uid <uid>                 (dry run)
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --apply         (write)
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --today 2026-12-14 --apply
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --reset --apply  (remove)
//
// It only ever touches furkeeper-dev (it refuses any other project) and only
// the test account's own pets at the fixed "DEMO…" ids: --reset deletes
// exactly those, nothing a person added. No photos (they live on the phone).
// Like the app's add-pet batch (BR-07), it moves users/{uid}.petCount and
// lastPetId so Profile shows the right count and the app can delete a demo
// pet; --reset moves them back. Every write is a dry run unless --apply, and
// each one is logged in adminLog (BR-40): who, the action and the path only,
// never the sample contents.
import { pathToFileURL } from 'node:url';
import { FieldValue } from 'firebase-admin/firestore';
import {
  adminIdentity,
  chunks,
  logEntry,
  openDb,
} from '../lib/admin.mjs';
import {
  DEMO_PET_IDS,
  atMidnight,
  buildSeedDocs,
  describe,
  isoDate,
  parseToday,
} from './plan.mjs';

const PROJECT = 'furkeeper-dev';
const MAX_PETS = 20; // BR-07

/**
 * Guards a seed write. Refuses when the demo pets are already there so a
 * second --apply can't add another copy and push petCount up again (run
 * --reset first). Also keeps the account within the 20-pet limit (BR-07).
 */
export function ensureCanSeed({ demoPetsExist, currentPetCount, adding, max = MAX_PETS }) {
  if (demoPetsExist) {
    throw new Error('Demo pets already exist, run --reset first.');
  }
  if (currentPetCount + adding > max) {
    throw new Error(
      `The account already has ${currentPetCount} pet(s); adding ${adding} would pass the ` +
        `${max}-pet limit (BR-07). Remove some pets, or use a fresh test account.`,
    );
  }
}

export function parseArgs(argv) {
  const args = { apply: false, project: null, uid: null, today: null, reset: false, list: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--apply') args.apply = true;
    else if (a === '--dry-run') args.apply = false;
    else if (a === '--reset') args.reset = true;
    else if (a === '--list') args.list = true;
    else if (a === '--project') args.project = argv[++i];
    else if (a === '--uid') args.uid = argv[++i];
    else if (a === '--today') args.today = argv[++i];
    else throw new Error(`Unknown option: ${a}`);
  }
  if (args.project !== PROJECT) {
    throw new Error(`This tool only runs on ${PROJECT}. Pass --project ${PROJECT}.`);
  }
  if (!args.uid) throw new Error('Pass --uid <the test account uid>.');
  return args;
}

function modeLine(args) {
  const what = args.reset ? 'removing demo data from' : 'writing to';
  return args.apply
    ? `APPLY: ${what} ${args.project}.`
    : `DRY RUN on ${args.project}: nothing is written. Add --apply to write.`;
}

function userRef(db, uid) {
  return db.collection('users').doc(uid);
}

function petRef(db, uid, petId) {
  return userRef(db, uid).collection('pets').doc(petId);
}

/** The signed-up user doc, or a clear error if the account has none yet. */
async function requireUser(db, uid) {
  const snap = await userRef(db, uid).get();
  if (!snap.exists) {
    throw new Error(
      `No user doc for ${uid}. Sign in once in the app so the account exists, then run this again.`,
    );
  }
  return snap;
}

/**
 * {ref,data[,merge]} set-ops for the pets, records and the user counter, each
 * paired with an adminLog entry. [lastPetId] is the last demo pet; the counter
 * moves +[docs.pets.length] and points at it, like the app's add-pet batch.
 */
function seedOps(db, uid, docs, by, todayText) {
  const ops = [];
  const log = (path, action = 'demo_seed') =>
    ops.push({
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, action, { uid, path, today: todayText }),
    });
  for (const pet of docs.pets) {
    const ref = petRef(db, uid, pet.id);
    ops.push({ ref, data: pet.data });
    log(ref.path);
  }
  for (const rec of docs.records) {
    const ref = petRef(db, uid, rec.petId).collection('records').doc(rec.id);
    ops.push({ ref, data: rec.data });
    log(ref.path);
  }
  const last = docs.pets[docs.pets.length - 1];
  const ref = userRef(db, uid);
  ops.push({
    ref,
    data: { petCount: FieldValue.increment(docs.pets.length), lastPetId: last.id },
    merge: true,
  });
  log(ref.path);
  return ops;
}

async function commitSets(db, ops) {
  for (const group of chunks(ops, 500)) {
    const batch = db.batch();
    for (const op of group) batch.set(op.ref, op.data, op.merge ? { merge: true } : {});
    await batch.commit();
  }
}

/** The demo pets that exist for [uid], and all of their record refs. */
async function findDemo(db, uid) {
  const petRefs = [];
  const recordRefs = [];
  for (const petId of DEMO_PET_IDS) {
    const ref = petRef(db, uid, petId);
    const records = await ref.collection('records').get();
    for (const doc of records.docs) recordRefs.push(doc.ref);
    const pet = await ref.get();
    if (pet.exists) petRefs.push(ref);
  }
  return { petRefs, recordRefs };
}

/**
 * Deletes [recordRefs] then [petRefs], and moves the user counter back
 * (-petRefs.length, lastPetId = the last removed pet), all logged. The
 * counter change rides in the same batch as the last deletes.
 */
async function commitDeletes(db, uid, { petRefs, recordRefs }, by) {
  const deletes = [...recordRefs, ...petRefs];
  const groups = chunks(deletes, 450);
  if (!groups.length) groups.push([]);
  for (let i = 0; i < groups.length; i++) {
    const batch = db.batch();
    for (const ref of groups[i]) batch.delete(ref);
    const last = i === groups.length - 1;
    if (last && petRefs.length) {
      batch.set(
        userRef(db, uid),
        {
          petCount: FieldValue.increment(-petRefs.length),
          lastPetId: petRefs[petRefs.length - 1].id,
        },
        { merge: true },
      );
    }
    batch.set(
      db.collection('adminLog').doc(),
      logEntry(by, 'demo_reset', { uid, removedPets: last ? petRefs.length : 0, removed: groups[i].length }),
    );
    await batch.commit();
  }
}

async function runReset(db, args, by) {
  const found = await findDemo(db, args.uid);
  const paths = [...found.recordRefs, ...found.petRefs].map((r) => r.path);
  console.log(
    `${args.apply ? 'Removing' : 'Would remove'} ${found.petRefs.length} demo pet(s) ` +
      `and ${found.recordRefs.length} record(s); user petCount -${found.petRefs.length}:`,
  );
  for (const l of args.list ? paths : paths.slice(0, 20)) console.log(`  ${l}`);
  if (!args.list && paths.length > 20) {
    console.log(`  … and ${paths.length - 20} more (add --list to see all).`);
  }
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to remove.');
    return;
  }
  await requireUser(db, args.uid);
  await commitDeletes(db, args.uid, found, by);
  console.log(`Done: removed ${found.petRefs.length} pet(s) and ${found.recordRefs.length} record(s).`);
}

async function runSeed(db, args, by) {
  const today = args.today ? parseToday(args.today) : atMidnight(new Date());
  const todayText = isoDate(today);
  const docs = buildSeedDocs({ uid: args.uid, today });
  console.log(`Day used: ${todayText}.`);
  console.log(
    `${args.apply ? 'Writing' : 'Would write'} ${docs.pets.length} pet(s) and ` +
      `${docs.records.length} record(s); user petCount +${docs.pets.length}:`,
  );
  for (const l of describe(docs)) console.log(`  ${l}`);
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to write.');
    return;
  }
  const user = await requireUser(db, args.uid);
  const existing = await findDemo(db, args.uid);
  ensureCanSeed({
    demoPetsExist: existing.petRefs.length > 0,
    currentPetCount: user.get('petCount') ?? 0,
    adding: docs.pets.length,
  });
  await commitSets(db, seedOps(db, args.uid, docs, by, todayText));
  console.log('Done.');
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  const db = openDb(args.project);
  if (args.reset) await runReset(db, args, by);
  else await runSeed(db, args, by);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
