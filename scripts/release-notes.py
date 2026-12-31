"""Generate notes for a tagged Aura build from the matching changelog entry."""
import hashlib
import os
from pathlib import Path
import re

version = Path("version.txt").read_text().strip()
tag = os.environ["GITHUB_REF_NAME"]
if not re.fullmatch(r"\d+\.\d+\.\d+(?:-(?:alpha|beta|rc)\.\d+)?", version) or tag != f"v{version}":
    raise SystemExit(f"Tag {tag} does not match a supported Aura version in version.txt ({version})")

sections = re.split(r"^## +", Path("CHANGELOG.md").read_text(), flags=re.MULTILINE)
for section in sections[1:]:
    heading, _, body = section.partition("\n")
    if re.match(rf"^(?:\[{re.escape(version)}\]|{re.escape(version)}(?:\s|$))", heading):
        break
else:
    raise SystemExit(f"No CHANGELOG.md section for {version}")
if not body.strip():
    raise SystemExit("Empty release notes")

binary = Path("built/Aura2.dylib").read_bytes()
if not binary or version.encode() + b"\0" not in binary:
    raise SystemExit("Aura2.dylib does not contain the expected version")
tree = f"https://github.com/{os.environ['GITHUB_REPOSITORY']}/tree/{os.environ['GITHUB_SHA']}"
print(body.strip())
print(f"\n[Исходный код]({tree}) · [Лицензия]({tree}/LICENSE) · [Авторство]({tree}/NOTICE)")
print(f"\nSHA-256 файла `Aura2.dylib`\n\n`{hashlib.sha256(binary).hexdigest()}`")
