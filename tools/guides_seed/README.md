# Guide seed drafts

These Markdown files are starting content for the app's pet care guide collection. They are drafts until a licensed vet reviews them. Keep `published` set to `false` and leave the review fields empty until that review happens. See the Upload section for the upload command.

## Upload

Drafts stay local. Only vet-reviewed files with `published: true`, `reviewedBy`, and `reviewedAt` are uploaded.

Always do a dry run first:

```sh
npm run guides-seed -- --project furkeeper-dev
```

When the plan looks right, apply it:

```sh
npm run guides-seed -- --project furkeeper-dev --apply
```
