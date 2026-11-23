/** Report statuses accepted by the admin status command. */
export const REPORT_STATUSES = Object.freeze([
  'new',
  'in_review',
  'fixed',
  'could_not_reproduce',
  'closed',
]);

const STATUS_NAMES = Object.freeze({
  new: 'New',
  in_review: 'In review',
  fixed: 'Fixed',
  could_not_reproduce: 'Could not reproduce',
  closed: 'Closed',
});

/** Format a positive report number with at least four digits. */
export function formatReportRef(number) {
  if (!Number.isSafeInteger(number) || number < 1) {
    throw new Error('The next report reference number must be a positive integer.');
  }
  return `FK-${String(number).padStart(4, '0')}`;
}

/** Read the next number, treating a missing counter or field as 1. */
export function counterStart(counter) {
  const next = counter?.next ?? 1;
  if (!Number.isSafeInteger(next) || next < 1) {
    throw new Error('The report reference counter must be a positive integer.');
  }
  return next;
}

function createdAtMillis(value) {
  if (value instanceof Date) return value.getTime();
  if (value && typeof value.toMillis === 'function') return value.toMillis();
  if (typeof value === 'number') return value;
  return 0;
}

/** Plan references for unnumbered reports, oldest first. */
export function planReportRefs(reports, counter) {
  let number = counterStart(counter);
  const unnumbered = reports
    .filter((report) => !report.ref)
    .slice()
    .sort((a, b) => {
      const byCreated = createdAtMillis(a.createdAt) - createdAtMillis(b.createdAt);
      return byCreated || String(a.id).localeCompare(String(b.id));
    });

  const assignments = unnumbered.map((report) => {
    const current = number++;
    return { reportId: report.id, number: current, ref: formatReportRef(current) };
  });
  return { assignments, next: number };
}

export function assertReportStatus(status) {
  if (!REPORT_STATUSES.includes(status)) {
    throw new Error(`Unknown report status: ${status}`);
  }
  return status;
}

export function reportStatusName(status) {
  assertReportStatus(status);
  return STATUS_NAMES[status];
}

/**
 * Return a status/history update without mutating the existing report.
 * History entries are {status, at, by} (BR-31). Setting the same status
 * again is refused (no duplicate notification).
 */
export function planReportStatus(report, status, at, by) {
  if (!report) throw new Error('Report not found.');
  assertReportStatus(status);
  if (report.status === status) {
    throw new Error(`The report is already ${reportStatusName(status)}.`);
  }
  const history = Array.isArray(report.history) ? report.history : [];
  return {
    from: report.status ?? null,
    to: status,
    history: [...history, { status, at, by }],
  };
}

/**
 * The owner to notify, or null: reports of erased accounts have uid
 * "deleted" (purge_deleted, Master Plan 16.1) and get no notification.
 */
export function notifyUid(report) {
  const uid = report?.uid;
  return typeof uid === 'string' && uid && uid !== 'deleted' ? uid : null;
}

export function receivedNotification(ref, createdAt) {
  return {
    kind: 'update',
    title: 'Report received',
    body: `Your report ${ref} was received`,
    link: '/my-reports',
    read: false,
    createdAt,
  };
}

export function statusNotification(ref, status, createdAt) {
  const name = reportStatusName(status);
  return {
    kind: 'update',
    title: 'Report updated',
    body: ref ? `Your report ${ref} is now ${name}` : `Your report is now ${name}`,
    link: '/my-reports',
    read: false,
    createdAt,
  };
}
