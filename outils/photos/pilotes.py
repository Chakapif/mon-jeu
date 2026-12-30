#!/usr/bin/env python3
"""pilotes.py : les photos pilotes des quêtes, par lot, dans un seul Godot (pilotes.gd), puis une planche à juger.

  python3 outils/photos/pilotes.py <dossier> 1,2,4,7          ces quêtes, chaque étape, deux vues
Par la file : essai commande --fils 2 --rapporte pilotes -- python3 outils/photos/pilotes.py pilotes 1,2,4
Si Godot tombe pendant une quête, elle est notée rouge et un autre Godot repart à la suivante.
Résultat : <dossier>/photos.txt (une ligne par quête, les ratées en haut), <dossier>/legendes.txt (une ligne par vue :
l'endroit, ce qu'on devrait y voir), <dossier>/planche.jpg (toutes les vues en vignettes).
"""
import os, re, sys, time, glob, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from photographier import godot, planche  # noqa: E402

MARQUE = re.compile(r'^@@PHOTO (DEBUT|VUE|FIN) ?(.*)$')


def main(a):
    if len(a) != 2: print(__doc__); return 2
    dossier, quetes = a[0], [int(x) for x in a[1].split(',') if x.strip()]
    os.makedirs(dossier, exist_ok=True); R = {}; reste = list(quetes); t0 = time.time()
    while reste:
        p = subprocess.Popen([godot(), '--path', '.', '--resolution', '1280x720', '--fixed-fps', '30', '--script',
                              'res://outils/photos/pilotes.gd', '--', os.path.abspath(dossier), ','.join(map(str, quetes)), str(reste[0])],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True, errors='replace')
        courant = None; debut = time.time()
        with open(os.path.join(dossier, f'godot-{reste[0]}.log'), 'w', encoding='utf-8') as j:
            for l in p.stdout:
                j.write(l); m = MARQUE.match(l.strip())
                if not m: continue
                if m[1] == 'DEBUT': courant = int(m[2]); debut = time.time(); R[courant] = [None, 0, 0]
                elif m[1] == 'VUE' and courant is not None: R[courant][1] += 1
                elif m[1] == 'FIN': n, c = (int(x) for x in m[2].split()); R[n][0] = c; R[n][2] = time.time() - debut; courant = None
        c = p.wait()
        if courant is not None: R[courant][0] = c or 1; R[courant][2] = time.time() - debut
        faites = [n for n in quetes if n in R and R[n][0] is not None]
        if not faites and reste[0] not in R: R[reste[0]] = [c or 1, 0, 0]
        derniere = max([quetes.index(n) for n in R] + [quetes.index(reste[0])])
        reste = quetes[derniere + 1:]
    L = sorted(((R.get(n, [75])[0] != 0, f"{'ECHEC' if R.get(n, [75])[0] != 0 else 'OK':<6} quête {n:2d}  {R.get(n, [0, 0])[1]:3d} vue(s)  {R.get(n, [0, 0, 0])[2]:6.1f} s"
                + (f"  code {R.get(n, [75])[0]}" if R.get(n, [75])[0] else '')) for n in quetes), key=lambda x: not x[0])
    vues = sorted(glob.glob(os.path.join(dossier, 'q*-e*-*.jpg')))
    tete = f"PILOTES : quêtes {','.join(map(str, quetes))}, {len(vues)} vues, en {time.time() - t0:.0f} s"
    open(os.path.join(dossier, 'photos.txt'), 'w', encoding='utf-8').write('\n'.join([tete] + [l for _, l in L]) + '\n')
    planche(vues, os.path.join(dossier, 'planche.jpg'))
    print('\n'.join([tete] + [l for _, l in L]))
    return 1 if any(x for x, _ in L) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
