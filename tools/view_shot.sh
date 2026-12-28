#!/bin/bash
# tools/view_shot.sh <map_id> ... : six eye-level pictures of each map, joined into shots/view_<id>.png
cd "$(dirname "$0")/.."
printf '%s\n' "$@" | xargs -P ${JOBS:-4} -I{} tools/run.sh 90 --resolution 1280x720 res://tools/view_shot.tscn -- "--map={}" | grep -E "VIEW|ERROR|at:"
