import { pathToFileURL } from 'node:url';
import { FieldValue } from 'firebase-admin/firestore';
import {
  adminIdentity,
  commitBatches,
  logEntry,
  modeLine,
  openDb,
  parseArgs,
  printSome,
} from '../lib/admin.mjs';
import { planReportRefs, receivedNotification } from './plan.mjs';

const REPORTS_PER_BATCH = 166;

export { planReportRefs } from './plan.mjs';

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const by = await adminIdentity();
  const db = openDb(args.project);
  const reportCollection = db.collection('reports');
  const counterRef = db.collection('counters').doc('reportRefs');
  const [reportSnapshot, counterSnapshot] = await Promise.all([
    reportCollection.get(),
    counterRef.get(),
  ]);
  const dataById = new Map(reportSnapshot.docs.map((doc) => [doc.id, doc.data()]));
  const reports = reportSnapshot.docs.map((doc) => ({
    ...doc.data(),
    id: doc.id,
  }));
  const counter = counterSnapshot.exists ? counterSnapshot.data() : null;
  const plan = planReportRefs(reports, counter);

  console.log(modeLine(args));
  if (plan.assignments.length === 0) {
    console.log('No reports need reference numbers.');
    return;
  }
  printSome(
    plan.assignments.map(({ reportId, ref }) => `${reportId} → ${ref}`),
    args,
  );
  console.log(`${plan.assignments.length} report reference(s) planned.`);
  if (!args.apply) return;

  const batches = [];
  for (let i = 0; i < plan.assignments.length; i += REPORTS_PER_BATCH) {
    const assignments = plan.assignments.slice(i, i + REPORTS_PER_BATCH);
    const ops = [];
    for (const assignment of assignments) {
      const reportData = dataById.get(assignment.reportId);
      const reportRef = reportCollection.doc(assignment.reportId);
      ops.push({ ref: reportRef, data: { ...reportData, ref: assignment.ref } });

      const notificationRef = db
        .collection('users')
        .doc(reportData.uid)
        .collection('notifications')
        .doc();
      ops.push({
        ref: notificationRef,
        data: receivedNotification(
          assignment.ref,
          FieldValue.serverTimestamp(),
        ),
      });
      ops.push({
        ref: db.collection('adminLog').doc(),
        data: logEntry(by, 'assign_report_ref', {
          reportId: assignment.reportId,
          ref: assignment.ref,
        }),
      });
    }
    // Advance the counter atomically with the references in this batch.
    ops.push({ ref: counterRef, data: { next: assignments.at(-1).number + 1 } });
    batches.push(ops);
  }

  await commitBatches(db, batches);
  console.log(`Assigned ${plan.assignments.length} report reference(s).`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
