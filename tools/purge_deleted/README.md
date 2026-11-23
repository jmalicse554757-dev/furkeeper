# Purge accounts after the deletion grace period

The purge command is a dry run by default. It lists eligible UIDs and their deletion-request dates;
use `--list` to show every candidate. No names or email addresses are printed.

From the `tools` directory:

```powershell
node purge_deleted/purge.mjs --project furkeeper-dev
node purge_deleted/purge.mjs --project furkeeper-dev --list
node purge_deleted/purge.mjs --project furkeeper-dev --apply
```

Before erasing each account, `--apply` checks that the deletion request still exists and is at least
30 days old. It deletes the Auth user first, then removes counters and clinic flags, anonymizes report
and feedback UIDs, and recursively deletes the user's Firestore tree last. The final step writes one
`adminLog` entry only after the erase succeeds. If the Auth user is already missing, the Firestore
cleanup can still finish; admin accounts are skipped.

Production requires `--i-mean-prod`.
