# Fabriquer un monde

Le [registre des mondes](../../scripts/bdd/data/mondes/LISEZMOI.md) relie la scène, le relief et les réglages. Pour la carte d’essai et sa variante avec muraille, voir [le terrain de base et la lande](../README_terrain.md).

## Exemple du Nord

`python3 outils/mondes/fabriquer.py nord` lit `scripts/bdd/data/mondes/nord/relief.json` et
`lieux.json`, et écrit `relief.exr`, `matieres.png`, `chemins.png`, `teintes.png`, `carte.webp` (dans
`assets/mondes/nord/`), `decor.json` et, si la voie est définie, `voie.json` dans [les données du Nord](../../scripts/bdd/data/mondes/nord/). Avec `--plan plan.jpg`, il dessine aussi le plan annoté.
Il faut Python avec numpy, scipy et Pillow. Même recette, même résultat.

À la fin, il contrôle ce qui ne se voit pas sur le plan : une rivière coupée, une route noyée, une
voie trop près d'un lieu ou un arrêt trop loin de la voie.

Modifier les entrées `relief.json` et `lieux.json` selon le besoin. Une retouche manuelle des fichiers produits sera écrasée à la prochaine génération. Après génération, le contrôle de continuité est
`scripts/test_carte_nord.gd` : il vérifie que chaque lieu et chaque ennemi se rejoint à pied.

Tout est en mètres, x vers l'est, z vers le sud. Qui a déjà ses hauteurs n'a pas besoin de
recette : `images.py` écrit les images.

## relief.json

- `graine`, `hauteur` (du sol avant toute forme), `titre` et `resume` (pour le plan).
- `formes`, appliquées dans l'ordre. `graine` et `_` (une note) partout.

| `forme` | Champs |
| --- | --- |
| `bruit` | `taille` d'une bosse, `hauteur`, `octaves` (finesse) |
| `massif` | `ligne` de faîte [x, z, hauteur], `largeur`, `taille` des éperons, `rugosite` (0 à 1) |
| `colline` | `x`, `z`, `rayon`, `hauteur`, `raideur` |
| `plateau` | `x`, `z` ou `ligne`, `rayon`, `ovale`, `fondu`, `hauteur`, `houle`, `irregulier`, `force` |
| `mer` | `cote` [x, z] du nord au sud (la mer est à l'ouest), `pente`, `plage`, `fond` |
| `lac` | `x`, `z`, `a` et `b` (demi-largeurs), `fond`, `berge` |
| `riviere` | `ligne` [x, z, largeur], `fond`, `berge`, `gues` [x, z, rayon] (35 cm d'eau), `a_part` (ne rejoint pas les autres) |
| `ancien` | `emprise` [x1, z1, x2, z2] de la carte d'essai à recoller, `vers` [dx, dz], `fondu`, `plancher` |

- `routes` : `points`, `largeur` aplanie (sans arbre), `chemin` (largeur de la terre nue ; `largeur` sinon),
  `pierres` (chance d'une poignée de pierres au bord, par mètre ; 0,1 sinon), `terrassement` (1 : la route aplanit tout, 0 : elle suit le sol),
  `pente_max` (degrés, 14 sinon : la route entaille ce qui est plus raide). Elle ne comble jamais
  une rivière : il faut un gué, ou un lieu marqué `pont`.
- `voie` : la voie ferrée, une boucle. `points`, `largeur`, `pente_max` (0,04 : 4 %). Son tracé en
  hauteur est écrit dans `voie.json`, pour le train.
- `neige` : `altitude`, `flou`, et `vers_le_sud` (m d'altitude en plus par mètre vers le sud, depuis `z`).
- `regions` : `id`, `nom`, `x`, `z`, `rayon`, `ovale`, `vegetation` (0 à 1), `teinte`, `etiquette`
  (place du nom sur le plan), et `semis` : `noms` des modèles, `par_hectare`, `tailles`, `bosquets`.
- `clairieres` : ronds sans arbre. Les routes et les lieux n'en ont jamais.
- `vues` : ce qu'on doit voir en entier depuis un point. `de` [x, z], `vers` [x, z], `large_m` (largeur du
  but). Aucun arbre n'y pousse, et le contrôle final dit si le sol en cache plus de 5 m.

Un lieu dont le `sol` est `plat` aplanit son rayon ; `hauteur_sol` impose la hauteur.

## Un lieu fait de plusieurs modèles

`python3 outils/mondes/cuire_lieu.py village abbaye` lit `lieux/<lieu>.json` (la place de chaque
modèle, les feux, les fumées, les distances) et écrit la scène `scenes/mondes/<lieu>.tscn` et ses
modèles réunis dans `assets/village/`. Trois étages, pour la vitesse :

| Étage | Dessins | Quand |
| --- | --- | --- |
| `Pres` : les vrais bâtiments, avec leur ombre | un par bâtiment | à moins de `pres_m` du milieu |
| `Petits` : tous les petits objets, une seule image commune | un en tout | à moins de `petits_vus_m` |
| `Loin` : tous les bâtiments simplifiés, sans ombre | un en tout | de `pres_m` à `vu_m` ; c'est lui qui bloque, à toute distance |

Un modèle de plus : le vrai va dans `assets/village/`, sa version simple (ou le petit objet, allégé) dans
`lieux/modeles/`. Pour l'alléger : `gltfpack -i modele.glb -o petit.glb -noq -kn -tl 512 -si 0.2 -sa`.
