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
  const update = planReportStatus(report, 'fixed', at);

  assert.equal(update.from, 'new');
  assert.equal(update.to, 'fixed');
  assert.deepEqual(update.history, [previous, { status: 'fixed', at }]);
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
  assert.equal(reportStatusName('cant_reproduce'), 'Could not reproduce');
  assert.deepEqual(
    Object.keys(statusNotification('FK-0042', 'fixed', createdAt)).sort(),
    ['body', 'createdAt', 'kind', 'link', 'read', 'title'],
  );
});
