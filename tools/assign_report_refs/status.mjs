// BR-31: change a report's status, add {status, at, by} to its history and
// tell the owner (users/{uid}/notifications).
//
//   npm run report-status -- --project furkeeper-dev --report <id> --status fixed            (dry run)
//   npm run report-status -- --project furkeeper-dev --report <id> --status fixed --apply    (writes)
//
// Statuses: new, in_review, fixed, could_not_reproduce, closed. One
// transaction: the report, the notification and the adminLog entry (BR-40).
import { pathToFileURL } from 'node:url';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import {
  adminIdentity,
  logEntry,
  modeLine,
  openDb,
  parseArgs,
} from '../lib/admin.mjs';
import {
  assertReportStatus,
  notifyUid,
  planReportStatus,
  reportStatusName,
  statusNotification,
} from './plan.mjs';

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

/** The writes for one status change ({kind, ref, data}). */
export function statusWrites(db, reportId, data, status, at, by) {
  const update = planReportStatus(data, status, at, by);
  const writes = [
    {
      kind: 'update',
      ref: db.collection('reports').doc(reportId),
      data: { status: update.to, history: update.history },
    },
    {
      kind: 'set',
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'set_report_status', { reportId, from: update.from, to: update.to }),
    },
  ];
  const uid = notifyUid(data);
  if (uid) {
    writes.push({
      kind: 'set',
      ref: db.collection('users').doc(uid).collection('notifications').doc(),
      data: statusNotification(data.ref, status, FieldValue.serverTimestamp()),
    });
  }
  return { update, writes };
}

async function main() {
  const args = parseStatusArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  const db = openDb(args.project);
  const reportRef = db.collection('reports').doc(args.reportId);

  const run = async (tx) => {
    const snap = tx ? await tx.get(reportRef) : await reportRef.get();
    if (!snap.exists) throw new Error(`Report ${args.reportId} not found.`);
    const { update, writes } = statusWrites(
      db, args.reportId, snap.data(), args.status, Timestamp.now(), by,
    );
    if (tx) {
      for (const w of writes) {
        if (w.kind === 'update') tx.update(w.ref, w.data);
        else tx.set(w.ref, w.data);
      }
    }
    return { update, notify: writes.length === 3 };
  };

  const { update, notify } = args.apply ? await db.runTransaction(run) : await run(null);
  const line = `${args.reportId}: ${update.from ?? '(none)'} → ${update.to} ` +
    `(${reportStatusName(update.to)})${notify ? ', owner notified' : ', no owner to notify'}`;
  console.log(args.apply ? `Done: ${line}.` : `Would set ${line}. Dry run: nothing written.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
}
