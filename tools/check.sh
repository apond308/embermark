#!/bin/bash
# tools/check.sh <res-relative .gd files...> : parse check with autoloads available
for f in "$@"; do echo "== $f"; "$(dirname "$0")/run.sh" 40 --headless --check-only --script "res://$f" | grep -v '^Godot Engine\|^$'; done
