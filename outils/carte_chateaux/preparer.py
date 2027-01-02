#!/usr/bin/python3 -I
"""preparer.py <sortie> <identifiant>… : prépare les modèles de la carte des châteaux, et ferme le paquet que le jeu ouvre.

À jouer sur le serveur de calcul (blender, godot, Pillow), jamais sur le PC. Lit modeles.json, à côté de ce fichier : d'où
vient chaque modèle, combien de triangles et quelle taille d'image il garde. Écrit dans <sortie> :
  projet/      un petit projet Godot : Godot importe les modèles lui-même (images compressées pour la carte graphique,
               versions simples pour le lointain)
  photos/      avant et après, mêmes vues, et avant-apres.jpg côte à côte
  carte-chateaux.pck, CREDITS.txt, bilan.json
Les modèles ne vont pas dans le dépôt : seulement dans ce paquet, à côté du jeu."""
import json, os, re, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path
from PIL import Image

ICI = Path(__file__).resolve().parent
Image.MAX_IMAGE_PIXELS = 300_000_000
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map={relief}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n'


def ouvrir(archive, d):
    """Dézippe à part, sans rien écrire dehors ; rend le fichier glTF ou GLB."""
    if archive.suffix != '.zip':
        return archive
    with zipfile.ZipFile(archive) as z:
        if sum(i.file_size for i in z.infolist()) > 6e9:
            sys.exit('archive trop grosse')
        for i in z.infolist():
            if not (d / i.filename).resolve().is_relative_to(d.resolve()) or (i.external_attr >> 16) & 0o170000 == 0o120000:
                sys.exit('chemin interdit dans l\'archive')
        z.extractall(d)
    return max([*d.rglob('*.gltf'), *d.rglob('*.glb')], key=lambda p: p.stat().st_size)


def images(gltf, cote):
    """Réduit les images à [cote] points et dit à Godot comment les importer."""
    j = json.loads(gltf.read_text(encoding='utf-8'))
    reliefs = {j['textures'][m['normalTexture']['index']].get('source') for m in j.get('materials', []) if 'normalTexture' in m}
    for n, i in enumerate(j.get('images', [])):
        f = gltf.parent / i['uri'].replace('%20', ' ')
        with Image.open(f) as im:
            if max(im.size) > cote:
                im = im.resize([max(4, round(c * cote / max(im.size)) // 4 * 4) for c in im.size], Image.LANCZOS)
                im.save(f, quality=93) if f.suffix.lower() in ('.jpg', '.jpeg') else im.save(f)
        f.with_name(f.name + '.import').write_text(IMPORT.format(relief=1 if n in reliefs else 2))


def cote_a_cote(photos):
    paires = [(photos / f'avant-{v}.jpg', photos / f'apres-{v}.jpg') for v in ('face', 'pres')]
    w, h = Image.open(paires[0][0]).size
    planche = Image.new('RGB', (w * 2, h * 2))
    for y, paire in enumerate(paires):
        for x, f in enumerate(paire):
            planche.paste(Image.open(f), (x * w, y * h))
    planche.save(photos / 'avant-apres.jpg', quality=90)
    autour = Image.new('RGB', (w * 2, h * 2))
    for n, v in enumerate(('face', 'droite', 'dos', 'gauche')):
        autour.paste(Image.open(photos / f'apres-{v}.jpg'), (n % 2 * w, n // 2 * h))
    autour.save(photos / 'autour.jpg', quality=90)


def main():
    sortie, voulus = Path(sys.argv[1]).resolve(), sys.argv[2:]
    fiches = json.loads((ICI / 'modeles.json').read_text(encoding='utf-8'))['modeles']
    projet = sortie / 'projet'; projet.mkdir(parents=True, exist_ok=True)
    (projet / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="modeles"\n[rendering]\ntextures/vram_compression/import_s3tc_bptc=true\n')
    bilan, credits = {}, []
    for ident in voulus:
        f = fiches[ident]; photos = sortie / 'photos' / ident; but = projet / 'carte_chateaux' / ident / (ident + '.gltf')
        loin = projet / 'carte_chateaux' / (ident + '-loin') / (ident + '-loin.gltf')
        with tempfile.TemporaryDirectory(dir=sortie) as d:
            src = ouvrir(Path(f['fichier'].replace('$BANQUE', os.environ['BANQUE'])), Path(d))
            x = subprocess.run(['blender', '-b', '--factory-startup', '-P', str(ICI / 'alleger_blender.py'), '--', str(src), str(but),
                                str(f['triangles']), str(photos), str(f.get('tour', 0)), str(f.get('echantillons', 24)), str(loin) if f.get('loin') else ''], capture_output=True, text=True)
            if not (photos / 'bilan.json').exists() or not but.exists():
                print(x.stdout[-1500:], x.stderr[-1500:]); sys.exit(f'{ident} : Blender a échoué')
            page = next((m[1] for l in Path(d).rglob('license.txt') for m in [re.search(r'source:\s*(https://\S+)', l.read_text(errors='replace'))] if m), 'page à retrouver')
        images(but, f['image']); cote_a_cote(photos)
        if loin.exists():
            images(loin, 512)
        bilan[ident] = json.loads((photos / 'bilan.json').read_text())
        credits.append(f"{f['nom']} : {f['auteur']}, {f['licence']}, {page}. Allégé, images réduites.")
        print(ident, json.dumps(bilan[ident], ensure_ascii=False))
    for _ in range(2):  # la seconde fois, les scènes trouvent leurs images
        x = subprocess.run(['godot', '--headless', '--path', str(projet), '--import'], capture_output=True, text=True)
    erreurs = [l for l in (x.stdout + x.stderr).splitlines() if re.search('ERROR', l)]
    shutil.copy(ICI / 'paquet.gd', projet / 'paquet.gd')
    y = subprocess.run(['godot', '--headless', '--path', str(projet), '-s', 'res://paquet.gd', '--', str(sortie / 'carte-chateaux.pck'), *[i for i in voulus if fiches[i].get('corps_simple')]], capture_output=True, text=True)
    print('\n'.join(erreurs[:10])); print(y.stdout[-3000:], y.stderr[-1500:])
    (sortie / 'CREDITS.txt').write_text('\n'.join(credits) + '\n', encoding='utf-8')
    (sortie / 'bilan.json').write_text(json.dumps(bilan, ensure_ascii=False, indent=1), encoding='utf-8')
    return y.returncode


if __name__ == '__main__':
    sys.exit(main())
