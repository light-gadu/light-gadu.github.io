#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

mkdir -p debs

# Generate Packages index for rootless iphoneos-arm64 packages.
dpkg-scanpackages -m ./debs /dev/null > Packages

# Normalize Filename paths (strip leading ./) so APT/Sileo resolves cleanly.
python3 - <<'PY'
from pathlib import Path
import hashlib, os

p = Path("Packages")
text = p.read_text(encoding="utf-8")
text = text.replace("Filename: ./debs/", "Filename: debs/")
p.write_text(text, encoding="utf-8")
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
    "Description: Rootless iOS 15/16 tweaks repository.",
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
