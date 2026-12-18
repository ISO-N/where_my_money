"""Generate default full case folding from the vendored Unicode 17.0 source."""
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = root / 'tool/unicode/CaseFolding.txt'
target = root / 'lib/core/text/unicode_case_folding.g.dart'
lines = [
    '// GENERATED from Unicode 17.0.0 CaseFolding.txt; do not edit.',
    '// Source and Unicode license: tool/unicode/. Regenerate with:',
    '// python3 tool/generate_case_folding.py',
    'const unicodeCaseFolding = <int, String>{',
]
for line in source.read_text().splitlines():
    content = line.split('#', 1)[0].strip()
    if not content:
        continue
    code, status, mapping, *_ = (field.strip() for field in content.split(';'))
    if status not in ('C', 'F'):
        continue
    escaped = ''.join('\\u{' + point + '}' for point in mapping.split())
    lines.append("  0x" + code + ": '" + escaped + "',")
lines.append('};')
target.write_text('\n'.join(lines) + '\n')
print('Generated', len(lines) - 5, 'Unicode folding mappings')
