// Edge cases for tools/osm_import/import.mjs.
// Covered here (not in tools.test.mjs):
//   - id shape osm_n / osm_w / osm_r from node / way / relation
//   - Philippines box edges, a point just inside and just outside
//   - a place named "vet"/"veterinary" (any case) is still imported even when tagged as a shop
//   - a verified (admin) clinic is never overwritten or counted as a write
//   - planOsmImport is pure: it does not mutate its inputs
//   - batch size limits and adminLog pairing for a small tail
//   - isOpen247: OSM opening_hours that mean always open vs anything less
// Skipped (already covered in tools.test.mjs):
//   - osmElementToClinic vet/petshop/open247/address/phone basics
//   - no name / no position / outside PH → null
//   - planOsmImport new vs update
//   - every batch ends with one adminLog entry
//   - --project required and prod needs --i-mean-prod
//   - dry run unless --apply
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { osmElementToClinic, planOsmImport, buildOsmBatches, OSM_BATCH, isOpen247 } from '../osm_import/import.mjs';
import { inPhilippines } from '../lib/geohash.mjs';

const base = { lat: 7.07, lon: 125.61, tags: { amenity: 'veterinary', name: 'Vet X' } };

/** Enough of Firestore for building batches: refs with a path. */
const fakeDb = {
  collection: (name) => ({
    doc: (id) => ({ id: id ?? 'auto', path: `${name}/${id ?? 'auto'}` }),
  }),
};

describe('osm_import edge: id shape', () => {
  it('node → osm_n<id>, way → osm_w<id>, relation → osm_r<id>', () => {
    assert.equal(osmElementToClinic({ type: 'node', id: 42, ...base })?.id, 'osm_n42');
    assert.equal(osmElementToClinic({ type: 'way', id: 7, center: { lat: 7.07, lon: 125.61 }, tags: base.tags })?.id, 'osm_w7');
    assert.equal(osmElementToClinic({ type: 'relation', id: 9, center: { lat: 7.07, lon: 125.61 }, tags: base.tags })?.id, 'osm_r9');
  });
  it('an unknown element type is skipped (no letter)', () => {
    assert.equal(osmElementToClinic({ type: 'area', id: 1, lat: 7.07, lon: 125.61, tags: { name: 'x' } }), null);
  });
});

describe('osm_import edge: Philippines box', () => {
  it('a point just inside the box is kept', () => {
    assert.ok(osmElementToClinic({ type: 'node', id: 1, lat: 4.21, lon: 116.01, tags: { name: 'Edge Vet' } }));
    assert.ok(inPhilippines(4.21, 116.01));
  });
  it('a point just outside the box is refused', () => {
    assert.equal(osmElementToClinic({ type: 'node', id: 2, lat: 4.19, lon: 125.61, tags: { name: 'South Vet' } }), null);
    assert.equal(osmElementToClinic({ type: 'node', id: 3, lat: 7.07, lon: 127.01, tags: { name: 'East Vet' } }), null);
    assert.ok(!inPhilippines(4.19, 125.61));
    assert.ok(!inPhilippines(7.07, 127.01));
  });
});

describe('osm_import edge: vet/veterinary names', () => {
  it('a shop tagged as pet but named "Vet …" is still imported', () => {
    const c = osmElementToClinic({ type: 'node', id: 5, lat: 7.07, lon: 125.61, tags: { shop: 'pet', name: 'VetCare Clinic' } });
    assert.ok(c);
    assert.equal(c.id, 'osm_n5');
  });
  it('names with "veterinary" in any case are imported', () => {
    for (const name of ['VETERINARY Center', 'the veterinary shop', 'My Veterinary']) {
      const c = osmElementToClinic({ type: 'node', id: 6, lat: 7.07, lon: 125.61, tags: { shop: 'pet', name } });
      assert.ok(c, name);
    }
  });
});

describe('osm_import edge: verified clinics are never overwritten', () => {
  const vet = (id) => osmElementToClinic({ type: 'node', id, lat: 7.07, lon: 125.61, tags: { amenity: 'veterinary', name: `Vet ${id}` } });
  it('an admin clinic is kept and never appears in writes', () => {
    const { writes, keptVerified } = planOsmImport([vet(1), vet(2)], new Map([['osm_n1', 'admin']]));
    assert.deepEqual(keptVerified, ['osm_n1']);
    assert.deepEqual(writes.map((w) => w.id), ['osm_n2']);
  });
  it('many verified clinics are all kept and produce no writes', () => {
    const found = Array.from({ length: 5 }, (_, i) => vet(i + 1));
    const existing = new Map(found.map((c) => [c.id, 'admin']));
    const { writes, keptVerified } = planOsmImport(found, existing);
    assert.equal(writes.length, 0);
    assert.equal(keptVerified.length, 5);
    assert.equal(buildOsmBatches(fakeDb, writes, 'admin@example.com', keptVerified).length, 0);
  });
});

describe('osm_import edge: pure planning', () => {
  const vet = (id) => osmElementToClinic({ type: 'node', id, lat: 7.07, lon: 125.61, tags: { amenity: 'veterinary', name: `Vet ${id}` } });
  it('planOsmImport does not mutate the inputs', () => {
    const found = [vet(1), vet(2)];
    const existing = new Map([['osm_n1', 'osm']]);
    const snapshotFound = JSON.stringify(found);
    const snapshotExisting = JSON.stringify([...existing]);
    planOsmImport(found, existing);
    assert.equal(JSON.stringify(found), snapshotFound);
    assert.equal(JSON.stringify([...existing]), snapshotExisting);
  });
});

describe('osm_import edge: batches', () => {
  const vet = (id) => osmElementToClinic({ type: 'node', id, lat: 7.07, lon: 125.61, tags: { amenity: 'veterinary', name: `Vet ${id}` } });
  it('a small tail still ends with one adminLog entry', () => {
    const found = Array.from({ length: 3 }, (_, i) => vet(i + 1));
    const { writes } = planOsmImport(found, new Map());
    const batches = buildOsmBatches(fakeDb, writes, 'admin@example.com', []);
    assert.equal(batches.length, 1);
    assert.equal(batches[0].at(-1).data.action, 'osm_import');
    assert.equal(batches[0].filter((op) => op.ref.path.startsWith('clinics/')).length, 3);
    assert.ok(batches[0].length <= 500);
  });
  it('OSM_BATCH is 499', () => {
    assert.equal(OSM_BATCH, 499);
  });
});

describe('osm_import edge: isOpen247', () => {
  it('always-open forms are 24/7', () => {
    for (const v of [
      '24/7', ' 24/7 ', '24/7;', 'Mo-Su 00:00-24:00', 'mo-su 00:00-24:00', '00:00-24:00',
      'Mo-Su 0:00-24:00', 'Mo-Su 00:00-23:59', 'Mo-Su,PH 00:00-24:00', 'Mo-Su 24/7',
      'Mo-Fr 00:00-24:00; Sa,Su 00:00-24:00', 'Su-Sa 00:00-24:00', 'Fr-Th 00:00-24:00',
      'Mo,Tu,We,Th,Fr,Sa,Su 00:00-24:00', '24 hours', 'Open 24 hours', '24hrs', 'open 24 hrs',
    ]) {
      assert.equal(isOpen247(v), true, v);
    }
  });

  it('anything less, or unclear, is not 24/7', () => {
    for (const v of [
      undefined, null, '', ' ', ';', 'Mo-Sa 00:00-24:00', 'Mo-Fr 00:00-24:00',
      'Mo-Su 08:00-24:00', 'Mo-Su 00:00-12:00', 'Mo-Su 00:00-00:00', 'Mo-Su 00:00-23:58',
      '24/7; PH off', 'Mo-Su 00:00-24:00; Su off', '24/7 "emergencies only"', 'Mo-Su 00:00-12:00,12:00-24:00',
      'Jan-Dec Mo-Su 00:00-24:00', 'Mo-Xx 00:00-24:00', 'PH 00:00-24:00', 'closed', 'sunrise-sunset',
      '24/7 closed', 'Mo-Fr 08:00-17:00', '12 hours',
    ]) {
      assert.equal(isOpen247(v), false, String(v));
    }
  });

  it('the import uses it', () => {
    const el = (h) => ({ type: 'node', id: 1, ...base, tags: { ...base.tags, opening_hours: h } });
    assert.equal(osmElementToClinic(el('Mo-Su 00:00-24:00')).data.open247, true);
    assert.equal(osmElementToClinic(el('24/7; PH off')).data.open247, false);
    assert.equal(osmElementToClinic({ type: 'node', id: 1, ...base }).data.open247, false);
  });
});
