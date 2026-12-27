#!/bin/bash
# tools/balance.sh [out.jsonl] : full headless bot matches, every map with several faction pairs, each pair played from both sides.
# Environment: JOBS=4  SPEED=8  TICKETS=100  BOTS=16  ROUNDS=1 (pairs per map, each played twice)  MAPS="a b"  START=0 (first pair)  EXTRA="more flags"
# tools/balance.py prints the result.
cd "$(dirname "$0")/.."
OUT=${1:-.godot/balance.jsonl}; : > "$OUT"; D="$PWD/.godot/balance"; rm -rf "$D"; mkdir -p "$D"
export SPEED=${SPEED:-8} TICKETS=${TICKETS:-100} BOTS=${BOTS:-16} D EXTRA
MAPS=${MAPS:-$(sed -n 's/^	_m("\([a-z_]*\)".*/\1/p' scripts/core/data.gd)}
PAIRS=(concord,syndicate choir,tidebound syndicate,choir tidebound,concord syndicate,tidebound concord,choir)
one() {
	tools/run.sh 170 --headless --fixed-fps 60 res://main.tscn -- "--auto=$1" "--f=$2" "--bots=$BOTS" "--tickets=$TICKETS" --spectate --stats "--speed=$SPEED" --quit=900 $EXTRA > "$D/$1.$2.$3.log" 2>&1
}
export -f one
N=${START:-0}
for m in $MAPS; do
	for r in $(seq 1 ${ROUNDS:-1}); do
		F=${PAIRS[$((N % 6))]}; N=$((N + 1)); echo "$m $F $r"; echo "$m ${F#*,},${F%,*} $r"
	done
done | xargs -P ${JOBS:-4} -L 1 bash -c 'one $0 $1 $2'
grep -h '^BALANCE' "$D"/*.log | sed 's/^BALANCE //' > "$OUT"
grep -l 'SCRIPT ERROR\|^ERROR' "$D"/*.log | sed 's/^/errors in /'
python3 tools/balance.py "$OUT"
