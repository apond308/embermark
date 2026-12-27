#!/bin/bash
# tools/run.sh <seconds> <godot args...> : run Godot on this project with a hard timeout.
# Uses a private background copy (.godot_bg) so test windows render off-screen, silently, without taking focus.
# --headless opens no window but also renders nothing, so screenshots need the default mode.
cd "$(dirname "$0")/.."; T=$1; shift
BG="$PWD/.godot_bg"; G=/Applications/Godot.app/Contents/MacOS/Godot
if [ -x "$BG/GodotBG.app/Contents/MacOS/Godot" ] && [ -f "$BG/nofocus.dylib" ]; then
	G="$BG/GodotBG.app/Contents/MacOS/Godot"; export NOFOCUS="$BG/nofocus.dylib"
	case " $* " in *" --headless "*) ;; *) set -- --position 20000,20000 --audio-driver Dummy "$@";; esac
fi
exec perl -e '$ENV{DYLD_INSERT_LIBRARIES}=$ENV{NOFOCUS} if $ENV{NOFOCUS}; alarm shift; exec @ARGV' "$T" "$G" --path "$PWD" "$@" 2> >(grep -v '^\[nofocus\]') 2>&1
