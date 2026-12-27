#!/bin/bash
# tools/map_shot.sh <map_id> : writes shots/<id>_over.png and shots/<id>_p0..2.png
exec "$(dirname "$0")/run.sh" 90 --resolution 1280x720 res://tools/map_shot.tscn -- "--map=$1"
