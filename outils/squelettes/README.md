# Fabriquer les squelettes et les draugrs réalistes

Ces scripts montent les fichiers de `assets/creatures/squelettes` à partir de treize
modèles libres (auteurs dans le `License.txt` de ce dossier) et des gestes de KayKit.
Il faut Blender en module Python (`bpy` 5), `numpy` et `Pillow`. L'atelier est un dossier à
part, donné par la variable `ATELIER`.

```
export ATELIER=~/atelier-squelettes ; mkdir -p $ATELIER/brouillons $ATELIER/sorties $ATELIER/rendus
python3 -I outils/squelettes/prendre.py $ATELIER      # les modèles de départ
python3 outils/squelettes/gestes_kk.py                # les gestes de KayKit
python3 outils/squelettes/exporter.py mage            # -> $ATELIER/sorties/mage-draugr.glb
python3 outils/squelettes/verif.py mage-draugr Idle:0 Running_B:.4 Death_A:1   # une planche
```

Rôles : `guerrier` (épée), `hache`, `bouclier` (épée et bouclier), `briseur` (hache et
bouclier), `archer`, `mage`, `brute`, `seigneur` (le chef). Les fichiers finis vont ensuite
dans `assets/creatures/squelettes`.

| Fichier | Rôle |
|---|---|
| `monter.py` | outils communs : charge les morceaux, les ramène à 1 de haut, les relie aux os, photographie |
| `roles.py` | la recette de chaque ennemi |
| `exporter.py` | fabrique le .glb d'un ennemi |
| `gestes_kk.py` | relève les gestes de KayKit une fois pour toutes (gestes.json) |
| `verif.py` | relit un .glb fini et le photographie dans plusieurs gestes |
| `prendre.py` | télécharge les modèles de départ |
| `photo_jeu.gd` | photographie les sept ennemis dans le vrai jeu |
