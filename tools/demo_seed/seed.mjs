// Seeds a few sample pets and records into a test account, so Monday's CRUD
// check and the demo video have real-looking data. Laptop only.
//
//   npm run demo-seed -- --project furkeeper-dev --uid <uid>                 (dry run)
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --apply         (write)
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --today 2026-12-14 --apply
//   npm run demo-seed -- --project furkeeper-dev --uid <uid> --reset --apply  (remove)
//
// It only ever touches furkeeper-dev (it refuses any other project) and only
// the test account's own pets at the fixed "demo-*" ids: --reset deletes
// exactly those, nothing a person added. No photos (they live on the phone).
// Every write is a dry run unless --apply, and each one is logged in adminLog
// (BR-40): who, the action and the path only, never the sample contents.
import { pathToFileURL } from 'node:url';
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

function petRef(db, uid, petId) {
  return db.collection('users').doc(uid).collection('pets').doc(petId);
}

/** {ref,data} set-ops for the pets and records, each paired with an adminLog entry. */
function seedOps(db, uid, docs, by, todayText) {
  const ops = [];
  const log = (path) =>
    ops.push({
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'demo_seed', { uid, path, today: todayText }),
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
  return ops;
}

async function commitSets(db, ops) {
  for (const group of chunks(ops, 500)) {
    const batch = db.batch();
    for (const op of group) batch.set(op.ref, op.data);
    await batch.commit();
  }
}

/** The refs of every tool-created doc for [uid]: each demo pet's records, then the pet. */
async function findDemoRefs(db, uid) {
  const refs = [];
  for (const petId of DEMO_PET_IDS) {
    const ref = petRef(db, uid, petId);
    const records = await ref.collection('records').get();
    for (const doc of records.docs) refs.push(doc.ref);
    const pet = await ref.get();
    if (pet.exists) refs.push(ref);
  }
  return refs;
}

async function commitDeletes(db, refs, by, uid) {
  for (const group of chunks(refs, 499)) {
    const batch = db.batch();
    for (const ref of group) batch.delete(ref);
    batch.set(
      db.collection('adminLog').doc(),
      logEntry(by, 'demo_reset', { uid, removed: group.length }),
    );
    await batch.commit();
  }
}

async function runReset(db, args, by) {
  const refs = await findDemoRefs(db, args.uid);
  console.log(`${args.apply ? 'Removing' : 'Would remove'} ${refs.length} demo doc(s):`);
  const lines = refs.map((r) => r.path);
  for (const l of args.list ? lines : lines.slice(0, 20)) console.log(`  ${l}`);
  if (!args.list && lines.length > 20) {
    console.log(`  … and ${lines.length - 20} more (add --list to see all).`);
  }
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to remove.');
    return;
  }
  if (refs.length) await commitDeletes(db, refs, by, args.uid);
  console.log(`Done: removed ${refs.length} demo doc(s).`);
}

async function runSeed(db, args, by) {
  const today = args.today ? parseToday(args.today) : atMidnight(new Date());
  const todayText = isoDate(today);
  const docs = buildSeedDocs({ uid: args.uid, today });
  console.log(`Day used: ${todayText}.`);
  console.log(`${args.apply ? 'Writing' : 'Would write'} ${docs.pets.length} pet(s) and ${docs.records.length} record(s):`);
  for (const l of describe(docs)) console.log(`  ${l}`);
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to write.');
    return;
  }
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
