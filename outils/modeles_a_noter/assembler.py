#!/usr/bin/python3 -I
"""assembler.py <sortie de fabriquer.py> <dossier des vignettes> : range les petites images.
<sortie>/modeles_a_noter.webp : la planche du jeu, à copier dans assets/interface/, dans l'ordre de sa liste ;
<sortie>/paquet/v/ : une image par modèle du paquet. Les mesures sont celles de modeles_a_noter.gd. Code 1 s'il en manque."""
import hashlib, json, shutil, sys
from pathlib import Path
from PIL import Image

L, H, COLONNES = 80, 60, 24
sortie, images = Path(sys.argv[1]), Path(sys.argv[2])
fichier = lambda m: images / (hashlib.sha256(m['id'].encode()).hexdigest()[:16] + '.webp')
jeu = json.loads((sortie / 'modeles_a_noter.json').read_text(encoding='utf-8'))['modeles']
dehors = json.loads((sortie / 'paquet/liste.json').read_text(encoding='utf-8'))['modeles']
absentes = [m['id'] for m in jeu + dehors if not fichier(m).exists()]
planche = Image.new('RGB', (L * COLONNES, H * -(-len(jeu) // COLONNES)), (43, 39, 35))
for i, m in enumerate(jeu):
    if fichier(m).exists():
        with Image.open(fichier(m)) as im: planche.paste(im.convert('RGB'), (i % COLONNES * L, i // COLONNES * H))
planche.save(sortie / 'modeles_a_noter.webp', 'WEBP', quality=82, method=6)
v = sortie / 'paquet/v'; v.mkdir(exist_ok=True)
for m in dehors:
    if fichier(m).exists(): shutil.copyfile(fichier(m), v / (Path(m['chemin']).name.split('.')[0] + '.webp'))
print(f'{len(jeu)} cases, {len(dehors)} images de paquet, {len(absentes)} absentes {absentes[:10]}')
sys.exit(bool(absentes))
