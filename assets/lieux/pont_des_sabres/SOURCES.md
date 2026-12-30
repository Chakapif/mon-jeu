# Le pont des mille sabres : d'où viennent les fichiers

Ce qui est scanné ou photographié vient de Poly Haven, en CC0 1.0 (domaine public, crédit non obligatoire ;
https://polyhaven.com/license, lue le 29 décembre 2026 : « Our assets are all licensed as CC0 »).
Images réduites à 1024 ou 512 pixels et converties en WebP, reliefs au format OpenGL.

| Fichiers | Original |
|---|---|
| `bois`, `bois_relief` | https://polyhaven.com/a/old_planks_02 (Rob Tuytel) |
| `fer`, `fer_relief` | https://polyhaven.com/a/rusty_metal_02 (Rob Tuytel) |
| `sol`, `sol_relief` | https://polyhaven.com/a/forest_leaves_02 (Rob Tuytel) |
| `ciel` | https://polyhaven.com/a/qwantani_moon_noon_puresky (Greg Zaal, Jarod Guest), sa lune effacée |

Faits pour le jeu :
- le pont (`pont.glb`), les trois sabres (`sabre_*.glb`) et le naginata (`naginata.glb`) : modelés par un programme
  dans Blender, `outils/mondes/pont_des_sabres_pieces.py` ;
- la lune (`lune.webp`), les ondes de l'eau (`ondes.webp`), le bruit (`bruit.webp`), et dans
  `assets/mondes/pont_des_sabres` le relief et la carte des matières : calculés par
  `outils/mondes/pont_des_sabres_images.py`.

Les rochers viennent de `assets/nature`, la pierre des pentes de `assets/boss_final/terre`. Les morts prennent le corps des squelettes de la carte.
