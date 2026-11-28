"""Plan B: fails when a release binary contains the unreviewed guide drafts
or their banner (they must only be in debug dev builds).

Dart keeps a string with any non-ASCII character (the drafts have "–" and
"’") as UTF-16 in the snapshot, so each phrase is searched as UTF-8 and as
UTF-16LE.

  python3 check_no_draft_guides.py <libapp.so or other binary>...
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
DRAFTS = ROOT / 'tools' / 'guides_seed'

# The banner, plus each draft's title and its first body sentence.
phrases = ['Draft: not vet-reviewed yet']
for md in sorted(DRAFTS.glob('*.md')):
    if md.name == 'README.md':
        continue
    text = md.read_text(encoding='utf-8')
    title = re.search(r'^title:\s*"(.*)"\s*$', text, re.M)
    if not title:
        sys.exit(f'::error::No title in {md}')
    phrases.append(title.group(1))
    body = text.split('\n---\n', 1)[1]
    first = next(l for l in body.splitlines() if l.strip() and not l.startswith('#'))
    phrases.append(first.split('. ')[0])

if len(sys.argv) < 2:
    sys.exit('usage: check_no_draft_guides.py <binary>...')

found = False
for path in sys.argv[1:]:
    data = pathlib.Path(path).read_bytes()
    for p in phrases:
        for enc in ('utf-8', 'utf-16-le'):
            if p.encode(enc) in data:
                print(f'::error::Draft guide text in {path} ({enc}): {p!r}')
                found = True
if found:
    sys.exit(1)
print(f'OK: none of {len(phrases)} draft phrases in {len(sys.argv) - 1} file(s).')
