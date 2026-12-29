#!/bin/bash
# tools/test_online.sh <name> <host args> -- <guest args> [-- <second guest args>] : plays one battle in two or three copies of the game and compares them.
# Example: tools/test_online.sh basic --secs=40 --lag=0.05 -- --lag=0.05 --loss=0.03
cd "$(dirname "$0")/.."; NAME=$1; shift; OUT=${OUT:-/tmp}; PORT=$((7800 + RANDOM % 900)); LIMIT=${LIMIT:-170}
who=host; H=(); G=(); G2=(); for x in "$@"; do if [ "$x" = -- ]; then [ $who = host ] && who=guest || who=second; elif [ $who = host ]; then H+=("$x"); elif [ $who = guest ]; then G+=("$x"); else G2+=("$x"); fi; done
P=2; [ $who = second ] && P=3
run() { local log=$1; shift; local h=--headless; [ -n "$WINDOWS" ] && h=; tools/run.sh $LIMIT $h res://tools/test_online.tscn -- "$@" > "$OUT/on_$NAME.$log.log" 2>&1; }
run host --role=host --port=$PORT --people=$P "${H[@]}" & run guest --role=guest --port=$PORT "${G[@]}" & [ $P = 3 ] && run second --role=guest --port=$PORT "${G2[@]}" &
wait
for l in host guest second; do f="$OUT/on_$NAME.$l.log"; [ -f "$f" ] && [ $l != second -o $P = 3 ] && { echo "--- $NAME $l"; grep -vE '^S \[|^Godot Engine|^$|OpenGL|Metal ' "$f" | sort | uniq -c | sort -rn | head -${LINES_MAX:-14} | cut -c1-260; }; done
python3 tools/compare_online.py "$OUT/on_$NAME.host.log" "$OUT/on_$NAME.guest.log"
