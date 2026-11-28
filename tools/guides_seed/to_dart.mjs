// Plan B: writes app/lib/data/repositories/guide/draft_guide_files.dart from
// the draft guides in this folder, for the debug dev app only (release builds
// drop them). Run after changing a draft:
//
//   npm run guides-dart
//
// app/test/data/repositories/guide/draft_guides_test.dart fails when the Dart
// file and the .md files differ.
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.join(here, '..', '..', 'app', 'lib', 'data', 'repositories', 'guide', 'draft_guide_files.dart');

const names = readdirSync(here).filter((n) => n.endsWith('.md') && n !== 'README.md').sort();
const lines = [
  '// GENERATED from tools/guides_seed/*.md (Plan B). Do not edit by hand:',
  '// draft_guides_test.dart fails when these differ from the .md files.',
  '//',
  '// Debug builds only: the app reaches these through `kDebugMode` checks,',
  '// so release builds drop them (CI greps the release APK).',
  '',
  '/// guideId → the draft file (front matter + Markdown), unreviewed.',
  'const Map<String, String> draftGuideFiles = {',
];
for (const n of names) {
  const text = readFileSync(path.join(here, n), 'utf8');
  if (text.includes("'''")) throw new Error(`${n} contains ''' (can't be a Dart raw string)`);
  lines.push(`  '${n.slice(0, -3)}': r'''${text}''',`);
}
lines.push('};', '');
writeFileSync(out, lines.join('\n'));
console.log(`Wrote ${names.length} drafts to ${path.relative(process.cwd(), out)}`);
