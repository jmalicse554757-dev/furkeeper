import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { parseCsv, csvObjects } from '../lib/csv.mjs';
import { encodeGeohash, inPhilippines } from '../lib/geohash.mjs';
import { osmElementToClinic } from '../osm_import/import.mjs';
import { COLUMNS, rowToClinic } from '../load_verified_clinics/load.mjs';
import { needsRecheck } from '../clinic_flags/report.mjs';
import { parseArgs } from '../lib/admin.mjs';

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
  it('not agreed to be listed → skipped (BR-45)', () => {
    assert.deepEqual(rowToClinic({ ...ok, agreed_to_list: 'no' }), { skip: true });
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
    assert.equal(parseArgs(['--project', 'furkeeper-dev', '--dry-run']).dryRun, true);
  });
});
