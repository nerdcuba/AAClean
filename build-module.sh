#!/usr/bin/env bash
# Builds the flashable module zip for Magisk / KernelSU / APatch into dist/.
# Usage: ./build-module.sh
set -euo pipefail

cd "$(dirname "$0")"
SRC=module
version=$(sed -n 's/^version=//p' "$SRC/module.prop")
code=$(sed -n 's/^versionCode=//p' "$SRC/module.prop")
engine=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$SRC/system/bin/aaclean")
json_version=$(sed -n 's/.*"version": "\(.*\)".*/\1/p' "$SRC/update.json")
json_code=$(sed -n 's/.*"versionCode": \([0-9]*\).*/\1/p' "$SRC/update.json")

# All version numbers must agree before a release.
if [ "$version" != "v$engine" ] || [ "$version" != "$json_version" ] || [ "$code" != "$json_code" ]; then
	echo "Version mismatch: module.prop=$version/$code engine=v$engine update.json=$json_version/$json_code" >&2
	exit 1
fi

out=dist/AAClean-$version.zip
mkdir -p dist
rm -f "$out"

files=(META-INF module.prop customize.sh action.sh uninstall.sh system webroot)
if command -v zip >/dev/null 2>&1; then
	(cd "$SRC" && zip -qr9 -X "../$out" "${files[@]}")
else
	python3 - "$SRC" "$out" "${files[@]}" <<'PY'
import os, sys, zipfile
src, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for name in names:
        top = os.path.join(src, name)
        paths = [top] if os.path.isfile(top) else [os.path.join(d, f) for d, _, fs in os.walk(top) for f in fs]
        for p in sorted(paths):
            info = zipfile.ZipInfo(os.path.relpath(p, src))
            info.external_attr = (os.stat(p).st_mode & 0xFFFF) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(p, "rb") as fh:
                z.writestr(info, fh.read())
PY
fi
echo "$out"
