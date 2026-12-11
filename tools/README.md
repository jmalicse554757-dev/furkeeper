# FurKeeper admin tools (laptop only)

Scripts for the admin (Joshua). They run on the laptop, never from the app.

- **Login = your own Google account** through Application Default Credentials (ADC). No key file.
- **Every script is a dry run by default**: it prints exactly what it would write and writes nothing.
  Only `--apply` writes.
- Every write goes to `adminLog` in the same batch (who, what, when; BR-40).

## One-time setup (PowerShell)
1. Node 24 (`node -v`).
2. Install the **Google Cloud CLI** for Windows (cloud.google.com/sdk/docs/install → Windows
   installer). Open a **new** PowerShell window afterwards and check `gcloud --version`.
3. Log in. A browser opens: pick the Google account that owns `furkeeper-dev`, then **Allow**.
   ```
   gcloud auth application-default login
   gcloud auth application-default set-quota-project furkeeper-dev
   ```
   The login is saved on this laptop only (in `%APPDATA%\gcloud`), never in the repo. To remove it
   later: `gcloud auth application-default revoke`.
4. In `C:\Projects\School\furkeeper\tools`:
   ```
   npm install
   ```

**Fallback only (if the ADC login can't be used):** Firebase console → Project settings → Service
accounts → **Generate new private key**. Save it **outside** the repo (for example
`C:\Users\<you>\keys\`), then in each new PowerShell window:
```
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\Users\<you>\keys\furkeeper-dev-adminsdk.json"
```
While this is set, it is used instead of the ADC login (`Remove-Item Env:GOOGLE_APPLICATION_CREDENTIALS`
to go back). `.gitignore` blocks `*adminsdk*.json`, `service-account*.json` and every CSV in `tools/`
except the sample. Never commit, paste or share a key.

## 1. OSM import — `osm_import/import.mjs`
Vets (`amenity=veterinary`), pet shops (`shop=pet`) and places named "vet"/"veterinary" in the
Philippines from OpenStreetMap → `clinics/osm_<n|w|r><id>` with `source: "osm"`. Verified clinics
are never overwritten. Run once now, then monthly. Data © OpenStreetMap contributors.
```
npm run osm-import -- --project furkeeper-dev
npm run osm-import -- --project furkeeper-dev --apply
```
The first command is the dry run: "Would write N clinics (A new, B updated) + M adminLog entries",
then the first 20 lines (add `--list` to see all). Check the numbers, then run the second one.
Each batch of up to 499 clinics is written with one `adminLog` entry that lists them.

**Davao only (use this for the demo).** The whole-Philippines query is heavy and the public
Overpass servers often refuse it (error 502). `--area davao` asks only for a box around Davao City
+ nearby (6.90,125.20 → 7.45,125.75), with the same filters and checks:
```
npm run osm-import -- --project furkeeper-dev --area davao
npm run osm-import -- --project furkeeper-dev --area davao --apply
```
Without `--area` it is the whole Philippines (`--area ph`). A Davao run never deletes clinics
elsewhere; it only adds or updates the ones it finds.

**If Overpass is busy.** Each server gets 3 tries (waits 10 s, then 30 s) on 429/502/503/504,
timeouts and network errors, then the next one: overpass-api.de → overpass.kumi.systems →
overpass.private.coffee. The output says which server answered. If all 3 fail, wait 10 minutes and
run it again.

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
| agreed_to_list | yes | yes | Only `yes` rows are loaded, plus `public` for government public offices (official public info and office phone only; Verified only when confirmed_on + confirmed_by are filled, else loaded unverified) |

```
npm run load-clinics -- --project furkeeper-dev --file C:\path\clinics.csv
npm run load-clinics -- --project furkeeper-dev --file C:\path\clinics.csv --apply
```
The first command is the dry run. Every row that isn't `agreed_to_list = yes` is printed with its row
number and why it was skipped; then each clinic as `new`, `update` or `replaces OSM`. A bad row (or
two rows for the same clinic) stops the run, nothing is written, and it says which row and why.
Each clinic is written together with its own `adminLog` entry.
See `load_verified_clinics/sample_clinics.csv` (fake data).

## 3. Reports to re-check — `clinic_flags/report.mjs` (BR-24)
Lists clinics with 3 or more "Report wrong info" flags (read-only, never writes). Call the clinic,
update the tracker, and load it again with script 2.
```
npm run clinic-flags -- --project furkeeper-dev
```

## Demo seed — `demo_seed/seed.mjs`
Fills a **test account** with sample pets and records for the Monday CRUD check and the demo video.
Only ever touches `furkeeper-dev` (it refuses any other project) and only the test account's own
pets at fixed 20-char `DEMO…` ids (derived from a seed name; the tag lives in the id, not a doc
field, so the data still passes `validPet`), so `--reset` removes exactly what it added and nothing a
person entered. Like the app's add-pet batch (BR-07), it moves `users.petCount`/`lastPetId` so
Profile shows the right count and the app can delete a demo pet; `--reset` moves them back. The test
account must already exist (sign in once in the app first). No photos (they stay on the phone). Dry
run unless `--apply`; every write is logged in `adminLog`. If the demo pets are already there,
`--apply` refuses ("Demo pets already exist, run --reset first.") so it can't add a second copy and
push `petCount` up again — run `--reset --apply` first, then seed.

Get the test account's uid from the Firebase console (Authentication → the test user → User UID).
`--today` sets the day the data is built around (defaults to the laptop's date); use the demo day so
one pet shows its birthday card and another its monthly card. It seeds three pets: Rex (dog, birthday
= that day two years ago → birthday card), Luna (cat, born five months before → monthly card), and
Max (dog) with a full history — one record of every type, one due that day, one in 3 days, one
overdue, one "suggested", plus weights for the charts.
```
# see what it would write (nothing is saved):
npm run demo-seed -- --project furkeeper-dev --uid <uid>
# write it, built around the demo day:
npm run demo-seed -- --project furkeeper-dev --uid <uid> --today 2026-12-14 --apply
# remove only the demo data again:
npm run demo-seed -- --project furkeeper-dev --uid <uid> --reset --apply
```

## Tests
`npm test` (no login, no network). `load_verified_clinics` and `clinic_flags` were also run end to
end against the Firestore emulator with the sample CSV (dry run, `--apply`, adminLog check).
