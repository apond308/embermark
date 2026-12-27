#!/bin/bash
# tools/sheet.sh <out.png> <columns> <cell width> <image> ... : joins pictures into one contact sheet.
cd "$(dirname "$0")/.."; tools/run.sh 60 --headless -s res://tools/sheet.gd -- "$@" | grep -E "sheet|missing"
