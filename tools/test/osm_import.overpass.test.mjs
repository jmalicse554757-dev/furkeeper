// Overpass query text, --area and the retry order for tools/osm_import/import.mjs.
// No real network: every test uses a fake fetch and a fake sleep.
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  AREAS, fetchOverpass, osmArgs, overpassQuery, OVERPASS_QUERY, OVERPASS_SERVERS, OVERPASS_WAITS_MS,
} from '../osm_import/import.mjs';

const BOX = '(6.9,125.2,7.45,125.75)';

describe('osm_import overpassQuery', () => {
  it('davao: the bbox on all 3 filters, no PH area, timeout 120', () => {
    const q = overpassQuery('davao');
    assert.match(q, /^\[out:json\]\[timeout:120\];/);
    assert.ok(!q.includes('area['));
    assert.ok(!q.includes('area.ph'));
    assert.ok(q.includes(`nwr["amenity"="veterinary"]${BOX};`));
    assert.ok(q.includes(`nwr["shop"="pet"]${BOX};`));
    assert.ok(q.includes(`nwr["name"~"(^|[^a-z])(vet|veterinary|veterinarian)([^a-z]|$)",i]${BOX};`));
    assert.ok(q.trimEnd().endsWith('out center tags;'));
  });
  it('davao-region: the bigger bbox (Samal, Panabo, Tagum, Digos), timeout 180', () => {
    const region = '(6.7,125.2,7.5,125.9)';
    const q = overpassQuery('davao-region');
    assert.match(q, /^\[out:json\]\[timeout:180\];/);
    assert.ok(!q.includes('area['));
    assert.ok(!q.includes(BOX));
    assert.equal(q.split(`${region};`).length - 1, 3);
    assert.ok(q.includes(`nwr["shop"="pet"]${region};`));
    assert.ok(q.trimEnd().endsWith('out center tags;'));
  });
  it('davao-region covers the 5 places and contains the davao box', () => {
    const [s, w, n, e] = AREAS['davao-region'].bbox;
    const inside = ([lat, lng]) => lat >= s && lat <= n && lng >= w && lng <= e;
    const places = {
      davaoCity: [7.07, 125.61], samal: [7.08, 125.71], panabo: [7.31, 125.68],
      tagum: [7.45, 125.81], digos: [6.75, 125.36],
    };
    for (const [name, p] of Object.entries(places)) assert.ok(inside(p), name);
    const [ds, dw, dn, de] = AREAS.davao.bbox;
    assert.ok(ds >= s && dw >= w && dn <= n && de <= e);
  });
  it('ph (default): the PH area on all 3 filters, timeout 300', () => {
    const q = overpassQuery();
    assert.equal(q, overpassQuery('ph'));
    assert.equal(q, OVERPASS_QUERY);
    assert.match(q, /^\[out:json\]\[timeout:300\];/);
    assert.ok(q.includes('area["ISO3166-1"="PH"][admin_level=2]->.ph;'));
    assert.equal(q.match(/\(area\.ph\);/g).length, 3);
    assert.ok(!q.includes(BOX));
    assert.ok(q.trimEnd().endsWith('out center tags;'));
  });
  it('client timeouts are longer than the server ones', () => {
    assert.equal(AREAS.ph.clientTimeoutMs, 330_000);
    assert.equal(AREAS.davao.clientTimeoutMs, 150_000);
    assert.equal(AREAS['davao-region'].clientTimeoutMs, 210_000);
    for (const a of Object.values(AREAS)) assert.ok(a.clientTimeoutMs > a.serverTimeout * 1000);
  });
  it('an unknown area throws', () => {
    assert.throws(() => overpassQuery('cebu'), /Unknown area: cebu/);
  });
});

describe('osm_import osmArgs', () => {
  it('default area is ph', () => {
    assert.equal(osmArgs(['--project', 'furkeeper-dev']).area, 'ph');
  });
  it('--area davao, and --apply / --project still pass through', () => {
    const a = osmArgs(['--project', 'furkeeper-dev', '--area', 'davao', '--apply']);
    assert.equal(a.area, 'davao');
    assert.equal(a.project, 'furkeeper-dev');
    assert.equal(a.apply, true);
  });
  it('--area davao-region is accepted; dry run stays the default', () => {
    const a = osmArgs(['--project', 'furkeeper-dev', '--area', 'davao-region']);
    assert.equal(a.area, 'davao-region');
    assert.equal(a.apply, false);
    assert.throws(() => osmArgs(['--project', 'furkeeper-dev', '--area', 'davao_region']), /Unknown area: davao_region/);
  });
  it('bad, missing or repeated --area throws', () => {
    assert.throws(() => osmArgs(['--project', 'furkeeper-dev', '--area', 'cebu']), /Unknown area: cebu/);
    assert.throws(() => osmArgs(['--project', 'furkeeper-dev', '--area']), /Pass an area after --area/);
    assert.throws(() => osmArgs(['--area', '--apply', '--project', 'furkeeper-dev']), /Pass an area after --area/);
    assert.throws(
      () => osmArgs(['--project', 'furkeeper-dev', '--area', 'ph', '--area', 'davao']),
      /at most once/,
    );
  });
  it('still needs --project (shared parseArgs)', () => {
    assert.throws(() => osmArgs(['--area', 'davao']), /Pass --project/);
  });
});

/** A fake fetch that plays [answers] in order and records every call. */
function fakeFetch(answers) {
  const calls = [];
  const fn = async (url, init) => {
    calls.push({ url, body: init.body });
    const next = answers.shift();
    if (next === undefined) throw new Error('fake fetch: no more answers');
    if (next instanceof Error) throw next;
    if (typeof next === 'number') return { ok: next >= 200 && next < 300, status: next, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => next };
  };
  return { fn, calls };
}

function harness(answers) {
  const f = fakeFetch(answers);
  const waits = [];
  const lines = [];
  const opts = { fetchFn: f.fn, sleep: async (ms) => { waits.push(ms); }, log: (l) => lines.push(l) };
  return { ...f, waits, lines, opts };
}

const host = (i) => new URL(OVERPASS_SERVERS[i]).host;
const ok = { elements: [{ type: 'node', id: 1 }] };

describe('osm_import fetchOverpass retry', () => {
  it('server order is overpass-api.de → kumi → private.coffee', () => {
    assert.deepEqual(OVERPASS_SERVERS.map((u) => new URL(u).host), [
      'overpass-api.de', 'overpass.kumi.systems', 'overpass.private.coffee',
    ]);
  });
  it('502, 502, then 200 → 3 tries on server 1 with waits 10 s, 30 s', async () => {
    const h = harness([502, 502, ok]);
    const r = await fetchOverpass('Q', h.opts);
    assert.deepEqual(r.elements, ok.elements);
    assert.equal(r.server, host(0));
    assert.deepEqual(h.calls.map((c) => c.url), [OVERPASS_SERVERS[0], OVERPASS_SERVERS[0], OVERPASS_SERVERS[0]]);
    assert.deepEqual(h.waits, [10_000, 30_000]);
    assert.deepEqual(OVERPASS_WAITS_MS, [10_000, 30_000]);
    assert.ok(h.lines.includes(`Overpass answered from ${host(0)}.`));
    assert.equal(h.calls[0].body, `data=${encodeURIComponent('Q')}`);
  });
  it('3 × 503 on server 1 → server 2 answers, no wait before switching', async () => {
    const h = harness([503, 503, 503, ok]);
    const r = await fetchOverpass('Q', h.opts);
    assert.equal(r.server, host(1));
    assert.equal(h.calls[3].url, OVERPASS_SERVERS[1]);
    assert.deepEqual(h.waits, [10_000, 30_000]);
    assert.ok(h.lines.includes(`Overpass answered from ${host(1)}.`));
  });
  it('every server fails → 9 calls in order, the error names each server', async () => {
    const h = harness([429, 504, 502, 502, 503, 504, 429, 502, 503]);
    await assert.rejects(fetchOverpass('Q', h.opts), (e) => {
      assert.match(e.message, /All Overpass servers failed/);
      for (let i = 0; i < 3; i++) assert.ok(e.message.includes(host(i)));
      return true;
    });
    assert.deepEqual(h.calls.map((c) => c.url), [
      ...Array(3).fill(OVERPASS_SERVERS[0]),
      ...Array(3).fill(OVERPASS_SERVERS[1]),
      ...Array(3).fill(OVERPASS_SERVERS[2]),
    ]);
    assert.deepEqual(h.waits, [10_000, 30_000, 10_000, 30_000, 10_000, 30_000]);
  });
  it('400 → stops after 1 call, no retry, no wait', async () => {
    const h = harness([400, ok]);
    await assert.rejects(fetchOverpass('Q', h.opts), /answered 400/);
    assert.equal(h.calls.length, 1);
    assert.deepEqual(h.waits, []);
  });
  it('a timeout or network error is retried', async () => {
    const timeout = Object.assign(new Error('The operation timed out'), { name: 'TimeoutError' });
    const h = harness([timeout, new TypeError('fetch failed'), ok]);
    const r = await fetchOverpass('Q', h.opts);
    assert.equal(r.server, host(0));
    assert.equal(h.calls.length, 3);
    assert.ok(h.lines.some((l) => l.includes('try 1/3') && l.includes('no answer in')));
    assert.ok(h.lines.some((l) => l.includes('try 2/3') && l.includes('network error')));
  });
  it('a 200 with an Overpass runtime-error remark is retried', async () => {
    const h = harness([{ elements: [], remark: 'runtime error: Query timed out in "query" at line 3' }, ok]);
    const r = await fetchOverpass('Q', h.opts);
    assert.deepEqual(r.elements, ok.elements);
    assert.equal(h.calls.length, 2);
    assert.deepEqual(h.waits, [10_000]);
  });
});
