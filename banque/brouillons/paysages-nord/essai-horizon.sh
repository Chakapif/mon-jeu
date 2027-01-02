# essai-horizon.sh : importe la copie et photographie le pic et le volcan
O=$(cd "$(dirname "$0")"; pwd); mkdir -p photos_horizon; cp "$O/essai-horizon.gd" .
godot --headless --path . --import 2>&1 | grep -i "pic_glace\|volcan\|fumee\|lointaine\|error" | head -20
mkdir -p photos_horizon/import; cp assets/mondes_modeles/{pic_glace,volcan,fumee,montagne_lointaine}*.{import,uid} photos_horizon/import/
godot --path . --resolution 1280x720 --fixed-fps 30 --script essai-horizon.gd 2>&1 | grep --line-buffered "PHOTO\|SCRIPT ERROR\|SHADER\|hader error\|volcan\|fumee\|montagne"
true
