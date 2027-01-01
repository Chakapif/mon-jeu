# pilotes_charge.sh <habile|moyen> <arme> <niveau> : trois nuits entières, sans aucune aide
godot --headless --fixed-fps 60 --path . -s res://scripts/test_grand_siege_combat.gd -- $1 arme=$2 niveau=$3 nuits=3 graine=${4:-11}
