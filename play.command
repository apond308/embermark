#!/bin/bash
# Double-click to play Embermark. Needs Godot 4.8 in /Applications.
cd "$(dirname "$0")" || exit 1
G="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
[ -x "$G" ] || { echo "Godot not found at $G. Install Godot 4.8 or set GODOT to its path."; read -r -p "Press Return to close."; exit 1; }
[ -d .godot/imported ] || "$G" --headless --path "$PWD" --import
exec "$G" --path "$PWD"
