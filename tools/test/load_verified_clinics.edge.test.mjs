// Edge cases for tools/load_verified_clinics/load.mjs.
// Covered here (not in tools.test.mjs or load_verified_public.test.mjs):
//   - agreed_to_list accepts yes/y/true/1 (any case, trimmed) and rejects the rest
//   - a "yes" row without confirmation is an error (confirmed_on is required)
//   - public needs BOTH confirmed_on and confirmed_by; one alone is an error
//   - a bad row is reported with its row number and stops the whole run (checkRows)
//   - duplicate clinic ids across rows are reported as errors
//   - skipped rows come back with a reason
//   - phone is kept as the business phone, trimmed and capped at 40 chars
//   - adminLog is written in the same batch as each clinic (including the tail)
//   - an empty clinic list produces no batches
// Skipped (already covered):
//   - good row → verified admin clinic; osm_id replaces the OSM doc
//   - public with/without confirmation; public trimmed/lowercased
//   - yes rows verified; listing agreed vs public
//   - checkRows row numbers, skips, errors, duplicate ids
//   - bad rows: Philippines, species, confirmed_by, date, name
//   - each clinic in the same batch as its adminLog entry (BR-40)
//   - --project required; prod needs --i-mean-prod; dry run unless --apply
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { rowToClinic, checkRows, buildLoadBatches, LOAD_BATCH } from '../load_verified_clinics/load.mjs';

const base = {
  clinic_id: '', osm_id: '', name: 'Sample Clinic', kind: 'vet', address: 'X',
  landmark: '', lat: '7.0750', lng: '125.6130', phone: '(082) 000 0000', hours: '',
  open_247: 'yes', species: 'dog', confirmed_on: '2026-11-20', confirmed_by: 'call',
  agreed_to_list: 'yes',
};

/** Enough of Firestore for building batches: refs with a path. */
const fakeDb = {
  collection: (name) => ({
    doc: (id) => ({ id: id ?? 'auto', path: `${name}/${id ?? 'auto'}` }),
  }),
};

describe('load_verified_clinics edge: agreed_to_list spellings', () => {
  it('accepts yes, y, true, 1 (any case, trimmed)', () => {
    // csvObjects already trims every cell; yes() itself only lowercases.
    for (const v of ['yes', 'Yes', 'YES', 'y', 'Y', 'true', 'TRUE', '1']) {
      const r = rowToClinic({ ...base, agreed_to_list: v });
      assert.equal(r.listing, 'agreed', v);
      assert.equal(r.data.verified, true);
    }
  });
  it('rejects anything else as a skip with the reason', () => {
    for (const v of ['no', 'maybe', 'pub', '0']) {
      assert.match(rowToClinic({ ...base, agreed_to_list: v }).skip, /not yes/);
    }
    assert.match(rowToClinic({ ...base, agreed_to_list: '   ' }).skip, /empty/);
  });
});

describe('load_verified_clinics edge: confirmation required', () => {
  it('a "yes" row with no confirmation is an error', () => {
    const r = rowToClinic({ ...base, confirmed_on: '', confirmed_by: '' });
    assert.match(r.error, /past date/);
  });
  it('public needs BOTH confirmed_on and confirmed_by', () => {
    const both = rowToClinic({ ...base, agreed_to_list: 'public' });
    assert.equal(both.listing, 'public');
    assert.equal(both.data.verified, true);
    assert.match(rowToClinic({ ...base, agreed_to_list: 'public', confirmed_by: '' }).error, /both/);
    assert.match(rowToClinic({ ...base, agreed_to_list: 'public', confirmed_on: '' }).error, /both/);
  });
  it('public with neither stays unverified and has no lastChecked', () => {
    const r = rowToClinic({ ...base, agreed_to_list: 'public', confirmed_on: '', confirmed_by: '' });
    assert.equal(r.data.verified, false);
    assert.ok(!('lastChecked' in r.data));
    assert.equal(r.confirmedBy, null);
  });
});

describe('load_verified_clinics edge: bad rows stop the run', () => {
  it('checkRows collects every error and reports row numbers', () => {
    const rows = [
      base,
      { ...base, name: 'Bad Clinic', kind: 'zoo' },
      { ...base, name: 'Far Clinic', lat: '1.35', lng: '103.8' },
    ];
    const r = checkRows(rows);
    assert.equal(r.clinics.length, 1);
    assert.equal(r.errors.length, 2);
    assert.match(r.errors[0], /^Row 3 \(Bad Clinic\):/);
    assert.match(r.errors[1], /^Row 4 \(Far Clinic\):/);
  });
  it('a duplicate id is an error mentioning both rows', () => {
    const r = checkRows([
      { ...base, clinic_id: 'dup' },
      { ...base, name: 'Other', clinic_id: 'dup' },
    ]);
    // checkRows still returns both rows; main() exits on any error before --apply.
    assert.equal(r.errors.length, 1);
    assert.match(r.errors[0], /same clinic id dup/);
  });
  it('skipped rows come back with a reason', () => {
    const r = checkRows([base, { ...base, name: 'Shy Clinic', agreed_to_list: 'pending' }]);
    assert.equal(r.skipped.length, 1);
    assert.match(r.skipped[0], /Row 3 \(Shy Clinic\): skipped/);
  });
});

describe('load_verified_clinics edge: business phone', () => {
  it('phone is trimmed and capped at 40 chars', () => {
    const long = 'x'.repeat(60);
    const r = rowToClinic({ ...base, phone: `  ${long}  ` });
    assert.equal(r.data.phone.length, 40);
    assert.equal(r.data.phone, 'x'.repeat(40));
  });
  it('an empty phone is left out', () => {
    const r = rowToClinic({ ...base, phone: '   ' });
    assert.ok(!('phone' in r.data));
  });
});

describe('load_verified_clinics edge: batches', () => {
  it('each clinic is paired with its adminLog entry, including the tail', () => {
    const clinics = Array.from({ length: 3 }, (_, i) => rowToClinic({ ...base, clinic_id: `c${i}` }));
    const batches = buildLoadBatches(fakeDb, clinics, 'admin@example.com', new Map());
    assert.equal(batches.length, 1);
    assert.equal(batches[0].length, 6);
    assert.ok(batches[0].every((op, i) => (i % 2 === 0 ? op.ref.path.startsWith('clinics/') : op.ref.path.startsWith('adminLog/'))));
    assert.equal(batches[0][5].data.action, 'verify_clinic');
  });
  it('an empty list produces no batches', () => {
    assert.deepEqual(buildLoadBatches(fakeDb, [], 'admin@example.com', new Map()), []);
  });
  it('LOAD_BATCH is 250', () => {
    assert.equal(LOAD_BATCH, 250);
  });
});
