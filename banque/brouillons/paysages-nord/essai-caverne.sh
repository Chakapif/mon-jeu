# essai-caverne.sh : pose la caverne et le pic dans une copie du jeu sur le serveur, l'importe et prend les vues
set -e; O=$(cd "$(dirname "$0")"; pwd); cp -r "$O/pic/." "$O/caverne/." .; cp "$O"/essai-*.gd .; mkdir -p photos_pic
cp $JEU/agents/nature/jeu/{pic_glace,caverne_nord}.glb $JEU/agents/nature/jeu/{pic_glace,caverne_nord}_*.webp assets/mondes_modeles/
python3 - <<'P'
import json
f="scripts/bdd/data/mondes/nord/lieux.json"; l=json.load(open(f))
l=[x for x in l if x.get("id") not in ("pic_glace","caverne_nord")]+[{"id":"pic_glace","nom":"Le grand pic glacé","genre":"repere","x":-170,"z":-1030,"sol":"air","y":-20,"discret":True,"scene":"res://scenes/mondes/pic_glace.tscn"},{"id":"caverne_nord","nom":"La caverne au lac","genre":"repere","x":-60,"z":-371,"scene":"res://scenes/mondes/caverne_nord.tscn"}]
json.dump(l,open(f,"w"),ensure_ascii=False)
P
godot --headless --path . --import 2>&1 | grep -i "caverne\|error" | head -20 || true
cp assets/mondes_modeles/{pic_glace,caverne_nord}*.import photos_pic/
godot --path . --resolution 1280x720 --fixed-fps 30 --script essai-caverne.gd 2>&1 | grep --line-buffered "CAVERNE\|PHOTO\|SCRIPT ERROR\|SHADER\|hader error\|caverne" || true
