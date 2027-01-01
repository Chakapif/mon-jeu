#!/bin/bash
# loin.sh <outils> : ce que coûte, sans fenêtre, ce qui vit à plus de 60 et 120 m du héros
mkdir -p outils/fluidite; cp "$1"/loin.gd outils/fluidite/
timeout 10000 godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/loin.gd -- 150 2>&1 | grep -aE --line-buffered "^LOIN|SCRIPT ERROR|Parse Error"; echo "code ${PIPESTATUS[0]}"
