import { pathToFileURL } from 'node:url';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import {
  adminIdentity,
  commitBatches,
  logEntry,
  modeLine,
  openDb,
  parseArgs,
} from '../lib/admin.mjs';
import { assertReportStatus, planReportStatus, statusNotification } from './plan.mjs';

export function parseStatusArgs(argv) {
  const commonArgs = [];
  let reportId = null;
  let status = null;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--report' || arg === '--status') {
      const value = argv[++i];
      if (!value || value.startsWith('--')) {
        throw new Error(`Pass a value after ${arg}.`);
      }
      if (arg === '--report') reportId = value;
      else status = value;
    } else {
      commonArgs.push(arg);
    }
  }

  const args = parseArgs(commonArgs);
  if (!reportId) throw new Error('Pass --report <id>.');
  if (!status) throw new Error('Pass --status <value>.');
  assertReportStatus(status);
  return { ...args, reportId, status };
}

async function main() {
  const args = parseStatusArgs(process.argv.slice(2));
  const by = await adminIdentity();
  const db = openDb(args.project);
  const reportRef = db.collection('reports').doc(args.reportId);
  const reportSnapshot = await reportRef.get();
  if (!reportSnapshot.exists) throw new Error(`Report ${args.reportId} not found.`);

  const data = reportSnapshot.data();
  const update = planReportStatus(data, args.status, Timestamp.now());
  const notificationRef = db
    .collection('users')
    .doc(data.uid)
    .collection('notifications')
    .doc();
  const ops = [
    {
      ref: reportRef,
      data: { ...data, status: update.to, history: update.history },
    },
    {
      ref: notificationRef,
      data: statusNotification(
        data.ref,
        args.status,
        FieldValue.serverTimestamp(),
      ),
    },
    {
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'set_report_status', {
        reportId: args.reportId,
        from: update.from,
        to: update.to,
      }),
    },
  ];

  console.log(modeLine(args));
  if (args.apply) {
    await commitBatches(db, [ops]);
    console.log(`Set ${args.reportId} status: ${update.from ?? '(missing)'} → ${update.to}.`);
  } else {
    console.log(`Would set ${args.reportId} status: ${update.from ?? '(missing)'} → ${update.to}.`);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
