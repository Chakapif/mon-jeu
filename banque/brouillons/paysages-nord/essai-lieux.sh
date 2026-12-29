# essai-lieux.sh : pose le col et le canyon dans la copie, l'importe et photographie
O=$(cd "$(dirname "$0")"; pwd); mkdir -p photos_lieux; cp -r "$O/lieux/." .; cp "$O/essai-lieux.gd" "$O/ruban.gd" .
python3 "$O/poser-lieux.py" || exit 1
godot --headless --path . --script ruban.gd 2>&1 | grep "RUBAN\|SCRIPT ERROR"
godot --headless --path . --import 2>&1 | grep -i "roches\|poudre\|coulee\|error" | grep -v "ogg" | tail -20
godot --path . --resolution 1280x720 --fixed-fps 30 --script essai-lieux.gd 2>&1 | grep --line-buffered "PHOTO\|SCRIPT ERROR\|SHADER\|hader error\|col_enneige\|canyon\|coulee\|roche"
git status --short | grep -v photos_lieux | cut -c1-120 | head -80; rm -f ruban.json
true
