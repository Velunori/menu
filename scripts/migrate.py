"""Preserve the existing menu position when upgrading the panel-only plugin."""
import copy
import json
from pathlib import Path
import sys


def migrate(config):
    result = copy.deepcopy(config)
    layout = result.setdefault('bar', {}).setdefault('layout', {})
    found = False
    for section in ('left', 'center', 'right'):
        rows = layout.get(section, [])
        updated = []
        for entry in rows:
            identifier = entry.get('id') if isinstance(entry, dict) else entry
            if identifier in ('omarchy.menu', 'velunori.menu'):
                if found: continue
                replacement = dict(entry) if isinstance(entry, dict) else {}
                replacement['id'] = 'velunori.menu'
                updated.append(replacement)
                found = True
            else: updated.append(entry)
        if section in layout: layout[section] = updated
    if not found: layout.setdefault('left', []).insert(0, {'id': 'velunori.menu'})
    result['plugins'] = [entry for entry in result.get('plugins', []) if (entry.get('id') if isinstance(entry, dict) else entry) != 'velunori.menu']
    return result


if __name__ == '__main__':
    path = Path(sys.argv[1])
    value = migrate(json.loads(path.read_text()))
    temporary = path.with_suffix(path.suffix + '.velunori-menu.tmp')
    temporary.write_text(json.dumps(value, indent=2) + '\n')
    temporary.chmod(path.stat().st_mode & 0o777)
    temporary.replace(path)
