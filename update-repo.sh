#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

mkdir -p debs

# Generate Packages index for rootless iphoneos-arm64 packages.
dpkg-scanpackages -m ./debs /dev/null > Packages

# Normalize Filename paths and enrich every stanza with Sileo fields.
python3 - <<'PY'
from pathlib import Path

BASE = "https://light-gadu.github.io"
HOMEPAGES = {
    "com.light.spatialwallpaper26": "https://github.com/light-gadu/SpatialWallpaper26",
    "com.light.ihapticspro": "https://github.com/light-gadu/iHapticsPro",
    "com.light.glassplayer26": "https://github.com/light-gadu/GlassPlayer26",
    "com.light.rightback": "https://github.com/light-gadu/RightBack",
    "com.light.vanish": "https://github.com/light-gadu/Vanish",
}

p = Path("Packages")
raw = p.read_text(encoding="utf-8")
blocks = [b for b in raw.strip().split("\n\n") if b.strip()]
out_blocks = []

for block in blocks:
    lines = block.splitlines()
    pkg_id = None
    filtered = []
    for line in lines:
        if line.startswith("Filename: ./debs/"):
            line = line.replace("Filename: ./debs/", "Filename: debs/", 1)
        if line.startswith("Package: "):
            pkg_id = line.split(": ", 1)[1].strip()
        if line.startswith(("SileoDepiction:", "Depiction:", "Icon:", "Homepage:", "Tag:")):
            continue
        filtered.append(line)

    if pkg_id:
        dep_json = Path(f"depictions/{pkg_id}.json")
        dep_html = Path(f"depictions/web/{pkg_id}.html")
        icon_png = Path(f"assets/icons/{pkg_id}.png")
        if dep_json.exists():
            filtered.append(f"SileoDepiction: {BASE}/depictions/{pkg_id}.json")
        if dep_html.exists():
            filtered.append(f"Depiction: {BASE}/depictions/web/{pkg_id}.html")
        if icon_png.exists():
            filtered.append(f"Icon: {BASE}/assets/icons/{pkg_id}.png")
        if pkg_id in HOMEPAGES:
            filtered.append(f"Homepage: {HOMEPAGES[pkg_id]}")
        filtered.append("Tag: compatible::ios15, compatible::ios16, purpose::extension")

    out_blocks.append("\n".join(filtered))

p.write_text("\n\n".join(out_blocks) + "\n", encoding="utf-8")
print(f"Enriched {len(out_blocks)} package stanza(s) with SileoDepiction/Depiction/Icon/Homepage/Tag")
PY

gzip -9c Packages > Packages.gz
bzip2 -9c Packages > Packages.bz2
xz -9c Packages > Packages.xz
zstd -19 -f -q Packages -o Packages.zst

# Write APT Release file with valid MD5Sum, SHA1, and SHA256 entries.
python3 - <<'PY'
from pathlib import Path
import hashlib

files = ["Packages", "Packages.gz", "Packages.bz2", "Packages.xz", "Packages.zst"]

def digest(path, algo):
    h = hashlib.new(algo)
    h.update(Path(path).read_bytes())
    return h.hexdigest()

lines = [
    "Origin: Light Gadu Repo",
    "Label: Light Gadu Repo",
    "Suite: stable",
    "Version: 1.0",
    "Codename: ios",
    "Architectures: iphoneos-arm64",
    "Components: main",
    "Description: Open-source rootless iOS 15/16 tweaks repository by Light Gadu.",
]

for header, algo in [("MD5Sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256")]:
    lines.append(f"{header}:")
    for name in files:
        size = Path(name).stat().st_size
        lines.append(f" {digest(name, algo)} {size} {name}")

Path("Release").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("Wrote Release with", len(files), "index files")
PY

echo "Repo metadata updated."
