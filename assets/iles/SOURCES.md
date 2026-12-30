# Îles volantes de la carte d'essai : roche, ponts, tremplins

Tout est fait pour ce jeu par `outils/iles/fabriquer.py`, d'après ce que l'on touche dans le jeu
(`outils/iles/exporter_formes.gd`). Aucun modèle ne vient d'ailleurs, sauf les images des arbres vus de près.

| Fichiers | Origine |
|---|---|
| `ile_1` à `ile_7`, `passage_0` (l'escalier) à `passage_6`, `tremplin_a`, `tremplin_b` | calculés |
| `ouvrages*` | bois : `../chateau_nord/bois*` (Poly Haven, CC0), grisé ; corde, fer et toile : calculés |
| `banniere`, `filets`, `masques` | calculés |
| `pin_vieux_pres`, `pin_fin_pres`, `sapin_fin_pres` | les arbres de `../nature/`, chaque branche refaite en bois et rameaux (`outils/iles/pins.py`) |
| `mort_tordu`, `mort_tordu_leger` | calculés (`outils/iles/pins.py`) |
| `rameaux` | brins de https://polyhaven.com/a/pine_tree_01 et https://polyhaven.com/a/fir_tree_01 (Poly Haven, CC0), assemblés |
| `ecorce`, `ecorce_relief` | https://polyhaven.com/a/bark_willow_02 (Poly Haven, CC0), taches adoucies |

La roche, la terre, l'herbe et les arbres sont ceux de `../nature/` (Poly Haven, CC0).

Si une île change de place ou de taille dans `scenes/essais/iles_volantes.tscn`, il faut refaire ces
modèles : le jeu garde sinon l'ancien dessin.
