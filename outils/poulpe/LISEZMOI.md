# Le vieux poulpe et son oursin : comment ils sont faits

Outils Blender (`bpy`) qui fabriquent `assets/boss_final/poulpe/`. Ils partent de quatre numérisations, citées avec leurs auteurs et leurs licences dans `assets/boss_final/poulpe/License.txt`. Les fichiers d'origine, trop lourds, ne sont pas dans le dépôt.

Un dossier de travail (variable `KR`) contient `outils/` (ce dossier), `sources/<début de l'identifiant Sketchfab>/modele.glb`, `bras/` et `rendus/`.

| Outil | Ce qu'il fait |
|---|---|
| `arbre.py`, `points.py`, `glb.py` | lire une numérisation, trouver ses huit bras |
| `monstre.py`, `k1.py`, `bec.py`, `balanes.py`, `bras.py` | la peau, le bec, les coquillages, les bras |
| `bras_jeu.py`, puis `bras_vivant.py` | un bras léger, à os, et ses huit gestes de repos (`bras.glb`) |
| `corps_jeu.py` | le corps léger, à os, et ses cinq gestes (`corps.glb`) ; il écrit aussi les places des bras, à recopier dans « racines » de `boss_final/eau.json` |
| `oursin.py`, `oursin_jeu.py` | l'oursin (`oursin.glb`) |
| `voir_corps.py` | remonter le tout et le photographier |

`corps_jeu.sh` enchaîne le bras, le corps et les photos.
