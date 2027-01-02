# essai-grotte.sh : pose le col et le canyon dans la copie, l'importe et photographie
O=$(cd "$(dirname "$0")"; pwd); mkdir -p photos_grotte; cp -r "$O/lieux/." "$O/grotte/." .; cp "$O/essai-grotte.gd" "$O/ruban.gd" .
python3 "$O/poser-lieux.py" >/dev/null && python3 "$O/poser-grotte.py" || exit 1
godot --headless --path . --script ruban.gd 2>&1 | grep "RUBAN\|SCRIPT ERROR"
godot --headless --path . --import 2>&1 | grep -i "roches\|poudre\|coulee\|error" | grep -v "ogg" | tail -20
godot --path . --resolution 1280x720 --fixed-fps 30 --script essai-grotte.gd 2>&1 | grep --line-buffered "PHOTO\|GROTTE\|SCRIPT ERROR\|SHADER\|hader error\|caverne\|canyon\|coulee\|roche"
git status --short | grep -v photos_grotte | cut -c1-120 | head -80; rm -f ruban.json
true
