mkdir -p photos_soldat rendu
G="godot --path . --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 --windowed --resolution 1280x720 --audio-driver Dummy --fixed-fps 60"
for s in "$@"; do timeout 900 $G -s res://outils/film_soldat/soldat-photos.gd -- $s > c.txt 2>&1; grep -aE "SCRIPT ERROR|Parse Error|SHADER ERROR|^photo|clairiere|^fini" -A3 c.txt | head -40; done
python3 - <<'P'
from PIL import Image
import glob
f=sorted(glob.glob('photos_soldat/*.jpg')); n=len(f); print(f)
o=Image.new('RGB',(1280,360*((n+1)//2)))
for k,x in enumerate(f): o.paste(Image.open(x).convert('RGB').resize((640,360)),(640*(k%2),360*(k//2)))
o.save('rendu/planche.jpg',quality=62)
P
