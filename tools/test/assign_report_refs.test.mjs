import test from 'node:test';
import assert from 'node:assert/strict';

import {
  assertReportStatus,
  counterStart,
  formatReportRef,
  planReportRefs,
  planReportStatus,
  receivedNotification,
  reportStatusName,
  statusNotification,
} from '../assign_report_refs/plan.mjs';
import { chunkWrites, REPORTS_PER_CHUNK } from '../assign_report_refs/assign.mjs';
import { parseStatusArgs, statusWrites } from '../assign_report_refs/status.mjs';

/** Enough of Firestore to build writes: refs with a path. */
const fakeDb = {
  collection: (name, parent = '') => ({
    doc: (id = 'auto') => {
      const path = `${parent}${name}/${id}`;
      return { id, path, collection: (sub) => fakeDb.collection(sub, `${path}/`) };
    },
  }),
};

test('references are assigned oldest first, with stable id order for ties', () => {
  const plan = planReportRefs(
    [
      { id: 'newer', createdAt: new Date('2026-02-02T00:00:00Z') },
      { id: 'same-b', createdAt: new Date('2026-02-01T00:00:00Z') },
      { id: 'same-a', createdAt: new Date('2026-02-01T00:00:00Z') },
      { id: 'older', createdAt: new Date('2026-01-01T00:00:00Z') },
    ],
    { next: 41 },
  );

  assert.deepEqual(
    plan.assignments.map(({ reportId, ref }) => [reportId, ref]),
    [
      ['older', 'FK-0041'],
      ['same-a', 'FK-0042'],
      ['same-b', 'FK-0043'],
      ['newer', 'FK-0044'],
    ],
  );
  assert.equal(plan.next, 45);
});

test('references are padded to four digits and grow past 9999', () => {
  assert.equal(formatReportRef(1), 'FK-0001');
  assert.equal(formatReportRef(42), 'FK-0042');
  assert.equal(formatReportRef(9999), 'FK-9999');
  assert.equal(formatReportRef(10000), 'FK-10000');
});

test('a missing counter or next field starts at one', () => {
  assert.equal(counterStart(null), 1);
  assert.equal(counterStart({}), 1);
  assert.deepEqual(
    planReportRefs([{ id: 'r1', createdAt: new Date(0) }], null).assignments,
    [{ reportId: 'r1', number: 1, ref: 'FK-0001' }],
  );
});

test('reports with an existing reference are skipped', () => {
  const plan = planReportRefs(
    [
      { id: 'assigned', ref: 'FK-0009', createdAt: new Date(0) },
      { id: 'missing-ref', createdAt: new Date(1) },
    ],
    { next: 10 },
  );

  assert.deepEqual(plan.assignments, [
    { reportId: 'missing-ref', number: 10, ref: 'FK-0010' },
  ]);
  assert.equal(plan.next, 11);
});

test('unknown statuses and missing reports are refused', () => {
  assert.throws(() => assertReportStatus('unknown'), /Unknown report status: unknown/);
  assert.throws(() => planReportStatus(null, 'fixed', new Date()), /Report not found/);
});

test('status changes append an entry without mutating existing history', () => {
  const at = new Date('2026-11-23T08:00:00Z');
  const previous = { status: 'new', at: new Date('2026-11-20T08:00:00Z') };
  const report = { status: 'new', history: [previous] };
  const update = planReportStatus(report, 'fixed', at, 'admin@example.com');

  assert.equal(update.from, 'new');
  assert.equal(update.to, 'fixed');
  assert.deepEqual(update.history, [previous, { status: 'fixed', at, by: 'admin@example.com' }]);
  assert.deepEqual(report.history, [previous]);
});

test('notifications contain reference text and readable status names', () => {
  const createdAt = new Date('2026-11-23T08:00:00Z');
  assert.equal(
    receivedNotification('FK-0042', createdAt).body,
    'Your report FK-0042 was received',
  );
  assert.equal(
    statusNotification('FK-0042', 'fixed', createdAt).body,
    'Your report FK-0042 is now Fixed',
  );
  assert.equal(reportStatusName('could_not_reproduce'), 'Could not reproduce');
  assert.deepEqual(
    Object.keys(statusNotification('FK-0042', 'fixed', createdAt)).sort(),
    ['body', 'createdAt', 'kind', 'link', 'read', 'title'],
  );
});

test('BR-31 status values', () => {
  for (const s of ['new', 'in_review', 'fixed', 'could_not_reproduce', 'closed']) assertReportStatus(s);
  assert.throws(() => assertReportStatus('cant_reproduce'), /Unknown/);
});

test('a chunk numbers only reports still without a ref; the counter moves with them', () => {
  const { writes, assigned } = chunkWrites(fakeDb, [
    { id: 'a', data: { uid: 'u1', status: 'new' } },
    { id: 'b', data: { uid: 'u2', ref: 'FK-0007' } }, // numbered by another run meanwhile
    { id: 'gone', data: null },
    { id: 'c', data: { uid: 'deleted' } }, // erased account: no notification
  ], { next: 8 }, 'admin@example.com');
  assert.deepEqual(assigned, [{ reportId: 'a', ref: 'FK-0008' }, { reportId: 'c', ref: 'FK-0009' }]);
  assert.deepEqual(writes.map((w) => `${w.kind} ${w.ref.path}`), [
    'update reports/a', 'set users/u1/notifications/auto', 'set adminLog/auto',
    'update reports/c', 'set adminLog/auto',
    'set counters/reportRefs',
  ]);
  assert.deepEqual(writes[0].data, { ref: 'FK-0008' }); // only the ref field, never the whole report
  assert.equal(writes.at(-1).data.next, 10);
  assert.equal(writes[2].data.action, 'assign_report_ref');
});

test('a full chunk stays within 500 writes; nothing to do = no counter write', () => {
  const reports = Array.from({ length: REPORTS_PER_CHUNK }, (_, i) => ({ id: `r${i}`, data: { uid: `u${i}` } }));
  assert.ok(chunkWrites(fakeDb, reports, null, 'x').writes.length <= 500);
  assert.deepEqual(chunkWrites(fakeDb, [{ id: 'a', data: { ref: 'FK-0001' } }], null, 'x').writes, []);
});

test('status change: field update + history with by + adminLog + owner notification', () => {
  const at = new Date('2026-11-23T08:00:00Z');
  const { update, writes } = statusWrites(fakeDb, 'r1', { uid: 'u1', ref: 'FK-0042', status: 'new', history: [] }, 'fixed', at, 'admin@example.com');
  assert.deepEqual(update.history, [{ status: 'fixed', at, by: 'admin@example.com' }]);
  assert.deepEqual(writes.map((w) => `${w.kind} ${w.ref.path}`), [
    'update reports/r1', 'set adminLog/auto', 'set users/u1/notifications/auto',
  ]);
  assert.deepEqual(Object.keys(writes[0].data).sort(), ['history', 'status']);
  assert.deepEqual(writes[1].data.from, 'new');
  assert.equal(writes[2].data.body, 'Your report FK-0042 is now Fixed');
  assert.equal(writes[2].data.read, false);
  assert.equal(writes[2].data.link, '/my-reports');
});

test('status: same status refused; erased owner not notified; bad args refused', () => {
  assert.throws(() => statusWrites(fakeDb, 'r1', { status: 'fixed' }, 'fixed', new Date(), 'x'), /already Fixed/);
  assert.equal(statusWrites(fakeDb, 'r1', { uid: 'deleted', status: 'new' }, 'closed', new Date(), 'x').writes.length, 2);
  assert.throws(() => parseStatusArgs(['--project', 'furkeeper-dev', '--report', 'r1', '--status', 'done']), /Unknown/);
  assert.throws(() => parseStatusArgs(['--project', 'furkeeper-dev', '--status', 'fixed']), /--report/);
  assert.equal(parseStatusArgs(['--project', 'furkeeper-dev', '--report', 'r1', '--status', 'fixed']).apply, false);
});
