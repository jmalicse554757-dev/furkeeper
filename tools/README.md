# FurKeeper admin tools (laptop only)

Scripts for the admin (Joshua). They run on the laptop, never from the app, and need the
**admin service-account key**. The key file stays outside the repo (for example in
`C:\Users\<you>\keys\`), is never committed, pasted, or shared. `.gitignore` also blocks
`*adminsdk*.json`, `service-account*.json` and every CSV in `tools/` except the sample.

Every change to `clinics` writes `adminLog` (who, what, when; BR-40).

## One-time setup
1. Node 24 (`node -v`).
2. Firebase console → Project settings → Service accounts → **Generate new private key** for
   `furkeeper-dev`. Save it outside the repo.
3. In PowerShell, in `C:\Projects\School\furkeeper\tools`:
   ```
   npm install
   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\Users\<you>\keys\furkeeper-dev-adminsdk.json"
   ```
   (Set it again in each new PowerShell window. Never put the path or the key in a file in the repo.)

## 1. OSM import — `osm_import/import.mjs`
Vets (`amenity=veterinary`), pet shops (`shop=pet`) and places named "vet"/"veterinary" in the
Philippines from OpenStreetMap → `clinics/osm_<n|w|r><id>` with `source: "osm"`. Verified clinics
are never overwritten. Run once now, then monthly. Data © OpenStreetMap contributors.
```
npm run osm-import -- --project furkeeper-dev --dry-run
npm run osm-import -- --project furkeeper-dev
```
If Overpass is busy (error 429/504), wait 10 minutes and run it again.

## 2. Verified clinics — `load_verified_clinics/load.mjs`
From the Clinic outreach tracker: **File → Download → Comma-separated values (.csv)**. Save it
outside the repo or in `tools/` (CSV files there are ignored by git). The first row must be exactly:

```
clinic_id,osm_id,name,kind,address,landmark,lat,lng,phone,hours,open_247,species,confirmed_on,confirmed_by,agreed_to_list
```

| Column | Required | Example | Notes |
|---|---|---|---|
| clinic_id | no | | Leave empty for new clinics; fill it to update one already loaded |
| osm_id | no | n123456 | If the clinic is on OSM: its node/way id, so the verified data replaces the OSM entry |
| name | yes | Sample Animal Hospital | |
| kind | yes | vet | `vet` or `petshop` |
| address | no | Street, Barangay, Davao City | |
| landmark | no | the mall | Shown as "Near …" |
| lat, lng | yes | 7.0750, 125.6130 | Google Maps → right-click the pin → copy the numbers |
| phone | no | (082) 000 0000 | **Business phone only** (BR-45) |
| hours | no | Mon–Sat 8 AM–6 PM | As the clinic said |
| open_247 | yes | yes / no | |
| species | no | dog;cat;rabbit | `dog cat rabbit bird hamster reptile other`, `;`-separated |
| confirmed_on | yes | 2026-11-20 | Date the clinic confirmed (YYYY-MM-DD); becomes lastChecked |
| confirmed_by | yes | facebook | `call`, `email` or `facebook` (keep the reply as proof) |
| agreed_to_list | yes | yes | Only `yes` rows are loaded |

```
npm run load-clinics -- --project furkeeper-dev --file C:\path\clinics.csv --dry-run
npm run load-clinics -- --project furkeeper-dev --file C:\path\clinics.csv
```
A bad row stops the run (nothing is written) and says which row and why.
See `load_verified_clinics/sample_clinics.csv` (fake data).

## 3. Reports to re-check — `clinic_flags/report.mjs` (BR-24)
Lists clinics with 3 or more "Report wrong info" flags (read-only). Call the clinic, update the
tracker, and load it again with script 2.
```
npm run clinic-flags -- --project furkeeper-dev
```

## Tests
`npm test` (no key, no network). The scripts were also run end to end against the Firestore
emulator with the sample CSV.
