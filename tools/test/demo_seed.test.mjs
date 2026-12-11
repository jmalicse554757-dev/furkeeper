import test from 'node:test';
import assert from 'node:assert/strict';

import {
  DEMO_PET_IDS,
  DEMO_SEEDS,
  addDays,
  addMonths,
  addYears,
  atMidnight,
  buildSeedDocs,
  demoPetId,
  describe,
  parseToday,
} from '../demo_seed/plan.mjs';
import { ensureCanSeed, parseArgs } from '../demo_seed/seed.mjs';

const TODAY = new Date(2026, 11, 14); // Dec 14, 2026 (local midnight)

// The app's Firestore shapes (firestore.rules validPet / validRecord).
const PET_KEYS = new Set([
  'name', 'species', 'breed', 'motherBreed', 'fatherBreed', 'sex', 'birthday',
  'weightKg', 'allergies', 'passedAway', 'passedAwayAt', 'createdAt', 'updatedAt',
]);
const RECORD_KEYS = new Set([
  'type', 'title', 'dateGiven', 'nextDue', 'product', 'lotNo', 'clinicName',
  'vetName', 'notes', 'weightKg', 'remind', 'doneAt', 'suggested',
  'createdAt', 'updatedAt',
]);
const RECORD_TYPES = new Set([
  'vaccine', 'deworming', 'flea_tick', 'heartworm', 'medication', 'vet_visit', 'weight',
]);

function sameDay(a, b) {
  return a.getFullYear() === b.getFullYear()
    && a.getMonth() === b.getMonth()
    && a.getDate() === b.getDate();
}

test('parseToday reads a real date and rejects bad input', () => {
  assert.ok(sameDay(parseToday('2026-12-14'), TODAY));
  assert.throws(() => parseToday('2026-13-01'), /not a real date/);
  assert.throws(() => parseToday('12/14/2026'), /YYYY-MM-DD/);
  assert.throws(() => parseToday(undefined), /YYYY-MM-DD/);
});

test('date helpers shift and clamp to the month end', () => {
  assert.ok(sameDay(addDays(TODAY, 3), new Date(2026, 11, 17)));
  assert.ok(sameDay(addYears(TODAY, -2), new Date(2024, 11, 14)));
  assert.ok(sameDay(addMonths(TODAY, -5), new Date(2026, 6, 14)));
  // Jan 31 minus one month lands on the last day of February, not Mar 3.
  assert.ok(sameDay(addMonths(new Date(2027, 0, 31), -1), new Date(2026, 11, 31)));
  assert.ok(sameDay(addMonths(new Date(2027, 2, 31), -1), new Date(2027, 1, 28)));
});

test('buildSeedDocs needs a uid', () => {
  assert.throws(() => buildSeedDocs({ uid: '', today: TODAY }), /uid/);
});

test('demoPetId is a deterministic 20-char id that passes isPetId', () => {
  // Must match firestore.rules isPetId: ^[A-Za-z0-9]{20}$ (lastPetId relies
  // on it). Deterministic, so --reset finds the same docs.
  for (const seed of DEMO_SEEDS) {
    const id = demoPetId(seed);
    assert.match(id, /^[A-Za-z0-9]{20}$/, `id shape: ${seed}`);
    assert.ok(id.startsWith('DEMO'), `tag prefix: ${seed}`);
    assert.equal(id, demoPetId(seed), 'stable across calls');
  }
  assert.equal(new Set(DEMO_PET_IDS).size, 3, 'the three ids are distinct');
});

test('buildSeedDocs makes the three demo pets at the derived ids', () => {
  const { pets } = buildSeedDocs({ uid: 'u1', today: TODAY });
  assert.deepEqual(pets.map((p) => p.id), DEMO_PET_IDS);
  for (const p of pets) {
    assert.ok([...Object.keys(p.data)].every((k) => PET_KEYS.has(k)), `pet keys: ${p.id}`);
    assert.ok(![...Object.keys(p.data)].includes('tag'), 'no extra tag field (validPet)');
    assert.equal(typeof p.data.name, 'string');
    assert.ok(['dog', 'cat'].includes(p.data.species));
    assert.equal(p.data.passedAway, false);
    assert.ok(p.data.birthday instanceof Date);
  }
  const rex = pets.find((p) => p.id === demoPetId('rex'));
  assert.ok(sameDay(rex.data.birthday, addYears(TODAY, -2)), 'Rex birthday = today 2y ago');
  const luna = pets.find((p) => p.id === demoPetId('luna'));
  assert.ok(sameDay(luna.data.birthday, addMonths(TODAY, -5)), 'Luna born 5 months ago');
});

test('every record matches the app shape and the due-date rules', () => {
  const t = atMidnight(TODAY);
  const { records } = buildSeedDocs({ uid: 'u1', today: TODAY });
  for (const { data } of records) {
    assert.ok([...Object.keys(data)].every((k) => RECORD_KEYS.has(k)), `record keys: ${data.title}`);
    assert.ok(RECORD_TYPES.has(data.type), `type: ${data.type}`);
    assert.ok(data.title.trim().length >= 1 && data.title.length <= 60);
    assert.ok(data.dateGiven instanceof Date);
    assert.ok(data.dateGiven <= t, `dateGiven not in the future: ${data.title}`);
    if ('nextDue' in data) {
      assert.ok(data.nextDue > data.dateGiven, `nextDue > dateGiven: ${data.title}`); // BR-12
      assert.deepEqual(data.remind, { d3: true, d1: true, d0: true });
    } else {
      assert.ok(!('remind' in data), `no remind without nextDue: ${data.title}`);
    }
    if (data.type === 'weight') assert.equal(typeof data.weightKg, 'number');
    if ('suggested' in data) {
      assert.equal(data.suggested, true);
      assert.ok('nextDue' in data, 'a suggested record has a due date'); // BR-43
    }
  }
});

test('the full-history pet covers every type and all four due states', () => {
  const t = atMidnight(TODAY);
  const { records } = buildSeedDocs({ uid: 'u1', today: TODAY });
  const max = records.filter((r) => r.petId === demoPetId('max')).map((r) => r.data);
  assert.deepEqual(
    new Set(max.map((r) => r.type)),
    RECORD_TYPES,
    'Max has one of every record type',
  );
  const due = max.filter((r) => 'nextDue' in r);
  assert.ok(due.some((r) => sameDay(r.nextDue, t)), 'one due today');
  assert.ok(due.some((r) => sameDay(r.nextDue, addDays(t, 3))), 'one due in 3 days');
  assert.ok(due.some((r) => r.nextDue < t), 'one overdue');
  assert.ok(max.some((r) => r.suggested === true), 'one suggested');
});

test('pets carry paired weights for the "since last birthday/month" rows', () => {
  const { records } = buildSeedDocs({ uid: 'u1', today: TODAY });
  for (const petId of [demoPetId('rex'), demoPetId('luna')]) {
    const weights = records.filter((r) => r.petId === petId && r.data.type === 'weight');
    assert.ok(weights.length >= 2, `${petId} has two or more weights`);
  }
});

test('describe lists each pet with its record count', () => {
  const docs = buildSeedDocs({ uid: 'u1', today: TODAY });
  const lines = describe(docs);
  assert.equal(lines.length, 3);
  assert.match(lines[0], /^pet Rex \(dog, DEMO[a-f0-9]{16}\) \+ \d+ record/);
});

test('parseArgs refuses any project but furkeeper-dev', () => {
  assert.throws(() => parseArgs(['--project', 'furkeeper-prod', '--uid', 'u1']), /only runs on furkeeper-dev/);
  assert.throws(() => parseArgs(['--uid', 'u1']), /only runs on furkeeper-dev/);
});

test('parseArgs requires a uid and reads the flags', () => {
  assert.throws(() => parseArgs(['--project', 'furkeeper-dev']), /--uid/);
  const args = parseArgs(['--project', 'furkeeper-dev', '--uid', 'u1', '--today', '2026-12-14', '--apply']);
  assert.deepEqual(args, {
    apply: true, project: 'furkeeper-dev', uid: 'u1', today: '2026-12-14', reset: false, list: false,
  });
  const reset = parseArgs(['--project', 'furkeeper-dev', '--uid', 'u1', '--reset']);
  assert.equal(reset.reset, true);
  assert.equal(reset.apply, false);
});

test('parseArgs rejects unknown options', () => {
  assert.throws(() => parseArgs(['--project', 'furkeeper-dev', '--uid', 'u1', '--nope']), /Unknown option/);
});

test('ensureCanSeed refuses a second seed when demo pets already exist', () => {
  // Running --apply twice would otherwise add another copy and bump petCount
  // again; refuse so the user resets first.
  assert.throws(
    () => ensureCanSeed({ demoPetsExist: true, currentPetCount: 3, adding: 3 }),
    /Demo pets already exist, run --reset first\./,
  );
});

test('ensureCanSeed allows a clean seed and keeps the 20-pet limit (BR-07)', () => {
  assert.doesNotThrow(() => ensureCanSeed({ demoPetsExist: false, currentPetCount: 0, adding: 3 }));
  assert.doesNotThrow(() => ensureCanSeed({ demoPetsExist: false, currentPetCount: 17, adding: 3 }));
  assert.throws(
    () => ensureCanSeed({ demoPetsExist: false, currentPetCount: 18, adding: 3 }),
    /20-pet limit \(BR-07\)/,
  );
});
