"""Portable source-integrity checks. Does not claim to execute the 1C platform."""
import io
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'src'
errors = []
counts = {'xml': 0, 'json': 0, 'bsl': 0, 'schemas': 0, 'printTemplates': 0}

def fail(path, message):
    errors.append(f'{path.relative_to(ROOT)}: {message}')

def local(tag):
    return tag.rsplit('}', 1)[-1]

uuids = {}
for path in sorted(SRC.rglob('*.xml')):
    counts['xml'] += 1
    try:
        tree = ET.parse(path)
        for node in tree.iter():
            value = node.get('uuid')
            if value:
                if value in uuids:
                    fail(path, f'duplicate metadata UUID also in {uuids[value]}')
                else:
                    uuids[value] = str(path.relative_to(ROOT))
        # XML parsers do not themselves validate prefixes inside QName text values.
        # This catches the generator regression that broke native predefined-data loading.
        scopes, pending = [{}], {}
        for event, node in ET.iterparse(path, events=('start-ns', 'start', 'end')):
            if event == 'start-ns':
                pending[node[0]] = node[1]
            elif event == 'start':
                scopes.append({**scopes[-1], **pending})
                pending.clear()
            else:
                value = (node.text or '').strip()
                if local(node.tag) in ('Type', 'TypeSet') and re.fullmatch(r'[\w]+:[\w.]+', value):
                    if value.split(':', 1)[0] not in scopes[-1]:
                        fail(path, f'undeclared QName prefix in {value}')
                scopes.pop()
        if local(tree.getroot().tag) == 'DataCompositionSchema':
            counts['schemas'] += 1
            if not any(local(n.tag) == 'query' and (n.text or '').strip() for n in tree.iter()):
                fail(path, 'composition schema has no query')
    except (ET.ParseError, OSError) as exc:
        fail(path, str(exc))

plural = {'Language': 'Languages', 'DefinedType': 'DefinedTypes', 'Catalog': 'Catalogs', 'Document': 'Documents',
          'CommonModule': 'CommonModules', 'Enum': 'Enums', 'Report': 'Reports', 'DataProcessor': 'DataProcessors',
          'Role': 'Roles', 'Subsystem': 'Subsystems', 'CommonTemplate': 'CommonTemplates',
          'ChartOfAccounts': 'ChartsOfAccounts', 'ChartOfCharacteristicTypes': 'ChartsOfCharacteristicTypes',
          'InformationRegister': 'InformationRegisters', 'AccumulationRegister': 'AccumulationRegisters',
          'AccountingRegister': 'AccountingRegisters'}
configuration = ET.parse(SRC / 'Configuration.xml').getroot()
for child in configuration.iter():
    if local(child.tag) != 'ChildObjects':
        continue
    for entry in child:
        name, kind = (entry.text or '').strip(), local(entry.tag)
        if kind in plural and not (SRC / plural[kind] / (name + '.xml')).is_file():
            fail(SRC / 'Configuration.xml', f'missing registered object {kind}.{name}')

for path in (ROOT / 'definitions').rglob('*.json'):
    if 'other' in path.relative_to(ROOT / 'definitions').parts:
        continue
    counts['json'] += 1
    try:
        json.loads(path.read_text(encoding='utf-8-sig'))
    except (ValueError, OSError) as exc:
        fail(path, str(exc))

for path in SRC.rglob('*.bsl'):
    counts['bsl'] += 1
    try:
        path.read_text(encoding='utf-8-sig')
    except UnicodeError as exc:
        fail(path, str(exc))

counts['printTemplates'] = len(list((SRC / 'CommonTemplates').glob('*/Ext/Template.xml')))
if counts['schemas'] != 10:
    fail(SRC, f'expected 10 real composition schemas, found {counts["schemas"]}')
if counts['printTemplates'] != 6:
    fail(SRC, f'expected 6 spreadsheet print templates, found {counts["printTemplates"]}')

documents = [ROOT / 'README.md', *(ROOT / 'docs').glob('*.md'), *(ROOT / 'openspec').rglob('*.md')]
for path in documents:
    content = path.read_text(encoding='utf-8-sig')
    for link in re.findall(r'(?<!!)\[[^\]]+\]\(([^)]+)\)', content):
        if re.match(r'^[a-zA-Z][\w+.-]*:', link) or link.startswith('#'):
            continue
        target = unquote(link.split('#', 1)[0].strip('<>'))
        if target and not (path.parent / target).exists():
            fail(path, f'broken local Markdown link {target}')

requirements = (ROOT / 'docs/requirements.md').read_text(encoding='utf-8-sig')
required = set(re.findall(r'\| (R\d\d) \|', requirements))
spec = '\n'.join(p.read_text(encoding='utf-8-sig') for p in (ROOT / 'openspec/changes/implement-trade-flow/specs').glob('*/spec.md'))
if required != set(re.findall(r'R\d\d', spec)) or len(required) != 25:
    fail(ROOT / 'docs/requirements.md', 'requirement-to-capability coverage changed')

try:
    tracked = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT).decode('utf-8').split('\0')
    forbidden = [p for p in tracked if p.lower().endswith(('.1cd', '.dt', '.cf', '.epf')) or p in ('.v8-project.json', '.mcp.json')]
    if forbidden:
        fail(ROOT / '.gitignore', f'private databases, local credentials or binaries tracked in Git: {forbidden}')
except (OSError, subprocess.SubprocessError) as exc:
    errors.append(f'Git inventory could not be verified: {exc}')

result = {'scope': 'portable static source integrity; no licensed platform execution', 'counts': counts, 'errors': errors, 'passed': not errors}
output = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'build/static-check.json'
output.parent.mkdir(parents=True, exist_ok=True)
output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps(result, ensure_ascii=False))
sys.exit(bool(errors))
