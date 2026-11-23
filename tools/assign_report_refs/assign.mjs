// BR-31: give every report without a reference the next FK number
// (FK-0001…), oldest first, and tell the owner (users/{uid}/notifications).
//
//   npm run report-refs -- --project furkeeper-dev            (dry run)
//   npm run report-refs -- --project furkeeper-dev --apply    (writes)
//
// No duplicates, even if two runs overlap: each chunk is one transaction that
// re-reads the counter (counters/reportRefs.next) and the reports, numbers only
// the ones still without a ref, and moves the counter in the same write.
// Every assigned ref has an adminLog entry in that transaction (BR-40).
import { pathToFileURL } from 'node:url';
import { FieldValue } from 'firebase-admin/firestore';
import {
  adminIdentity,
  chunks,
  logEntry,
  modeLine,
  openDb,
  parseArgs,
  printSome,
} from '../lib/admin.mjs';
import { counterStart, formatReportRef, notifyUid, planReportRefs, receivedNotification } from './plan.mjs';

/** 166 reports × (ref + notification + adminLog) + counter = 499 writes. */
export const REPORTS_PER_CHUNK = 166;

export { planReportRefs } from './plan.mjs';

/**
 * Inside one transaction: [reports] = {id, data} re-read now, in plan order.
 * Returns the writes ({kind, ref, data}) and the new counter value.
 */
export function chunkWrites(db, reports, counter, by) {
  let number = counterStart(counter);
  const writes = [];
  const assigned = [];
  for (const { id, data } of reports) {
    if (!data || data.ref) continue; // deleted, or numbered by another run
    const ref = formatReportRef(number++);
    assigned.push({ reportId: id, ref });
    writes.push({ kind: 'update', ref: db.collection('reports').doc(id), data: { ref } });
    const uid = notifyUid(data);
    if (uid) {
      writes.push({
        kind: 'set',
        ref: db.collection('users').doc(uid).collection('notifications').doc(),
        data: receivedNotification(ref, FieldValue.serverTimestamp()),
      });
    }
    writes.push({
      kind: 'set',
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'assign_report_ref', { reportId: id, ref }),
    });
  }
  if (assigned.length) {
    writes.push({
      kind: 'set',
      ref: db.collection('counters').doc('reportRefs'),
      data: { next: number },
    });
  }
  return { writes, assigned };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  const db = openDb(args.project);
  const counterRef = db.collection('counters').doc('reportRefs');
  const [reportSnapshot, counterSnapshot] = await Promise.all([
    db.collection('reports').get(),
    counterRef.get(),
  ]);
  const reports = reportSnapshot.docs.map((doc) => ({ ...doc.data(), id: doc.id }));
  const plan = planReportRefs(reports, counterSnapshot.exists ? counterSnapshot.data() : null);

  if (plan.assignments.length === 0) {
    console.log('No reports need reference numbers.');
    return;
  }
  const n = plan.assignments.length;
  console.log(
    `${args.apply ? 'Assigning' : 'Would assign'} ${n} reference(s) + up to ${n} owner ` +
      `notification(s) + ${n} adminLog entries (by ${by}).`,
  );
  if (!args.apply) {
    printSome(plan.assignments.map(({ reportId, ref }) => `${reportId} → ${ref}`), args);
    console.log('Dry run: nothing written. Run again with --apply to write.');
    return;
  }

  let done = 0;
  for (const part of chunks(plan.assignments.map((a) => a.reportId), REPORTS_PER_CHUNK)) {
    const assigned = await db.runTransaction(async (tx) => {
      const counter = await tx.get(counterRef);
      const snaps = await tx.getAll(...part.map((id) => db.collection('reports').doc(id)));
      const { writes, assigned } = chunkWrites(
        db,
        snaps.map((d) => ({ id: d.id, data: d.exists ? d.data() : null })),
        counter.exists ? counter.data() : null,
        by,
      );
      for (const w of writes) {
        if (w.kind === 'update') tx.update(w.ref, w.data);
        else tx.set(w.ref, w.data);
      }
      return assigned;
    });
    done += assigned.length;
    for (const a of assigned) console.log(`  ${a.reportId} → ${a.ref}`);
  }
  console.log(`Done: assigned ${done} reference(s).`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
