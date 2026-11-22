// Load verified clinics (BR-21, BR-45; Decisions Nov 16): the CSV Joshua
// downloads from the Clinic outreach tracker → clinics/{id} with
// source "admin", verified: true, plus one adminLog entry each (BR-40).
//
//   node load_verified_clinics/load.mjs --project furkeeper-dev --file clinics.csv --dry-run
//   node load_verified_clinics/load.mjs --project furkeeper-dev --file clinics.csv
//
// Only rows with agreed_to_list = yes are loaded. Any bad row stops the whole
// run (nothing written) and is listed by row number.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { FieldValue, GeoPoint, Timestamp } from 'firebase-admin/firestore';
import { adminIdentity, logEntry, openDb, parseArgs, writeInBatches } from '../lib/admin.mjs';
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
 * One CSV row → {id, data, confirmedBy} or {error}. Rows not agreed to be
 * listed → {skip: true}.
 */
export function rowToClinic(row) {
  if (!yes(row.agreed_to_list)) return { skip: true };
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
  const date = /^\d{4}-\d{2}-\d{2}$/.test(confirmedOn) ? new Date(`${confirmedOn}T00:00:00+08:00`) : null;
  if (!date || Number.isNaN(date.getTime()) || date > new Date()) {
    errors.push('confirmed_on must be a past date like 2026-11-20');
  }
  const confirmedBy = (row.confirmed_by ?? '').toLowerCase().trim();
  if (!CONFIRMED_BY.includes(confirmedBy)) errors.push('confirmed_by must be call, email or facebook');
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
    verified: true,
    lastChecked: date,
  };
  for (const [key, max] of [['address', 200], ['landmark', 120], ['phone', 40], ['hours', 120]]) {
    const v = (row[key] ?? '').trim();
    if (v) data[key] = v.slice(0, max);
  }
  if (osmId) data.osmId = osmId;
  return { id, data, confirmedBy };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.file) throw new Error('Pass --file <the CSV from the Clinic outreach tracker>.');
  const rows = csvObjects(readFileSync(args.file, 'utf8'));
  const header = Object.keys(rows[0] ?? {});
  const missing = COLUMNS.filter((c) => !header.includes(c));
  if (missing.length) throw new Error(`The CSV is missing columns: ${missing.join(', ')}`);

  const clinics = [];
  const errors = [];
  let skipped = 0;
  rows.forEach((row, i) => {
    const r = rowToClinic(row);
    if (r.skip) skipped++;
    else if (r.error) errors.push(`Row ${i + 2} (${row.name || 'no name'}): ${r.error}`);
    else clinics.push(r);
  });
  if (errors.length) {
    console.error(`Nothing written. Fix these rows first:\n${errors.join('\n')}`);
    process.exit(1);
  }
  console.log(`${clinics.length} clinics to load; ${skipped} rows skipped (not agreed to be listed).`);
  if (args.dryRun) {
    for (const c of clinics) console.log(`  ${c.id}: ${c.data.name} (${c.data.kind}${c.data.open247 ? ', 24/7' : ''})`);
    console.log('Dry run: nothing written.');
    return;
  }

  const by = adminIdentity();
  const db = openDb(args.project);
  await writeInBatches(db, clinics.map((c) => ({
    ref: db.collection('clinics').doc(c.id),
    data: {
      ...c.data,
      geo: { geohash: c.data.geo.geohash, point: new GeoPoint(c.data.geo.point.lat, c.data.geo.point.lng) },
      lastChecked: Timestamp.fromDate(c.data.lastChecked),
      updatedAt: FieldValue.serverTimestamp(),
    },
  })));
  await writeInBatches(db, clinics.map((c) => ({
    ref: db.collection('adminLog').doc(),
    data: logEntry(by, 'verify_clinic', {
      clinicId: c.id,
      confirmedBy: c.confirmedBy,
      confirmedOn: Timestamp.fromDate(c.data.lastChecked),
    }),
  })));
  console.log(`Loaded ${clinics.length} verified clinics and wrote ${clinics.length} adminLog entries.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
