// Load verified clinics (BR-21, BR-45; Decisions Nov 16): the CSV Joshua
// downloads from the Clinic outreach tracker → clinics/{id} with
// source "admin", verified: true, plus one adminLog entry each (BR-40).
//
//   npm run load-clinics -- --project furkeeper-dev --file clinics.csv           (dry run)
//   npm run load-clinics -- --project furkeeper-dev --file clinics.csv --apply   (writes)
//
// Rows with agreed_to_list = yes or public are loaded; every other row is
// listed with the reason it was skipped. Any bad row stops the whole run
// (nothing written) and is listed by row number. Each clinic is written in
// the same batch as its adminLog entry.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { FieldValue, GeoPoint, Timestamp } from 'firebase-admin/firestore';
import {
  adminIdentity, chunks, commitBatches, logEntry, modeLine, openDb, parseArgs, printSome,
} from '../lib/admin.mjs';
import { csvObjects } from '../lib/csv.mjs';
import { encodeGeohash, inPhilippines } from '../lib/geohash.mjs';

/** The exact CSV header (first row), in this order. */
export const COLUMNS = [
  'clinic_id', 'osm_id', 'name', 'kind', 'address', 'landmark', 'lat', 'lng', 'phone',
  'hours', 'open_247', 'species', 'confirmed_on', 'confirmed_by', 'agreed_to_list',
];

const SPECIES = ['dog', 'cat', 'rabbit', 'bird', 'hamster', 'reptile', 'other'];
const CONFIRMED_BY = ['call', 'email', 'facebook'];
const yes = (v) => ['yes', 'y', 'true', '1'].includes((v ?? '').toLowerCase());

function slug(name) {
  return name.toLowerCase().normalize('NFKD').replace(/[^a-z0-9]+/g, '_')
    .replace(/^_|_$/g, '').slice(0, 40);
}

/**
 * One CSV row → {id, data, confirmedBy, listing} or {error}. Rows not
 * approved for listing → {skip: reason} (BR-45).
 */
export function rowToClinic(row) {
  const listingValue = (row.agreed_to_list ?? '').trim().toLowerCase();
  const listing = listingValue === 'public' ? 'public' : yes(row.agreed_to_list) ? 'agreed' : null;
  if (!listing) {
    const v = (row.agreed_to_list ?? '').trim();
    return { skip: v ? `agreed_to_list is "${v}", not yes or public` : 'agreed_to_list is empty' };
  }
  const errors = [];
  const name = (row.name ?? '').trim();
  if (!name) errors.push('name is empty');
  const kind = (row.kind || 'vet').toLowerCase();
  if (!['vet', 'petshop'].includes(kind)) errors.push('kind must be vet or petshop');
  const lat = Number(row.lat);
  const lng = Number(row.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || !inPhilippines(lat, lng)) {
    errors.push('lat/lng must be numbers inside the Philippines (e.g. 7.0731, 125.6128)');
  }
  const species = (row.species ?? '').toLowerCase().split(/[;,]/).map((s) => s.trim()).filter(Boolean);
  const badSpecies = species.filter((s) => !SPECIES.includes(s));
  if (badSpecies.length) errors.push(`unknown species: ${badSpecies.join(', ')}`);
  const confirmedOn = (row.confirmed_on ?? '').trim();
  const confirmedBy = (row.confirmed_by ?? '').toLowerCase().trim();
  const hasConfirmation = Boolean(confirmedOn && (row.confirmed_by ?? '').trim());
  // Only one of the two filled is almost always a typo: stop instead of
  // quietly loading the office as unverified.
  if (listing === 'public' && !hasConfirmation && (confirmedOn || confirmedBy)) {
    errors.push('fill both confirmed_on and confirmed_by, or leave both empty');
  }
  let date = null;
  if (listing === 'agreed' || hasConfirmation) {
    date = /^\d{4}-\d{2}-\d{2}$/.test(confirmedOn) ? new Date(`${confirmedOn}T00:00:00+08:00`) : null;
    if (!date || Number.isNaN(date.getTime()) || date > new Date()) {
      errors.push('confirmed_on must be a past date like 2026-11-20');
    }
    if (!CONFIRMED_BY.includes(confirmedBy)) errors.push('confirmed_by must be call, email or facebook');
  }
  if (errors.length) return { error: errors.join('; ') };

  const osmId = (row.osm_id ?? '').trim();
  const id = (row.clinic_id ?? '').trim() || (osmId ? `osm_${osmId}` : `adm_${slug(name)}`);
  const data = {
    name: name.slice(0, 120),
    kind,
    source: 'admin',
    geo: { geohash: encodeGeohash(lat, lng), point: { lat, lng } },
    open247: yes(row.open_247),
    species: [...new Set(species)],
    verified: listing === 'agreed' || hasConfirmation,
  };
  if (data.verified) data.lastChecked = date;
  for (const [key, max] of [['address', 200], ['landmark', 120], ['phone', 40], ['hours', 120]]) {
    const v = (row[key] ?? '').trim();
    if (v) data[key] = v.slice(0, max);
  }
  if (osmId) data.osmId = osmId;
  return { id, data, confirmedBy: data.verified ? confirmedBy : null, listing };
}

/** Checks every row: {clinics, skipped: [line], errors: [line]}. */
export function checkRows(rows) {
  const clinics = [];
  const skipped = [];
  const errors = [];
  rows.forEach((row, i) => {
    const label = `Row ${i + 2} (${(row.name ?? '').trim() || 'no name'})`;
    const r = rowToClinic(row);
    if (r.skip) skipped.push(`${label}: skipped, ${r.skip}`);
    else if (r.error) errors.push(`${label}: ${r.error}`);
    else clinics.push(r);
  });
  const seen = new Map();
  for (const c of clinics) {
    if (seen.has(c.id)) errors.push(`Two rows load the same clinic id ${c.id}: "${seen.get(c.id)}" and "${c.data.name}"`);
    seen.set(c.id, c.data.name);
  }
  return { clinics, skipped, errors };
}

/** Clinics per batch: 250 clinics + 250 adminLog entries = 500. */
export const LOAD_BATCH = 250;

/** Batches of [{ref, data}]: each clinic next to its adminLog entry. */
export function buildLoadBatches(db, clinics, by, existing) {
  return chunks(clinics, LOAD_BATCH).map((part) => part.flatMap((c) => [
    {
      ref: db.collection('clinics').doc(c.id),
      data: {
        ...c.data,
        geo: { geohash: c.data.geo.geohash, point: new GeoPoint(c.data.geo.point.lat, c.data.geo.point.lng) },
        updatedAt: FieldValue.serverTimestamp(),
        ...(c.data.lastChecked ? { lastChecked: Timestamp.fromDate(c.data.lastChecked) } : {}),
      },
    },
    {
      ref: db.collection('adminLog').doc(),
      data: logEntry(by, 'verify_clinic', {
        clinicId: c.id,
        replaced: existing.get(c.id) ?? null, // "osm", "admin" or null (new)
        confirmedBy: c.confirmedBy,
        confirmedOn: c.data.lastChecked ? Timestamp.fromDate(c.data.lastChecked) : null,
        listing: c.listing,
      }),
    },
  ]));
}

function planLine(c, existing) {
  const was = existing.get(c.id);
  const what = was === 'osm' ? 'replaces OSM' : was ? 'update' : 'new';
  const listing = c.listing === 'public' ? 'public  ' : '';
  return `${listing}${what}  clinics/${c.id}  ${c.data.name} (${c.data.kind}${c.data.open247 ? ', 24/7' : ''})`;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.file) throw new Error('Pass --file <the CSV from the Clinic outreach tracker>.');
  console.log(modeLine(args));
  const rows = csvObjects(readFileSync(args.file, 'utf8'));
  const header = Object.keys(rows[0] ?? {});
  const missing = COLUMNS.filter((c) => !header.includes(c));
  if (missing.length) throw new Error(`The CSV is missing columns: ${missing.join(', ')}`);

  const { clinics, skipped, errors } = checkRows(rows);
  for (const line of skipped) console.log(`  ${line}`);
  if (errors.length) {
    console.error(['Nothing written. Fix these rows first:', ...errors].join('\n'));
    process.exit(1);
  }

  const by = await adminIdentity(); // checks the login first
  const db = openDb(args.project);
  // Read-only, also in a dry run: new, update, or replacing an OSM entry.
  const existing = new Map();
  for (const part of chunks(clinics.map((c) => c.id), 100)) {
    const snaps = await db.getAll(...part.map((id) => db.collection('clinics').doc(id)));
    for (const d of snaps) if (d.exists) existing.set(d.id, d.get('source'));
  }
  const unverifiedCount = clinics.filter((clinic) => !clinic.data.verified).length;
  const writeSummary = unverifiedCount
    ? `${args.apply ? 'Writing' : 'Would write'} ${clinics.length} clinics (${clinics.length - unverifiedCount} verified) + `
    : `${args.apply ? 'Writing' : 'Would write'} ${clinics.length} verified clinics + `;
  console.log(`${writeSummary}${clinics.length} adminLog entries (by ${by}); ${skipped.length} rows skipped.`);
  printSome(clinics.map((c) => planLine(c, existing)), args);
  if (!args.apply) {
    console.log('Dry run: nothing written. Run again with --apply to write.');
    return;
  }
  if (!clinics.length) return;
  await commitBatches(db, buildLoadBatches(db, clinics, by, existing));
  console.log(`Done: loaded ${clinics.length} verified clinics and wrote ${clinics.length} adminLog entries.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
