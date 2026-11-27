# Load clinics from the outreach CSV

Run a dry run first, then add `--apply` only after checking the proposed rows:

```sh
node load_verified_clinics/load.mjs --project furkeeper-dev --file clinics.csv
node load_verified_clinics/load.mjs --project furkeeper-dev --file clinics.csv --apply
```

The `agreed_to_list` value `public` is only for government public offices listed from their official public information. Use only the office's official public phone number. A public listing does not make the office verified: the Verified badge is set only after FurKeeper confirms it by call, email, or Facebook message. Put the proof date in `confirmed_on` and the confirmation method in `confirmed_by`. If either confirmation value is empty, the office loads with `verified: false` and no `lastChecked`.
