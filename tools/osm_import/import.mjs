// OSM import (Master Plan 12.4, Decisions Nov 16): vets and pet shops in the
// Philippines from OpenStreetMap → clinics/{osm_<type><id>} with source
// "osm". Run from the laptop once, then monthly; never from the app.
//
//   npm run osm-import -- --project furkeeper-dev            (dry run: prints the plan)
//   npm run osm-import -- --project furkeeper-dev --apply    (writes)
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

export const OVERPASS_URL = 'https://overpass-api.de/api/interpreter';

/** vet/veterinary tags, pet shops, and places named "vet"/"veterinary". */
export const OVERPASS_QUERY = `[out:json][timeout:300];
area["ISO3166-1"="PH"][admin_level=2]->.ph;
(
  nwr["amenity"="veterinary"](area.ph);
  nwr["shop"="pet"](area.ph);
  nwr["name"~"(^|[^a-z])(vet|veterinary|veterinarian)([^a-z]|$)",i](area.ph);
);
out center tags;`;

const TYPE_LETTER = { node: 'n', way: 'w', relation: 'r' };

function address(tags) {
  if (tags['addr:full']) return tags['addr:full'];
  const street = [tags['addr:housenumber'], tags['addr:street']].filter(Boolean).join(' ');
  const parts = [street, tags['addr:suburb'], tags['addr:city']].filter(Boolean);
  return parts.length ? parts.join(', ') : null;
}

/**
 * One Overpass element → {id, data}, or null when it has no name, no
 * position, or is outside the Philippines. OSM hours are not copied: the app
 * shows "hours not checked" for OSM places (BR-21); only "24/7" is kept.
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
    open247: (tags.opening_hours ?? '').trim() === '24/7',
    species: [],
    verified: false,
  };
  const addr = address(tags);
  if (addr) data.address = addr.slice(0, 200);
  const phone = tags.phone ?? tags['contact:phone'];
  if (phone) data.phone = phone.split(';')[0].trim().slice(0, 40);
  return { id: `osm_${letter}${el.id}`, data };
}

async function fetchOverpass() {
  const res = await fetch(OVERPASS_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      // Overpass asks for an identifying user agent.
      'User-Agent': 'FurKeeper-admin-osm-import/1.0 (school project)',
    },
    body: `data=${encodeURIComponent(OVERPASS_QUERY)}`,
  });
  if (!res.ok) throw new Error(`Overpass answered ${res.status}. Try again later.`);
  return (await res.json()).elements ?? [];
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
  const args = parseArgs(process.argv.slice(2));
  console.log(modeLine(args));
  const by = await adminIdentity(); // checks the login first
  console.log('Asking Overpass for vets and pet shops in the Philippines…');
  const elements = await fetchOverpass();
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
