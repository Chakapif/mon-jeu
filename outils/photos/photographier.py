#!/usr/bin/env python3
"""photographier.py : toutes les photos d'une liste dans un seul Godot (planche.gd), puis une planche à juger d'un coup d'œil.

  python3 outils/photos/photographier.py photos.json photos            une liste (la tienne)
  python3 outils/photos/photographier.py --commun listes/ photos        le passage commun : chaque listes/<qui>.json,
                                                                         rangé ensuite dans photos/<qui>/
Par la file : essai commande --fils 4 --rapporte photos -- python3 outils/photos/photographier.py photos.json photos
La liste (voir planche.gd) : {"sujets": [{"nom": "camp", "scene": "scenes/essai.tscn", "images": 60,
                                          "vues": ["face:0,3,12:0,1,0", "haut:0,40,0:0,0,1:50", "cote:12,3,0:0,1,0"]}]}
Si Godot tombe sur un sujet, ce sujet est noté rouge et un autre Godot repart au suivant. Résultat : <dossier>/photos.txt
(une ligne par vue, les ratés en haut) et <dossier>/planche.jpg (toutes les vues en vignettes, avec leur nom).
Code : 0 tout est fait, 1 au moins un raté, 2 liste illisible.
"""
import os, re, sys, json, time, shutil, subprocess

MARQUE = re.compile(r'^@@PHOTO (DEBUT|VUE|FIN) ?(.*)$')


def godot(): return os.environ.get('GODOT_BIN') or shutil.which('godot') or 'godot'


def jouer(liste, dossier, n, delai=900):
    """Rend {i: (code, [vues], secondes)} pour chaque sujet commencé."""
    R = {}; premier = 0
    while premier < n:
        p = subprocess.Popen([godot(), '--path', '.', '--resolution', '1280x720', '--fixed-fps', '30', '--script',
                              'res://outils/photos/planche.gd', '--', os.path.abspath(liste), os.path.abspath(dossier), str(premier)],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True, errors='replace')
        courant = None; t = time.time(); journal = open(os.path.join(dossier, f'godot-{premier}.log'), 'w', encoding='utf-8')
        for l in p.stdout:
            journal.write(l); m = MARQUE.match(l.strip())
            if not m: continue
            if m[1] == 'DEBUT': courant = int(m[2]); t = time.time(); R[courant] = (None, [], 0)
            elif m[1] == 'VUE' and courant is not None: R[courant][1].append(m[2].split(' ')[0])
            elif m[1] == 'FIN':
                i, c = (int(x) for x in m[2].split()); R[i] = (c, R[i][1], time.time() - t); courant = None
        c = p.wait(); journal.close()
        if courant is not None: R[courant] = (c or 1, R[courant][1], time.time() - t)   # tombé pendant ce sujet
        fait = [i for i in R if R[i][0] is not None]
        if not fait and premier not in R: R[premier] = (c or 1, [], 0)
        premier = max([i for i in R] + [premier]) + 1
    return R


def planche(vues, sortie):
    try: from PIL import Image, ImageDraw
    except ImportError: return False
    if not vues: return False
    l, h = 426, 240; col = 3; P = Image.new('RGB', (col * l, -(-len(vues) // col) * (h + 22)), (20, 20, 24)); d = ImageDraw.Draw(P)
    for k, v in enumerate(vues):
        x, y = (k % col) * l, (k // col) * (h + 22)
        try: P.paste(Image.open(v).convert('RGB').resize((l, h)), (x, y))
        except OSError: d.rectangle((x, y, x + l, y + h), outline=(200, 60, 60))
        d.text((x + 4, y + h + 4), os.path.basename(v)[:60], fill=(230, 230, 230))
    P.save(sortie, quality=88); return True


def main(a):
    if len(a) == 3 and a[0] == '--commun': commun, liste, dossier = a[1], None, a[2]
    elif len(a) == 2: commun, liste, dossier = None, a[0], a[1]
    else: print(__doc__); return 2
    os.makedirs(dossier, exist_ok=True); qui = []
    if commun:   # toutes les listes en une : chaque sujet garde le nom de qui l'a demandé
        S = []
        for f in sorted(x for x in os.listdir(commun) if x.endswith('.json')):
            try: L = json.load(open(os.path.join(commun, f), encoding='utf-8'))['sujets']
            except (OSError, ValueError, KeyError, TypeError): print('photographier : liste illisible, laissée :', f); continue
            for s in L: S.append(dict(s, nom=f"{f[:-5]}--{s.get('nom', 'sujet')}")); qui.append(f[:-5])
        liste = os.path.join(dossier, 'liste-commune.json'); json.dump(dict(sujets=S), open(liste, 'w'), ensure_ascii=False)
    try: S = json.load(open(liste, encoding='utf-8'))['sujets']
    except (OSError, ValueError, KeyError, TypeError) as e: print('photographier : liste illisible :', e); return 2
    t0 = time.time(); R = jouer(liste, dossier, len(S)); L = []; toutes = []
    for i, s in enumerate(S):
        c, vues, d = R.get(i, (75, [], 0)); toutes += vues; nom = s.get('nom', f'sujet{i}')
        attendu = max(1, len(s.get('vues', [])))
        L.append((c != 0 or len(vues) < attendu, f"{'ECHEC' if c != 0 or len(vues) < attendu else 'OK':<6} {nom:<40} {len(vues)}/{attendu} vue(s) {d:6.1f} s"
                  + (f'  code {c}' if c else '')))
    L.sort(key=lambda x: not x[0])
    tete = f"PHOTOS : {len(S)} sujets, {len(toutes)} vues, en {time.time() - t0:.0f} s, {len({k for k in R})} sujet(s) commencés"
    open(os.path.join(dossier, 'photos.txt'), 'w', encoding='utf-8').write('\n'.join([tete] + [l for _, l in L]) + '\n')
    planche(toutes, os.path.join(dossier, 'planche.jpg'))
    for q in sorted(set(qui)):   # le passage commun : chacun retrouve les siennes, et sa planche
        os.makedirs(os.path.join(dossier, q), exist_ok=True); siennes = []
        for v in toutes:
            if os.path.basename(v).startswith(q + '--'):
                b = os.path.join(dossier, q, os.path.basename(v)[len(q) + 2:]); os.replace(v, b); siennes.append(b)
        planche(siennes, os.path.join(dossier, q, 'planche.jpg'))
    print('\n'.join([tete] + [l for _, l in L]))
    return 1 if any(x for x, _ in L) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
