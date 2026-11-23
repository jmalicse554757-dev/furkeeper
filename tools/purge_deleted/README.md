# Erase deleted accounts after 30 days (BR-36)

Run weekly from `C:\Projects\School\furkeeper\tools` (login and setup: `tools/README.md`).
**Dry run by default**; `--apply` prints the list and asks you to type the project id first.
```
npm run purge-deleted -- --project furkeeper-dev
npm run purge-deleted -- --project furkeeper-dev --apply
```

**Who:** `users/{uid}.deletionRequestedAt` is 30 days old or more **and** the user has not signed in
after asking (Auth `lastSignInTime`). Signed in again → skipped with the reason (the app should have
cleared the field). Admin accounts are skipped.

**What, in this order:** Auth user (already gone = fine) → `counters/{uid}_*` →
`clinics/*/flags/{uid}` → `reports` and `feedback` keep their text, `uid` becomes `"deleted"`
(Master Plan 16.1) → every subcollection of `users/{uid}` (pets, records, consents, devices,
notifications) → `users/{uid}` **last**. If a run stops half-way, the next run finishes the job.

**adminLog:** one `purge_account` entry per erased user: uid, request date and counts of what was
removed. Never a name or email. Nothing personal is printed either (uids and dates only).

Checked on the Firestore + Auth emulators (demo-furkeeper): signed in after the request → skipped;
29 days → skipped; admin → skipped; a half-done user → finished; wrong project id → nothing erased.
