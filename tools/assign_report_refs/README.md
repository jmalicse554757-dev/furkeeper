# Assign report references and update status

Both commands are dry runs by default. Review the output first; add `--apply` only when you are
ready to write to Firestore. Every write is logged to `adminLog` in the same batch.

## Assign references

From the `tools` directory:

```powershell
node assign_report_refs/assign.mjs --project furkeeper-dev
node assign_report_refs/assign.mjs --project furkeeper-dev --apply
```

Unnumbered reports are processed oldest first. The counter is stored at
`counters/reportRefs`; a missing counter starts at 1. Each assigned report gets an owner
notification.

## Update a report status

```powershell
node assign_report_refs/status.mjs --project furkeeper-dev --report <id> --status fixed
node assign_report_refs/status.mjs --project furkeeper-dev --report <id> --status fixed --apply
```

Valid statuses are `new`, `in_review`, `fixed`, `cant_reproduce`, and `closed`. Status changes
append to report history and notify the owner. Production requires `--i-mean-prod`.

The npm aliases `report-refs` and `report-status` should point to these files in `tools/package.json`;
that manifest is maintained by Claude Code.
