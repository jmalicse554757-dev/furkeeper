// BR-24 report: clinics with 3 or more "Report wrong info" flags, for a
// re-check. Read-only (no Cloud Functions on Spark). After calling the
// clinic, update the outreach tracker and run load_verified_clinics again.
//
//   npm run clinic-flags -- --project furkeeper-dev
import { pathToFileURL } from 'node:url';
import { adminIdentity, openDb, parseArgs } from '../lib/admin.mjs';

export const RECHECK_AT = 3;

/** flags [{clinicId, reason}] → [{clinicId, count, reasons}] with ≥ 3. */
export function needsRecheck(flags) {
  const by = new Map();
  for (const f of flags) {
    const e = by.get(f.clinicId) ?? { clinicId: f.clinicId, count: 0, reasons: {} };
    e.count++;
    e.reasons[f.reason] = (e.reasons[f.reason] ?? 0) + 1;
    by.set(f.clinicId, e);
  }
  return [...by.values()].filter((e) => e.count >= RECHECK_AT).sort((a, b) => b.count - a.count);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  await adminIdentity(); // checks the login first (read-only script)
  const db = openDb(args.project);
  const snap = await db.collectionGroup('flags').get();
  // Only clinic flags; reporter uids are never printed.
  const flags = snap.docs
    .filter((d) => d.ref.parent.parent?.parent.id === 'clinics')
    .map((d) => ({ clinicId: d.ref.parent.parent.id, reason: d.get('reason') }));
  const list = needsRecheck(flags);
  if (!list.length) {
    console.log(`No clinic has ${RECHECK_AT} or more reports.`);
    return;
  }
  for (const e of list) {
    const c = await db.collection('clinics').doc(e.clinicId).get();
    console.log(`${e.count} reports · ${c.get('name') ?? e.clinicId} (${e.clinicId}) · ${JSON.stringify(e.reasons)}`);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
