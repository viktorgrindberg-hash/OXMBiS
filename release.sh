#!/bin/sh
# Copies the addon from the game folder and publishes the version in its .toc as a GitHub release WowUp can read.
set -e
cd "$(dirname "$0")"
SRC="${1:-C:/Spel/World of Warcraft/_forever_/Interface/AddOns/OXMBiS}"
rm -rf OXMBiS && mkdir OXMBiS && cp "$SRC"/* OXMBiS/
V=$(sed -n 's/^## Version: *//p' OXMBiS/OXMBiS.toc | tr -d '\r')
I=$(sed -n 's/^## Interface: *//p' OXMBiS/OXMBiS.toc | tr -d '\r')
ZIP="OXMBiS-$V-forever.zip"
git add -A
git diff --cached --quiet || git commit -q -m "Version $V"
rm -rf dist && mkdir dist
git archive --format=zip -o "dist/$ZIP" HEAD OXMBiS
printf '{"releases":[{"name":"OXMBiS","version":"%s","filename":"%s","nolib":false,"metadata":[{"flavor":"forever","interface":%s}]}]}\n' "$V" "$ZIP" "$I" > dist/release.json
[ "$2" = "--dry" ] && exit 0
git push -q origin main
gh release create "v$V" "dist/$ZIP" dist/release.json --title "OXM BiS $V" --notes "Version $V" --target main
