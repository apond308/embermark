#!/bin/bash
# tools/smoke.sh [map ...] : a short accelerated bot battle on every map in Data.MAPS (or only the maps named).
# Prints per map: script errors, fps, captures, kills. Exit code 1 if any map had script errors, no captures, no kills or no summary.
# Environment: SPEED=3 (time scale)  SECS=90 (battle seconds)  BOTS=16 (per side)  KEEP=1 (print log paths)
#              SHOTS=1 saves shots/smoke_<map>_<n>.png   HEADLESS=1 opens no window (fps then says nothing about rendering)
cd "$(dirname "$0")/.."
SPEED=${SPEED:-3}; SECS=${SECS:-90}; BOTS=${BOTS:-16}
LOGS="$PWD/.godot/smoke"; mkdir -p "$LOGS"
if [ $# -gt 0 ]; then MAPS="$*"; else MAPS=$(sed -n 's/^	_m("\([a-z_]*\)".*/\1/p' scripts/core/data.gd); fi
PAIRS=(concord,syndicate choir,tidebound syndicate,choir tidebound,concord syndicate,concord tidebound,choir)
LIMIT=$((SECS / SPEED * 3 + 60)); BAD=0; N=0
printf '%-16s %-20s %6s %8s %8s %9s %8s %9s %6s %6s %6s\n' map sides errors fps_avg fps_min worst_ms captures kills stuck out result
for m in $MAPS; do
	F=${PAIRS[$((N % ${#PAIRS[@]}))]}; N=$((N + 1)); L="$LOGS/$m.log"
	EXTRA=(); [ -n "$HEADLESS" ] && EXTRA+=(--headless)
	S=(); [ -n "$SHOTS" ] && S=("--shot=smoke_${m}_1:$((SECS / 3))" "--shot=smoke_${m}_2:$((SECS * 2 / 3))")
	tools/run.sh $LIMIT ${EXTRA[@]+"${EXTRA[@]}"} res://main.tscn -- "--auto=$m" "--f=$F" "--bots=$BOTS" --spectate --stats "--speed=$SPEED" "--quit=$SECS" ${S[@]+"${S[@]}"} > "$L" 2>&1
	E=$(grep -c 'SCRIPT ERROR\|^ERROR\|Parse Error' "$L")
	SUM=$(grep '^SUMMARY' "$L" | tail -1)
	get() { echo "$SUM" | sed -n "s/.* $1=\([^ ]*\).*/\1/p"; }
	C=$(get captures); K=$(get kills); R=ok
	if [ -z "$SUM" ]; then R="NO SUMMARY"; elif [ "$E" -gt 0 ]; then R=ERRORS; elif [ "${C:-0}" -eq 0 ]; then R="NO CAPTURES"; elif [ "$K" = "0+0" ]; then R="NO KILLS"; fi
	[ "$R" = ok ] || BAD=1
	printf '%-16s %-20s %6s %8s %8s %9s %8s %9s %6s %6s %6s\n' "$m" "$F" "$E" "$(get fps_avg)" "$(get fps_min)" "$(get worst_ms)" "$C" "$K" "$(get stuck)" "$(get out)" "$R"
	if [ "$E" -gt 0 ]; then grep -A2 'SCRIPT ERROR\|^ERROR\|Parse Error' "$L" | sort | uniq -c | sort -rn | head -8; fi
	[ -n "$KEEP" ] && echo "  log: $L"
done
exit $BAD
