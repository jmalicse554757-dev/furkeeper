# Report references and status (BR-31)

Phase 1 has no Cloud Functions, so the admin runs these from the laptop (login and setup:
`tools/README.md`). Both are **dry runs by default**; only `--apply` writes. Every write has an
`adminLog` entry in the same transaction (BR-40). Run from `C:\Projects\School\furkeeper\tools`.

## Assign references (FK-0001, FK-0002, …)
```
npm run report-refs -- --project furkeeper-dev
npm run report-refs -- --project furkeeper-dev --apply
```
Reports without `ref` get the next number, oldest `createdAt` first. The counter is
`counters/reportRefs` (`next`, missing = 1). Each chunk of up to 166 reports is one transaction that
re-reads the counter and the reports, so running it twice never gives two reports the same number.
The owner gets "Your report FK-0042 was received" in Notifications → Updates.

## Change a status
```
npm run report-status -- --project furkeeper-dev --report <reportId> --status in_review
npm run report-status -- --project furkeeper-dev --report <reportId> --status in_review --apply
```
Statuses: `new`, `in_review`, `fixed`, `could_not_reproduce`, `closed`. Adds `{status, at, by}` to
`history` and tells the owner ("Your report FK-0042 is now Fixed"). Setting the same status again is
refused. Reports of erased accounts (`uid: "deleted"`) get no notification.
