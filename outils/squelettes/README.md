# Fabriquer les squelettes et les draugrs réalistes

Ces scripts montent les fichiers de `assets/creatures/squelettes`. Les squelettes viennent de
vrais os humains, relevés par des chercheurs (BodyParts3D) : `corps.py` tend dessus des tendons
secs et une peau déchirée. Armes, casques, haillons et draugrs : douze modèles libres (auteurs
dans le `License.txt` de ce dossier). Les gestes sont ceux de KayKit.
Il faut Blender en module Python (`bpy` 5), `numpy`, `scipy`, `xatlas` et `Pillow`. L'atelier est un dossier à
part, donné par la variable `ATELIER`.

```
export ATELIER=~/atelier-squelettes ; mkdir -p $ATELIER/brouillons $ATELIER/sorties $ATELIER/rendus $ATELIER/neuf
python3 -I outils/squelettes/prendre.py $ATELIER      # les modèles de départ
python3 -I outils/squelettes/prendre_os.py $ATELIER   # les os
for v in 1 2 3; do python3 outils/squelettes/corps.py 3 $v; python3 outils/squelettes/habiller.py $v; done   # les trois corps
python3 outils/squelettes/gestes_kk.py                # les gestes de KayKit
python3 outils/squelettes/exporter.py mage            # -> $ATELIER/sorties/mage-draugr.glb
python3 outils/squelettes/loin.py assets/creatures/squelettes/*.glb   # la version simple, une fois les fichiers posés
python3 outils/squelettes/verif.py mage-draugr Idle:0 Running_B:.4 Death_A:1   # une planche
```

Rôles : `guerrier` (épée), `hache`, `bouclier` (épée et bouclier), `briseur` (hache et
bouclier), `archer`, `mage`, `brute`, `seigneur` (le chef). Les fichiers finis vont ensuite
dans `assets/creatures/squelettes`.

| Fichier | Rôle |
|---|---|
| `monter.py` | outils communs : charge les morceaux, les ramène à 1 de haut, les relie aux os, photographie |
| `roles.py` | la recette de chaque ennemi |
| `hache_en_main.py` | une hache de la banque, allégée, debout dans la main (« arme_en_main ») |
| `exporter.py` | fabrique le .glb d'un ennemi |
| `gestes_kk.py` | relève les gestes de KayKit une fois pour toutes (gestes.json) |
| `champ.py` | outils de forme : distances aux os, peau tendue, bruit, maillage |
| `corps.py` | fond les os, les tendons secs et la peau déchirée en un seul corps (trois variantes) |
| `habiller.py` | allège ce corps, le relie aux os, le déplie et le peint |
| `loin.py` | ajoute la version simple (2 600 à 3 300 triangles, une matière) vue au-delà de 15 m, et qui fait l'ombre de près ; règle aussi l'import |
| `verif.py` | relit un .glb fini et le photographie dans plusieurs gestes |
| `prendre.py`, `prendre_os.py` | téléchargent les modèles de départ et les os |
| `os_bp3d.txt`, `lire_os.py` | la liste des os pris, et leur lecture |
| `photo_jeu.gd` | photographie les sept ennemis dans le vrai jeu |
