# Paysages du Nord : brouillons mis à l'abri

Trois lieux préparés pour les terres du Nord, jamais entrés dans le jeu : le **col enneigé** (-103 ; -300), le **canyon de lave** (-486 ; 3) et la **caverne au lac** (-74 ; -369). Rien ici n'est lu par Godot (`.gdignore`).

- `lieux/` : roches, matières et lave du col et du canyon. `poser-lieux.py` les pose dans une copie de la carte : relief, `lieux.json`, matières, scènes. `ruban.gd` fait ensuite le ruban de lave.
- `grotte/` : roches et eau de la caverne. `poser-grotte.py` la pose, après `poser-lieux.py`.
- `caverne/` : une version d'avant, d'une seule pièce. Son modèle n'est pas ici ; `outils-copies/caverne-jeu.py` le refait.
- `pic/`, `pic-jeu.py` : version d'avant du pic. La bonne est dans la branche `chantier-pic-glace-2`.
- `essai-*.sh`, `essai-*.gd` : pose, import et photos, pour un serveur sans carte graphique.
- `scenes-copies/` : les maquettes dont viennent les lieux. Référence de style : `col-enneige.json`.
- `outils-copies/` : ce qui a fabriqué les modèles à partir des scans.

**État** : le col, le canyon et la caverne refaite n'ont jamais été vus dans le jeu.

**Il manque les images des roches** (25 fichiers, 4 Mo, écartés par `.gitignore`) : `outils-copies/roche-jeu.py` les refait depuis les scans de `SOURCES.md`.

**Avant de les poser** : ces outils écrivent dans `relief.json`, `fabriquer.py` et `lieux.json` d'une carte du 29 décembre. Le relief a changé depuis (le défilé vers la carte d'essai).
