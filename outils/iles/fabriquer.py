#!/usr/bin/env python3
"""Refait les modèles des îles volantes de la carte d'essai (assets/iles/).

1. godot --headless --path . -s outils/iles/exporter_formes.gd   (écrit formes.json : ce que l'on touche)
2. python3 outils/iles/fabriquer.py formes.json                   (numpy, scipy, Pillow et gltfpack)
Les arbres vus de près sont faits à part, par pins.py.
À refaire si les places des îles changent dans scenes/essais/iles_volantes.tscn : le jeu revient
sinon à l'ancien dessin (iles_decor.gd)."""
import json, os, sys
ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
import glob
import iles, images, maillage, ponts, tremplins

DOSSIER = os.path.join(ICI, '..', '..', 'assets', 'iles')
GENRES = ['pierre', 'corde', 'pierre', 'corde', 'corde', 'corde']

if __name__ == '__main__':
    formes = json.load(open(sys.argv[1]))
    quoi = sys.argv[2:] or ['images', 'iles', 'ponts', 'tremplins', 'loin']
    os.makedirs(DOSSIER, exist_ok=True)
    if 'images' in quoi:
        images.fabriquer(DOSSIER)
    if 'ponts' in quoi:
        ponts.fabriquer(formes, DOSSIER, GENRES)
    if 'tremplins' in quoi:
        tremplins.fabriquer(DOSSIER)
    if 'iles' in quoi:
        seules = [int(q) - 1 for q in quoi if q.isdigit()]
        iles.fabriquer(formes, DOSSIER, seules or None)
    if 'loin' in quoi:
        # les ponts de corde sont déjà légers : seuls les îles et les passages de pierre ont une version lointaine
        pierre = [DOSSIER + '/passage_%d.glb' % n for n in [0] + [k + 1 for k, g in enumerate(GENRES) if g == 'pierre']]
        for chemin in sorted(glob.glob(DOSSIER + '/ile_?.glb')) + pierre:
            maillage.de_loin(chemin, chemin.replace('.glb', '_loin.glb'))
