"""Run with Python 3 + polib and GNU msgfmt, from any directory."""
from pathlib import Path
import re
import subprocess
import polib

base = Path(__file__).resolve().parents[2] / "priv/localisation"
catalogues = sorted((base / "zh_TW/LC_MESSAGES").glob("*.po"))
if not catalogues:
    raise SystemExit("Missing zh_TW language pack")
total = 0
problems = []


def variables(text):
    return sorted(re.findall(r"%\{[^}]+\}|%[sd]", text))


for path in catalogues:
    subprocess.run(["msgfmt", "--check-format", "-o", "/dev/null", str(path)], check=True)
    po = polib.pofile(str(path))
    if po.metadata.get("Language") != "zh_TW" or po.metadata.get("Plural-Forms") != "nplurals=1; plural=0;":
        problems.append((path.name, "locale or plural rules"))
    seen = set()
    for entry in po:
        if entry.obsolete:
            continue
        key = (entry.msgctxt, entry.msgid)
        value = entry.msgstr_plural.get(0, "") if entry.msgid_plural else entry.msgstr
        if key in seen or not value.strip() or "fuzzy" in entry.flags:
            problems.append((path.name, "duplicate, fuzzy or empty", key))
        if variables(entry.msgid_plural or entry.msgid) != variables(value):
            problems.append((path.name, "variables", key))
        # Unambiguous simplified variants previously found in the Taiwan catalogues.
        if re.search("[链图视点赞无频动认码邮带处数对没类个设户记吗隐静态现扩读头横异长请联员启关题组据经验证实册]", value):
            problems.append((path.name, "simplified characters", key))
        seen.add(key)
    for ext in [".pot", ".po"]:
        template = base / (path.stem + ext)
        if template.exists():
            for entry in polib.pofile(str(template)):
                if not entry.obsolete and (entry.msgctxt, entry.msgid) not in seen:
                    problems.append((path.name, "missing", entry.msgid))
    total += len(seen)
    print(path.stem, len(seen))
for template in base.glob("*.pot"):
    if not any(p.stem == template.stem for p in catalogues) and any(
        not entry.obsolete for entry in polib.pofile(str(template))
    ):
        problems.append((template.name, "missing catalogue"))
print(f"{len(catalogues)} catalogues, {total} entries, {len(problems)} problems")
for problem in problems:
    print(problem)
raise SystemExit(bool(problems))
