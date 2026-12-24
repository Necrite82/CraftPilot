"""Compare CraftPilot's generated data with the last commit, and prepare a data release.

  python tools/data_release.py summary      what changed (Markdown on stdout); exit 3 when nothing did
  python tools/data_release.py plausible    exit 0 when the change may be merged without a review
  python tools/data_release.py release      bump the patch version when the current one is published, write its
                                            release notes, changelog entry and archive; prints the version

Only real data counts as a change: a new build line or source revision with the same contents is none.
"""
import os
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools' / 'catalog'))
import compare_catalog  # noqa: E402

TOC = ROOT / 'CraftPilotPro.toc'
CATALOG = {**compare_catalog.FILES, 'herbalism': 'Herbalism', 'skinning': 'Skinning', 'fishing': 'Fishing'}
OTHERS = {'Data/Catalog/Camp.lua': 'Camp features', 'Data/Catalog/Places.lua': 'Crafting places',
          'ThirdParty/Trainers/Trainers.lua': 'Trainers',
          'ThirdParty/Gathering/Gathering.lua': 'Gathering'}
# What a recipe is made of and how it skills. The client hotfixes a handful at a time; when more change at once, the
# source may have lost its hotfixes (December 2026: 29 recipes fell back to their old materials).
CORE = {'mats': 'materials', 'colors': 'skill colours', 'learn': 'skill to learn', 'makes': 'product', 'yield': 'amount'}
MAX_CORE = 20
# At most this share of recipes, ways to learn, trainers or camp features may disappear without a review.
MAX_LOSS = 0.05


def git_bytes(path):
    return subprocess.run(['git', 'show', f'HEAD:{path}'], cwd=ROOT, capture_output=True, check=True).stdout


def body(data):
    """The file without comments and build stamps."""
    lines = data.decode('utf-8').replace('\r\n', '\n').split('\n')
    return [re.sub(r'\s--\s.*$', '', line) for line in lines
            if line.strip() and not re.match(r'\s*(--|built = |build = )', line)]


def entries(data):
    return sum(1 for line in body(data) if re.match(r'\s*[\[{]', line))


def collect():
    """rows for the notes, problems that need a review"""
    rows, problems = [], []
    core = {}
    lost_ways = total_ways = 0
    with tempfile.TemporaryDirectory() as folder:
        for key, name in CATALOG.items():
            path = f'Data/Catalog/{name}.lua'
            old, new = git_bytes(path), (ROOT / path).read_bytes()
            if body(old) == body(new):
                continue
            old_path = Path(folder) / f'{name}.lua'
            old_path.write_bytes(old)
            ours, theirs = compare_catalog.load(ROOT / path), compare_catalog.load(old_path)
            added, gone, both, diffs = compare_catalog.compare(key, ours, theirs)
            parts = [f'new recipes {len(added)}'] if added else []
            parts += [f'removed {len(gone)}'] if gone else []
            parts += [f'{label} changed for {len(diffs[k])}' for k, label in CORE.items() if diffs[k]]
            if diffs['get']:
                parts.append(f'ways to learn changed for {len(diffs["get"])}')
            rows.append((name, ', '.join(parts) or 'small corrections'))
            for k in CORE:
                for row in diffs[k]:
                    core.setdefault((name, row[0]), set()).add(k)
            count = len(theirs['recipes'])
            if len(gone) > count * MAX_LOSS:
                problems.append(f'{name}: {len(gone)} of {count} recipes are gone')
            lost_ways += sum(1 for _, now, before in diffs['get'] if before and not now)
            total_ways += sum(1 for spell in both if theirs['recipes'][spell].get('get'))
    if len(core) > MAX_CORE:
        kinds = Counter(CORE[k] for changed in core.values() for k in changed)
        problems.append(f'{len(core)} recipes changed at once (' + ', '.join(f'{k} {n}' for k, n in kinds.items()) + ')')
    if lost_ways > total_ways * MAX_LOSS:
        problems.append(f'{lost_ways} of {total_ways} recipes have no way to learn them any more')
    for path, label in OTHERS.items():
        old, new = git_bytes(path), (ROOT / path).read_bytes()
        if body(old) == body(new):
            continue
        before, after = entries(old), entries(new)
        rows.append((label, f'{before} → {after} entries' if before != after else 'small corrections'))
        if after < before * (1 - MAX_LOSS):
            problems.append(f'{label}: {before} → {after} entries')
    return rows, problems


def released(version):
    headers = {'User-Agent': 'CraftPilot-data'}
    token = os.environ.get('GITHUB_TOKEN') or os.environ.get('GH_TOKEN')
    if token:
        headers['Authorization'] = f'Bearer {token}'
    request = urllib.request.Request(f'https://api.github.com/repos/Necrite82/CraftPilot/releases/tags/v{version}',
                                     headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=60):
            return True
    except urllib.error.HTTPError as error:
        # only a missing tag means "not released"; a rate limit must not reuse a version
        if error.code == 404:
            return False
        raise


def replace(path, old, new):
    text = path.read_text(encoding='utf-8')
    if old not in text:
        raise SystemExit(f'{path.name} does not mention {old}')
    path.write_text(text.replace(old, new), encoding='utf-8', newline='')


def release(rows):
    current = re.search(r'^## Version: *(\S+)', TOC.read_text(encoding='utf-8'), re.M).group(1)
    version = current
    if released(current):
        major, minor, patch = (int(x) for x in current.split('.'))
        version = f'{major}.{minor}.{patch + 1}'
        replace(TOC, f'## Version: {current}', f'## Version: {version}')
        replace(ROOT / 'Core/Updates.lua', f'tocVersion or "{current}"', f'tocVersion or "{version}"')
        # whatever version the download page names: a hand-made release may have left it behind
        page = ROOT / 'dist/README.md'
        page.write_text(re.sub(r'(CraftPilot[ -])\d+\.\d+\.\d+', rf'\g<1>{version}', page.read_text(encoding='utf-8')),
                        encoding='utf-8', newline='')
        (ROOT / f'dist/CraftPilot-{current}.zip').unlink(missing_ok=True)
    intro = 'Data update, built automatically from the newest sources:'
    data = [intro, ''] + [f'- **{label}:** {detail}' for label, detail in rows]
    notes = ROOT / f'docs/RELEASE_{version}.md'
    # notes written by hand for a version that is not out yet stay on top
    kept = notes.read_text(encoding='utf-8').split(intro)[0].rstrip() if notes.exists() else f'## CraftPilot {version}'
    notes.write_text(kept + '\n\n' + '\n'.join(data) + '\n', encoding='utf-8', newline='')
    log = ROOT / 'CHANGELOG.md'
    text = log.read_text(encoding='utf-8')
    if f'## {version}\n' not in text:
        entry = '- Datenaktualisierung: ' + ', '.join(label for label, _ in rows) + '.'
        log.write_text(text.replace('# Changelog\n', f'# Changelog\n\n## {version}\n\n{entry}\n', 1),
                       encoding='utf-8', newline='')
    subprocess.run([sys.executable, str(ROOT / 'tools/build_release.py')], check=True, stdout=sys.stderr)
    print(version)


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    command = sys.argv[1] if len(sys.argv) > 1 else 'summary'
    if command not in ('summary', 'plausible', 'release'):
        raise SystemExit(__doc__)
    rows, problems = collect()
    if command == 'summary':
        if not rows:
            sys.exit(3)
        for label, detail in rows:
            print(f'- **{label}:** {detail}')
    elif command == 'plausible':
        for problem in problems:
            print(problem)
        sys.exit(1 if problems else 0)
    else:
        release(rows)


if __name__ == '__main__':
    main()
