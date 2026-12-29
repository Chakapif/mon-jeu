# essai-pic.sh : pose le pic dans une copie du jeu sur le serveur, l'importe et prend les vues
set -e; O=$(cd "$(dirname "$0")"; pwd); cp -r "$O/pic/." .; cp "$O/essai-pic.gd" essai-pic.gd; mkdir -p photos_pic
python3 "$O/pic-jeu.py" 2>&1 | grep "\[pic\]"
cp $JEU/agents/nature/jeu/pic_glace.glb $JEU/agents/nature/jeu/pic_glace_*.webp assets/mondes_modeles/
python3 - <<'P'
import json
f="scripts/bdd/data/mondes/nord/lieux.json"; d=json.load(open(f)); l=d if isinstance(d,list) else d[next(k for k in d if isinstance(d[k],list))]
i=next(k for k,x in enumerate(l) if x["id"]=="libre_nord"); l.insert(i,{"id":"pic_glace","nom":"Le grand pic glacé","genre":"repere","x":-170,"z":-1030,"sol":"air","y":-20,"discret":True,"scene":"res://scenes/mondes/pic_glace.tscn"})
json.dump(d,open(f,"w"),ensure_ascii=False)
P
godot --headless --path . --import 2>&1 | grep -i "pic_glace\|montagne_lointaine\|error" | head -20 || true
ls -la assets/mondes_modeles/ | grep pic_glace; cp assets/mondes_modeles/pic_glace*.import photos_pic/
godot --path . --resolution 1280x720 --fixed-fps 30 --script essai-pic.gd 2>&1 | grep --line-buffered "PIC\|PHOTO\|SCRIPT ERROR\|SHADER\|hader error\|pic_glace\|montagne" || true
ls photos_pic
