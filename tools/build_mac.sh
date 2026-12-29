#!/bin/bash
# tools/build_mac.sh : builds builds/Embermark-mac.zip, the game as a Mac app to hand to friends (Apple silicon and Intel).
# Needs Godot's export templates and, for online play, lobby.key in the project folder (never commit it).
cd "$(dirname "$0")/.."; set -e
[ -s lobby.key ] || echo "No lobby.key here: online play will be switched off in this build."
mkdir -p builds; touch builds/.gdignore; rm -rf builds/Embermark.app builds/Embermark-mac.zip
tools/run.sh 110 --headless --export-release macOS builds/Embermark.app > builds/build.log 2>&1 || { tail -20 builds/build.log; exit 1; }
A=builds/Embermark.app
# Godot's own signing lists the add-on's files loosely and macOS then calls the app damaged, so sign again with Apple's tool, inside first.
codesign -d --entitlements builds/entitlements.plist --xml "$A" 2>/dev/null
for f in "$A"/Contents/Frameworks/*; do codesign --force --options runtime --sign - "$f" 2>/dev/null; done
codesign --force --options runtime --entitlements builds/entitlements.plist --sign - "$A" 2>/dev/null
codesign --verify --deep --strict "$A" || { echo "the signature does not hold"; exit 1; }
echo "signature holds"
"$A/Contents/MacOS/Embermark" --headless -- --online-check 2>&1 | grep -E '^ONLINE' || { echo "the built game did not answer"; exit 1; }
ditto -c -k --keepParent "$A" builds/Embermark-mac.zip; ls -lh builds/Embermark-mac.zip | awk '{print $5, $9}'
