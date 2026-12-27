#!/bin/bash
# tools/make_previews.sh [map_id ...] : renders the menu pictures of the maps into previews/. Run again when maps change.
exec "$(dirname "$0")/run.sh" 300 --resolution 640x360 res://tools/make_previews.tscn -- "$@"
