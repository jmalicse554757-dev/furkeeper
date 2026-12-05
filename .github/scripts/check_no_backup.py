"""F1: fails when the release APK allows Android backup or device transfer.

Reads the compiled manifest with `aapt2 dump xmltree` and checks the
<application> element has allowBackup=false, fullBackupContent=false and a
dataExtractionRules resource (Android 12+). Auth tokens and cached health
data must never reach Google Drive backups or another phone (RA 10173).

  python3 check_no_backup.py <aapt2> <apk>
"""
import re
import subprocess
import sys

if len(sys.argv) != 3:
    sys.exit('usage: check_no_backup.py <aapt2> <apk>')
aapt2, apk = sys.argv[1:]

dump = subprocess.run(
    [aapt2, 'dump', 'xmltree', '--file', 'AndroidManifest.xml', apk],
    check=True, capture_output=True, text=True,
).stdout

# Control: the dump must be our manifest, or this check isn't working.
if 'package="com.joshuamalicse.furkeeper' not in dump:
    sys.exit(f'::error::Control text not found: no FurKeeper package in the manifest dump of {apk}')

# The attribute lines of <application>, up to its first child element.
lines = dump.splitlines()
start = next((i for i, l in enumerate(lines) if l.strip().startswith('E: application')), None)
if start is None:
    sys.exit(f'::error::No <application> element in the manifest dump of {apk}')
attrs = {}
for line in lines[start + 1:]:
    if line.strip().startswith('E: '):
        break
    m = re.search(r'android:(\w+)\(0x[0-9a-f]+\)=(\S+)', line)
    if m:
        attrs[m.group(1)] = m.group(2)

problems = []
if attrs.get('allowBackup') != 'false':
    problems.append(f"allowBackup is {attrs.get('allowBackup', 'missing (default true)')}, must be false")
if attrs.get('fullBackupContent') != 'false':
    problems.append(f"fullBackupContent is {attrs.get('fullBackupContent', 'missing')}, must be false")
if not attrs.get('dataExtractionRules', '').startswith('@'):
    problems.append('dataExtractionRules is missing (Android 12+ backup and device transfer)')

for p in problems:
    print(f'::error::{apk}: {p}')
if problems:
    sys.exit(1)
print(f'OK: backup and device transfer are off in {apk}.')
