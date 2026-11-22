// OSM import (Master Plan 12.4, Decisions Nov 16): vets and pet shops in the
// Philippines from OpenStreetMap → clinics/{osm_<type><id>} with source
// "osm". Run from the laptop once, then monthly; never from the app.
//
//   node osm_import/import.mjs --project furkeeper-dev --dry-run
//   node osm_import/import.mjs --project furkeeper-dev
//
// Verified clinics (source "admin") are never overwritten. One adminLog
// entry per run (BR-40). Data © OpenStreetMap contributors (ODbL, BR-45).
import { pathToFileURL } from 'node:url';
import { FieldValue, GeoPoint } from 'firebase-admin/firestore';
import { adminIdentity, logEntry, openDb, parseArgs, writeInBatches } from '../lib/admin.mjs';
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

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const by = args.dryRun ? 'dry-run' : adminIdentity();
  console.log('Asking Overpass for vets and pet shops in the Philippines…');
  const elements = await fetchOverpass();
  const clinics = new Map();
  for (const el of elements) {
    const c = osmElementToClinic(el);
    if (c) clinics.set(c.id, c);
  }
  const vets = [...clinics.values()].filter((c) => c.data.kind === 'vet').length;
  console.log(`Found ${clinics.size} places (${vets} vets, ${clinics.size - vets} pet shops).`);
  if (args.dryRun) {
    console.log('Dry run: nothing written. Sample:', [...clinics.values()].slice(0, 3));
    return;
  }

  const db = openDb(args.project);
  const admin = await db.collection('clinics').where('source', '==', 'admin').select().get();
  const verifiedIds = new Set(admin.docs.map((d) => d.id));
  const docs = [];
  for (const c of clinics.values()) {
    if (verifiedIds.has(c.id)) continue; // never overwrite verified details
    const { lat, lng } = c.data.geo.point;
    docs.push({
      ref: db.collection('clinics').doc(c.id),
      data: {
        ...c.data,
        geo: { geohash: c.data.geo.geohash, point: new GeoPoint(lat, lng) },
        updatedAt: FieldValue.serverTimestamp(),
      },
    });
  }
  await writeInBatches(db, docs);
  await db.collection('adminLog').add(logEntry(by, 'osm_import', {
    written: docs.length,
    skippedVerified: clinics.size - docs.length,
  }));
  console.log(`Wrote ${docs.length} clinics; kept ${clinics.size - docs.length} verified ones.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
