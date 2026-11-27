import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { parseCsv, csvObjects } from '../lib/csv.mjs';
import { encodeGeohash, inPhilippines } from '../lib/geohash.mjs';
import { buildOsmBatches, osmElementToClinic, OSM_BATCH, planOsmImport } from '../osm_import/import.mjs';
import { buildLoadBatches, checkRows, COLUMNS, LOAD_BATCH, rowToClinic } from '../load_verified_clinics/load.mjs';
import { needsRecheck } from '../clinic_flags/report.mjs';
import { parseArgs } from '../lib/admin.mjs';

/** Enough of Firestore for building batches: refs with a path. */
const fakeDb = {
  collection: (name) => ({
    doc: (id) => ({ id: id ?? 'auto', path: `${name}/${id ?? 'auto'}` }),
  }),
};

describe('geohash (same as the app)', () => {
  it('known values', () => {
    assert.equal(encodeGeohash(57.64911, 10.40744, 11), 'u4pruydqqvj');
    assert.equal(encodeGeohash(42.6, -5.6, 5), 'ezs42');
  });
  it('Philippines box', () => {
    assert.ok(inPhilippines(7.0731, 125.6128));
    assert.ok(!inPhilippines(1.35, 103.8)); // Singapore
  });
});

describe('csv', () => {
  it('quotes, commas, "" and CRLF', () => {
    assert.deepEqual(parseCsv('a,b\r\n"x, y","say ""hi"""\r\n'), [['a', 'b'], ['x, y', 'say "hi"']]);
  });
  it('the sample has exactly the expected header', () => {
    const rows = csvObjects(readFileSync(new URL('../load_verified_clinics/sample_clinics.csv', import.meta.url), 'utf8'));
    assert.deepEqual(Object.keys(rows[0]), COLUMNS);
    assert.equal(rows.length, 3);
  });
});

describe('load_verified_clinics rowToClinic', () => {
  const ok = {
    clinic_id: '', osm_id: '', name: 'Sample Animal Hospital', kind: 'vet', address: 'X',
    landmark: '', lat: '7.0750', lng: '125.6130', phone: '(082) 000 0000', hours: '',
    open_247: 'yes', species: 'dog; cat;Rabbit', confirmed_on: '2026-11-20',
    confirmed_by: 'Facebook', agreed_to_list: 'yes',
  };
  it('a good row → verified admin clinic; empty fields left out', () => {
    const r = rowToClinic(ok);
    assert.equal(r.id, 'adm_sample_animal_hospital');
    assert.equal(r.data.source, 'admin');
    assert.equal(r.data.verified, true);
    assert.equal(r.data.open247, true);
    assert.deepEqual(r.data.species, ['dog', 'cat', 'rabbit']);
    assert.equal(r.data.geo.geohash.length, 9);
    assert.ok(!('landmark' in r.data) && !('hours' in r.data));
    assert.equal(r.confirmedBy, 'facebook');
  });
  it('osm_id → the OSM doc is replaced by the verified one', () => {
    assert.equal(rowToClinic({ ...ok, osm_id: 'n123' }).id, 'osm_n123');
  });
  it('not agreed to be listed → skipped with the reason (BR-45)', () => {
    assert.deepEqual(rowToClinic({ ...ok, agreed_to_list: 'no' }), { skip: 'agreed_to_list is "no", not yes or public' });
    assert.deepEqual(rowToClinic({ ...ok, agreed_to_list: ' ' }), { skip: 'agreed_to_list is empty' });
  });
  it('checkRows: row numbers (header = row 1), skips, errors, duplicate ids', () => {
    const r = checkRows([ok, { ...ok, name: 'Shy Clinic', agreed_to_list: 'pending' }, { ...ok, name: 'Bad', kind: 'zoo' }]);
    assert.equal(r.clinics.length, 1);
    assert.deepEqual(r.skipped, ['Row 3 (Shy Clinic): skipped, agreed_to_list is "pending", not yes or public']);
    assert.match(r.errors[0], /^Row 4 \(Bad\): kind/);
    const dup = checkRows([{ ...ok, osm_id: 'n1' }, { ...ok, name: 'Other', osm_id: 'n1' }]);
    assert.match(dup.errors[0], /same clinic id osm_n1/);
  });
  it('each clinic is in the same batch as its adminLog entry (BR-40)', () => {
    const clinics = Array.from({ length: LOAD_BATCH + 1 }, (_, i) => rowToClinic({ ...ok, clinic_id: `c${i}` }));
    const batches = buildLoadBatches(fakeDb, clinics, 'admin@example.com', new Map([['c0', 'osm']]));
    assert.deepEqual(batches.map((b) => b.length), [2 * LOAD_BATCH, 2]);
    assert.ok(batches.every((b) => b.length <= 500));
    const [clinic, log] = batches[0];
    assert.equal(clinic.ref.path, 'clinics/c0');
    assert.equal(log.ref.path, 'adminLog/auto');
    assert.equal(log.data.action, 'verify_clinic');
    assert.equal(log.data.clinicId, 'c0');
    assert.equal(log.data.replaced, 'osm');
    assert.equal(log.data.by, 'admin@example.com');
    assert.equal(batches[1][1].data.replaced, null);
  });
  it('bad rows say why', () => {
    assert.match(rowToClinic({ ...ok, lat: '1.35', lng: '103.8' }).error, /Philippines/);
    assert.match(rowToClinic({ ...ok, species: 'dog;dragon' }).error, /dragon/);
    assert.match(rowToClinic({ ...ok, confirmed_by: 'sms' }).error, /call, email or facebook/);
    assert.match(rowToClinic({ ...ok, confirmed_on: '20/11/2026' }).error, /past date/);
    assert.match(rowToClinic({ ...ok, name: '' }).error, /name/);
  });
});

describe('osm_import osmElementToClinic', () => {
  it('a vet node with 24/7 and address', () => {
    const c = osmElementToClinic({
      type: 'node', id: 42, lat: 7.07, lon: 125.61,
      tags: { amenity: 'veterinary', name: 'OSM Vet', opening_hours: '24/7', 'addr:street': 'Rizal St', 'addr:city': 'Davao City', phone: '+63 82 000 0000;+63 900' },
    });
    assert.equal(c.id, 'osm_n42');
    assert.equal(c.data.kind, 'vet');
    assert.equal(c.data.open247, true);
    assert.equal(c.data.address, 'Rizal St, Davao City');
    assert.equal(c.data.phone, '+63 82 000 0000');
    assert.equal(c.data.verified, false);
    assert.ok(!('hours' in c.data)); // OSM hours are "not checked"
  });
  it('a pet shop way uses its centre', () => {
    const c = osmElementToClinic({ type: 'way', id: 7, center: { lat: 10.3, lon: 123.9 }, tags: { shop: 'pet', name: 'Pet Shop' } });
    assert.equal(c.id, 'osm_w7');
    assert.equal(c.data.kind, 'petshop');
  });
  it('no name, no position or outside the Philippines → skipped', () => {
    assert.equal(osmElementToClinic({ type: 'node', id: 1, lat: 7, lon: 125, tags: {} }), null);
    assert.equal(osmElementToClinic({ type: 'node', id: 1, tags: { name: 'x' } }), null);
    assert.equal(osmElementToClinic({ type: 'node', id: 1, lat: 1.35, lon: 103.8, tags: { name: 'SG Vet' } }), null);
  });
});

describe('osm_import plan and batches', () => {
  const vet = (id) => osmElementToClinic({ type: 'node', id, lat: 7.07, lon: 125.61, tags: { amenity: 'veterinary', name: `Vet ${id}` } });
  it('verified clinics are kept; others are new or updated', () => {
    const { writes, keptVerified } = planOsmImport([vet(1), vet(2), vet(3)], new Map([['osm_n1', 'admin'], ['osm_n2', 'osm']]));
    assert.deepEqual(keptVerified, ['osm_n1']);
    assert.deepEqual(writes.map((w) => [w.id, w.isNew]), [['osm_n2', false], ['osm_n3', true]]);
  });
  it('every batch ends with one adminLog entry listing its clinics (BR-40)', () => {
    const { writes } = planOsmImport(Array.from({ length: OSM_BATCH + 2 }, (_, i) => vet(i + 1)), new Map());
    const batches = buildOsmBatches(fakeDb, writes, 'admin@example.com', ['osm_n9']);
    assert.deepEqual(batches.map((b) => b.length), [500, 3]);
    const log = batches[1].at(-1);
    assert.equal(log.ref.path, 'adminLog/auto');
    assert.equal(log.data.action, 'osm_import');
    assert.deepEqual([log.data.part, log.data.parts], [2, 2]);
    assert.deepEqual(log.data.clinicIds, [`osm_n${OSM_BATCH + 1}`, `osm_n${OSM_BATCH + 2}`]);
    assert.equal(batches[0].at(-1).data.keptVerified, 1);
    assert.equal(batches[0].filter((op) => op.ref.path.startsWith('clinics/')).length, OSM_BATCH);
  });
});

describe('clinic_flags needsRecheck (BR-24)', () => {
  it('3 or more flags', () => {
    const flags = [
      { clinicId: 'a', reason: 'closed' }, { clinicId: 'a', reason: 'closed' },
      { clinicId: 'a', reason: 'wrong_phone' }, { clinicId: 'b', reason: 'other' },
    ];
    assert.deepEqual(needsRecheck(flags), [{ clinicId: 'a', count: 3, reasons: { closed: 2, wrong_phone: 1 } }]);
  });
});

describe('admin args', () => {
  it('--project is required; prod needs --i-mean-prod', () => {
    assert.throws(() => parseArgs([]), /--project/);
    assert.throws(() => parseArgs(['--project', 'furkeeper-prod']), /prod/);
  });
  it('dry run unless --apply', () => {
    assert.equal(parseArgs(['--project', 'furkeeper-dev']).apply, false);
    assert.equal(parseArgs(['--project', 'furkeeper-dev', '--dry-run']).apply, false);
    assert.equal(parseArgs(['--project', 'furkeeper-dev', '--apply']).apply, true);
    assert.throws(() => parseArgs(['--project', 'furkeeper-dev', '--force']), /Unknown option/);
  });
});
