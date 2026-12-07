// OSM import (Master Plan 12.4, Decisions Nov 16): vets and pet shops in the
// Philippines from OpenStreetMap → clinics/{osm_<type><id>} with source
// "osm". Run from the laptop once, then monthly; never from the app.
//
//   npm run osm-import -- --project furkeeper-dev            (dry run: prints the plan)
//   npm run osm-import -- --project furkeeper-dev --apply    (writes)
//   npm run osm-import -- --project furkeeper-dev --area davao   (Davao City + nearby only)
//   npm run osm-import -- --project furkeeper-dev --area davao-region   (Davao City, Samal, Panabo, Tagum, Digos)
//
// Overpass is asked with retries: 3 tries per server (waits 10 s, 30 s), then
// the next server in OVERPASS_SERVERS.
//
// Verified clinics (source "admin") are never overwritten. Each batch of up to
// 499 clinics is written together with one adminLog entry listing them
// (BR-40). Data © OpenStreetMap contributors (ODbL, BR-45).
import { pathToFileURL } from 'node:url';
import { FieldValue, GeoPoint } from 'firebase-admin/firestore';
import {
  adminIdentity, chunks, commitBatches, logEntry, modeLine, openDb, parseArgs, printSome,
} from '../lib/admin.mjs';
import { encodeGeohash, inPhilippines } from '../lib/geohash.mjs';

/** Tried in this order; each gets OVERPASS_TRIES tries before the next one. */
export const OVERPASS_SERVERS = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
  'https://overpass.private.coffee/api/interpreter',
];
export const OVERPASS_URL = OVERPASS_SERVERS[0];
export const OVERPASS_TRIES = 3;
/** Wait before try 2 and try 3 on the same server (ms). */
export const OVERPASS_WAITS_MS = [10_000, 30_000];
/** HTTP answers worth trying again: busy, bad gateway, unavailable, gateway timeout. */
export const RETRY_STATUSES = new Set([429, 502, 503, 504]);

/**
 * Areas for --area. ph = the whole country (heavy; the public servers can
 * refuse it). davao = a box around Davao City + nearby; davao-region = a
 * bigger box: Davao City + Samal (IGaCoS) + Panabo + Tagum + Digos. Boxes are
 * [south, west, north, east]. serverTimeout goes into the query; clientTimeoutMs is how long this
 * script waits for an answer (a bit longer, so Overpass can report its own
 * timeout first).
 */
export const AREAS = {
  ph: { label: 'the Philippines', serverTimeout: 300, clientTimeoutMs: 330_000 },
  davao: {
    label: 'Davao City + nearby',
    bbox: [6.9, 125.2, 7.45, 125.75],
    serverTimeout: 120,
    clientTimeoutMs: 150_000,
  },
  'davao-region': {
    label: 'Davao City, Samal, Panabo, Tagum + Digos',
    bbox: [6.7, 125.2, 7.5, 125.9],
    serverTimeout: 180,
    clientTimeoutMs: 210_000,
  },
};
export const DEFAULT_AREA = 'ph';

const NAME_REGEX = '(^|[^a-z])(vet|veterinary|veterinarian)([^a-z]|$)';

/** vet/veterinary tags, pet shops, and places named "vet"/"veterinary" in [areaKey]. */
export function overpassQuery(areaKey = DEFAULT_AREA) {
  const area = AREAS[areaKey];
  if (!area) throw new Error(`Unknown area: ${areaKey}. Use one of: ${Object.keys(AREAS).join(', ')}.`);
  const head = `[out:json][timeout:${area.serverTimeout}];`;
  const filters = [
    'nwr["amenity"="veterinary"]',
    'nwr["shop"="pet"]',
    `nwr["name"~"${NAME_REGEX}",i]`,
  ];
  if (area.bbox) {
    const box = `(${area.bbox.join(',')})`;
    return [head, '(', ...filters.map((f) => `  ${f}${box};`), ');', 'out center tags;'].join('\n');
  }
  return [
    head,
    'area["ISO3166-1"="PH"][admin_level=2]->.ph;',
    '(',
    ...filters.map((f) => `  ${f}(area.ph);`),
    ');',
    'out center tags;',
  ].join('\n');
}

/** The whole-Philippines query (kept for older imports). */
export const OVERPASS_QUERY = overpassQuery('ph');

/**
 * --area <ph|davao|davao-region> is taken out here; the rest goes to the shared parseArgs
 * (so other tools still refuse --area).
 */
export function osmArgs(argv) {
  const rest = [];
  let area = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--area') {
      const value = argv[i + 1];
      if (!value || value.startsWith('--')) {
        throw new Error(`Pass an area after --area: ${Object.keys(AREAS).join(', ')}.`);
      }
      if (area !== null) throw new Error('Pass --area at most once.');
      if (!AREAS[value]) throw new Error(`Unknown area: ${value}. Use one of: ${Object.keys(AREAS).join(', ')}.`);
      area = value;
      i++;
    } else {
      rest.push(argv[i]);
    }
  }
  return { ...parseArgs(rest), area: area ?? DEFAULT_AREA };
}

const TYPE_LETTER = { node: 'n', way: 'w', relation: 'r' };

const DAYS = ['mo', 'tu', 'we', 'th', 'fr', 'sa', 'su'];

/** The weekdays a selector like "Mo-Fr,Su" or "Su-Sa,PH" covers, or null when it isn't one. */
function daysIn(selector) {
  const days = new Set();
  for (const part of selector.split(',')) {
    if (part === 'ph' || part === 'sh') continue; // holidays add nothing to the week
    const m = /^([a-z]{2})(?:-([a-z]{2}))?$/.exec(part);
    if (!m) return null;
    const from = DAYS.indexOf(m[1]);
    const to = DAYS.indexOf(m[2] ?? m[1]);
    if (from < 0 || to < 0) return null;
    for (let i = from; ; i = (i + 1) % 7) {
      days.add(i);
      if (i === to) break;
    }
  }
  return days;
}

/** "00:00-24:00", "0:00-23:59" or "24/7": the whole day. */
function wholeDay(time) {
  if (time === '24/7') return true;
  const m = /^0?0:00-(\d{1,2}):(\d{2})$/.exec(time);
  return m !== null && ((m[1] === '24' && m[2] === '00') || (m[1] === '23' && m[2] === '59'));
}

/**
 * True only when OSM `opening_hours` means open all day, every day:
 * "24/7", "Mo-Su 00:00-24:00", "00:00-24:00", "Mo-Fr 00:00-24:00; Sa,Su 00:00-24:00",
 * "Mo-Su,PH 0:00-23:59", or the common free text "24 hours" / "Open 24 hrs".
 * Anything with off/closed, a comment, a gap or a missing day is false: a
 * wrong "24/7" sends people to a closed clinic in an emergency.
 */
export function isOpen247(openingHours) {
  const text = String(openingHours ?? '').trim().toLowerCase().replace(/\s+/g, ' ');
  if (!text) return false;
  if (/^(open )?24 ?(hours|hrs|h)$/.test(text)) return true;
  const rules = text.split(';').map((r) => r.trim()).filter(Boolean);
  if (!rules.length) return false;
  const covered = new Set();
  for (const rule of rules) {
    const m = /^(?:([a-z,-]+) )?(\S+)$/.exec(rule);
    if (!m || !wholeDay(m[2])) return false;
    const days = m[1] === undefined ? new Set(DAYS.keys()) : daysIn(m[1]);
    if (!days) return false;
    for (const d of days) covered.add(d);
  }
  return covered.size === 7;
}

function address(tags) {
  if (tags['addr:full']) return tags['addr:full'];
  const street = [tags['addr:housenumber'], tags['addr:street']].filter(Boolean).join(' ');
  const parts = [street, tags['addr:suburb'], tags['addr:city']].filter(Boolean);
  return parts.length ? parts.join(', ') : null;
}

/**
 * One Overpass element → {id, data}, or null when it has no name, no
 * position, or is outside the Philippines. OSM hours are not copied: the app
 * shows "hours not checked" for OSM places (BR-21); only "open 24/7" is kept
 * (see isOpen247).
 */
export function osmElementToClinic(el) {
  const tags = el.tags ?? {};
  const name = (tags.name ?? '').trim();
  const lat = el.lat ?? el.center?.lat;
  const lng = el.lon ?? el.center?.lon;
  const letter = TYPE_LETTER[el.type];
  if (!name || typeof lat !== 'number' || typeof lng !== 'number' || !letter) return null;
  if (!inPhilippines(lat, lng)) return null;
  const kind = tags.shop === 'pet' && tags.amenity !== 'veterinary' ? 'petshop' : 'vet';
  const data = {
    name: name.slice(0, 120),
    kind,
    source: 'osm',
    osmId: `${letter}${el.id}`,
    geo: { geohash: encodeGeohash(lat, lng), point: { lat, lng } },
    open247: isOpen247(tags.opening_hours),
    species: [],
    verified: false,
  };
  const addr = address(tags);
  if (addr) data.address = addr.slice(0, 200);
  const phone = tags.phone ?? tags['contact:phone'];
  if (phone) data.phone = phone.split(';')[0].trim().slice(0, 40);
  return { id: `osm_${letter}${el.id}`, data };
}

const realSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** A failure worth trying again (busy server, timeout, network). */
class RetryableError extends Error {}

function serverName(url) {
  return new URL(url).host;
}

/** One try against one server → elements, or throws (RetryableError when worth retrying). */
async function askOnce(url, query, fetchFn, clientTimeoutMs) {
  let res;
  try {
    res = await fetchFn(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        // Overpass asks for an identifying user agent.
        'User-Agent': 'FurKeeper-admin-osm-import/1.0 (school project)',
      },
      body: `data=${encodeURIComponent(query)}`,
      signal: AbortSignal.timeout(clientTimeoutMs),
    });
  } catch (e) {
    // Our own timeout (TimeoutError/AbortError) or a network error.
    const why = e?.name === 'TimeoutError' || e?.name === 'AbortError'
      ? `no answer in ${Math.round(clientTimeoutMs / 1000)} s`
      : `network error (${e?.message ?? e})`;
    throw new RetryableError(why);
  }
  if (RETRY_STATUSES.has(res.status)) throw new RetryableError(`answered ${res.status}`);
  if (!res.ok) throw new Error(`Overpass (${serverName(url)}) answered ${res.status}. Check the query.`);
  let body;
  try {
    body = await res.json();
  } catch (e) {
    throw new RetryableError(`unreadable answer (${e?.message ?? e})`);
  }
  // Overpass reports its own timeout / memory limit as a 200 with a remark.
  if (typeof body?.remark === 'string' && /runtime error/i.test(body.remark)) {
    throw new RetryableError(`runtime error: ${body.remark.slice(0, 120)}`);
  }
  return body?.elements ?? [];
}

/**
 * Asks Overpass with retries: up to OVERPASS_TRIES per server, waiting
 * OVERPASS_WAITS_MS between tries, then the next server. Returns
 * {elements, server}. fetchFn/sleep/log are swappable for tests.
 */
export async function fetchOverpass(query, {
  fetchFn = fetch,
  sleep = realSleep,
  log = console.log,
  servers = OVERPASS_SERVERS,
  clientTimeoutMs = AREAS[DEFAULT_AREA].clientTimeoutMs,
} = {}) {
  const failures = [];
  for (const url of servers) {
    const name = serverName(url);
    for (let attempt = 1; attempt <= OVERPASS_TRIES; attempt++) {
      if (attempt > 1) await sleep(OVERPASS_WAITS_MS[attempt - 2]);
      try {
        const elements = await askOnce(url, query, fetchFn, clientTimeoutMs);
        log(`Overpass answered from ${name}.`);
        return { elements, server: name };
      } catch (e) {
        if (!(e instanceof RetryableError)) throw e;
        log(`${name} try ${attempt}/${OVERPASS_TRIES}: ${e.message}`);
        failures.push(`${name}: ${e.message}`);
      }
    }
  }
  throw new Error(`All Overpass servers failed (${failures.join('; ')}). Try again later.`);
}

/** Clinics per batch: 499 + 1 adminLog entry = 500 (Firestore's limit). */
export const OSM_BATCH = 499;

/**
 * What a run would do. [found] = osmElementToClinic results; [existing] =
 * Map(clinic id → source) already in Firestore. Verified (admin) clinics are
 * kept as they are.
 */
export function planOsmImport(found, existing) {
  const writes = [];
  const keptVerified = [];
  for (const c of found) {
    if (existing.get(c.id) === 'admin') keptVerified.push(c.id);
    else writes.push({ ...c, isNew: !existing.has(c.id) });
  }
  return { writes, keptVerified };
}

/** One line per clinic for the dry run. */
export function planLine(w) {
  const { lat, lng } = w.data.geo.point;
  const extra = [w.data.kind, w.data.open247 ? '24/7' : null].filter(Boolean).join(', ');
  return `${w.isNew ? 'new' : 'update'}  clinics/${w.id}  ${w.data.name} (${extra}) @ ${lat.toFixed(4)}, ${lng.toFixed(4)}`;
}

/** Batches of [{ref, data}]: up to 499 clinics + their adminLog entry. */
export function buildOsmBatches(db, writes, by, keptVerified) {
  const parts = chunks(writes, OSM_BATCH);
  return parts.map((part, i) => [
    ...part.map((w) => {
      const { lat, lng } = w.data.geo.point;
      return {
        ref: db.collection('clinics').doc(w.id),
        data: {
          ...w.data,
          geo: { geohash: w.data.geo.geohash, point: new GeoPoint(lat, lng) },
          updatedAt: FieldValue.serverTimestamp(),
        },
      };
    }),
    {
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'osm_import', {
        part: i + 1,
        parts: parts.length,
        clinicIds: part.map((w) => w.id),
        added: part.filter((w) => w.isNew).length,
        updated: part.filter((w) => !w.isNew).length,
        keptVerified: i === 0 ? keptVerified.length : 0,
      }),
    },
  ]);
}

async function main() {
  const args = osmArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  const area = AREAS[args.area];
  console.log(`Asking Overpass for vets and pet shops in ${area.label}…`);
  const { elements } = await fetchOverpass(overpassQuery(args.area), {
    clientTimeoutMs: area.clientTimeoutMs,
  });
  const found = new Map();
  for (const el of elements) {
    const c = osmElementToClinic(el);
    if (c) found.set(c.id, c);
  }
  const vets = [...found.values()].filter((c) => c.data.kind === 'vet').length;
  console.log(`Found ${found.size} places on OSM (${vets} vets, ${found.size - vets} pet shops).`);

  // Read-only, also in a dry run: which clinics exist and which are verified.
  const db = openDb(args.project);
  const snap = await db.collection('clinics').select('source').get();
  const existing = new Map(snap.docs.map((d) => [d.id, d.get('source')]));
  const { writes, keptVerified } = planOsmImport([...found.values()], existing);
  const added = writes.filter((w) => w.isNew).length;
  const batches = buildOsmBatches(db, writes, by, keptVerified);

  console.log(
    `${args.apply ? 'Writing' : 'Would write'} ${writes.length} clinics (${added} new, ` +
      `${writes.length - added} updated) + ${batches.length} adminLog entries (by ${by}); ` +
      `keeping ${keptVerified.length} verified clinics as they are.`,
  );
  printSome(writes.map(planLine), args);
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to write.');
    return;
  }
  await commitBatches(db, batches);
  console.log(`Done: wrote ${writes.length} clinics and ${batches.length} adminLog entries.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
