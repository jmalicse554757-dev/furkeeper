import { readFileSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Timestamp } from 'firebase-admin/firestore';
import { adminIdentity, logEntry, modeLine, openDb, parseArgs } from '../lib/admin.mjs';
import { checkGuide, parseGuide, planUpload, reviewedAtDate } from './lib.mjs';

const guidesDir = path.dirname(fileURLToPath(import.meta.url));

function uploadArgs(argv) {
  const rest = [];
  let only = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--only') {
      if (!argv[i + 1] || argv[i + 1].startsWith('--')) throw new Error('Pass a guide id after --only.');
      if (only !== null) throw new Error('Pass --only at most once.');
      only = argv[++i];
    } else {
      rest.push(argv[i]);
    }
  }
  return { args: parseArgs(rest), only };
}

function readGuides() {
  return readdirSync(guidesDir)
    .filter((name) => name.endsWith('.md') && name !== 'README.md')
    .sort()
    .map((name) => ({ fileName: name, ...parseGuide(name, readFileSync(path.join(guidesDir, name), 'utf8')) }));
}

function firestoreData(data) {
  return { ...data, reviewedAt: data.reviewedAt ? Timestamp.fromDate(reviewedAtDate(data.reviewedAt)) : '' };
}

async function main() {
  const { args, only } = uploadArgs(process.argv.slice(2));
  console.log(modeLine(args));

  let guides;
  try {
    guides = readGuides();
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
    return;
  }
  const invalid = guides
    .map((guide) => ({ fileName: guide.fileName, problems: checkGuide(guide) }))
    .filter(({ problems }) => problems.length);
  if (invalid.length) {
    for (const { fileName, problems } of invalid) {
      console.error(`${fileName}:`);
      for (const problem of problems) console.error(`  - ${problem}`);
    }
    process.exitCode = 1;
    return;
  }
  if (only && !guides.some((guide) => guide.guideId === only)) {
    console.error(`No guide found with id "${only}".`);
    process.exitCode = 1;
    return;
  }
  const selected = only ? guides.filter((guide) => guide.guideId === only) : guides;

  const by = await adminIdentity();
  const db = openDb(args.project);
  const existing = new Map();
  for (const guide of selected) {
    const snapshot = await db.collection('guides').doc(guide.guideId).get();
    existing.set(guide.guideId, snapshot.exists ? snapshot.data() : null);
  }

  const plan = planUpload(selected, existing);
  for (const item of plan) {
    console.log(`${item.guideId} · ${item.action} · version ${item.version} · ${item.reason}`);
  }
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to upload changes.');
    return;
  }

  for (const item of plan) {
    if (!['create', 'update', 'unpublish'].includes(item.action)) continue;
    const guide = selected.find((candidate) => candidate.guideId === item.guideId);
    const ref = db.collection('guides').doc(item.guideId);
    const batch = db.batch();
    const write = item.action === 'unpublish' ? { published: false } : firestoreData(guide.data);
    if (item.action === 'unpublish') batch.set(ref, write, { merge: true });
    else batch.set(ref, write);
    batch.set(db.collection('adminLog').doc(), logEntry(by, 'guides_seed', {
      guideId: item.guideId,
      op: item.action,
      version: item.version,
      published: item.action === 'unpublish' ? false : guide.data.published,
    }));
    await batch.commit();
    console.log(`  wrote ${item.guideId} (${item.action}) with adminLog.`);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
