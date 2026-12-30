# Cethiel à partir d'un dragon ailé

Piste : prendre un dragon réaliste à quatre pattes et ailes, lui retirer les ailes, refermer les épaules, le poser sur
le squelette de Cethiel et lui donner sa peau, sa crête, ses défenses et ses pointes. Travail en cours.

## Bilan (30/12 au soir) : voie arrêtée, ne pas recommencer telle quelle

1. Bases essayées : A, B (cou court), C (wyverne), R (peau en plastique), Scarlet (grêle), puis lantra, retenue pour sa masse et posée sur les os de Cethiel par repères.
2. Lantra est en pièces non soudées, avec des pattes avant levées et un cou court : il a fallu copier la queue pour faire le cou et les pattes arrière pour faire les pieds avant, ce qui laisse des trous et des jointures.
3. Pour avoir une seule peau, les trous sont refermés en voxels (`peau_close.py`) : la peau fermée sort bosselée comme de la cire, avec des pieds en moignons. Les plaques de Cethiel reportées dessus (`plaques.py`) ne la rattrapent pas.
4. La cuisson (`cuire.py`) et la greffe sur les dix gestes (`greffer.py`) marchent, mais elles ne font que porter ce relief cloqué. Le juge a dit NON à 23 h : la bête recule à côté de la Cethiel du jeu.
5. Si l'on reprend un jour : choisir une base déjà d'un seul tenant et dans la bonne pose, et ne pas fermer la peau en voxels sur une base en pièces. Le corps du jeu reste en place.

## Les bases (banque du serveur, licence CC-BY 4.0, auteurs cités dans `SOURCES.md`)

| | Base | Ce qu'elle donne | Ce qui coince |
|---|---|---|---|
| A | Ferocious Fire-Breathing Dragon with Wings | tête et pattes fortes | cou court, ailes immenses |
| B | Dark Evil Dragon with Ripped Leather Wings | pose debout proche, pattes articulées | cou très court : x30 pour le cou de Cethiel |
| C | dragon 3d model | long cou en S, rangs d'écailles de plusieurs tailles, plaques de gorge, épines enracinées | c'est une wyverne : ses « pattes avant » sont les mains des ailes |
| R | Riggable dragon (rigged and animated) | vrai quadrupède ailé, avec os et gestes, maillage propre | peau qui fait plastique : secours seulement |
| L | Dragon (lantra) | sculpté à la main, masse et muscles proches de Cethiel, relief et textures en 4096 | cou court, pattes avant levées, maillage en pièces non soudées |
| S | Scarlet Wyrm | long cou, ailes faciles à couper | cou porté à l'horizontale, corps grêle, 10 000 triangles sans relief |

A, B et C sont faites avec un outil de génération (le nom des matières le dit) : pas de NoAI, aucun logo ni texte dans
les images. B a été menée jusqu'à la pose sur le squelette : son cou étiré ne tient pas. C s'est révélée une wyverne.
R a servi à monter la chaîne ; **L** (lantra) est proposée au juge, d'après `planche_silhouettes.py`.

## La chaîne sur R (actuelle)

    python3 cethiel_repos.py boss_resculpte.glb cethiel_repos.npz          # peau de Cethiel au repos
    python3 os_cethiel.py boss.glb os_cethiel.json                         # os de Cethiel (repère Blender)
    SEUIL=0.08 python3 conformer_os.py scene.gltf reperes_R.json os_cethiel.json pose.npz
    python3 boucher_npz.py pose.npz bouche.npz                              # épaules et cou bouchés
    python3 recaler.py bouche.npz cethiel_repos.npz os_cethiel.json recale.npz
    python3 assembler.py recale.npz cethiel_repos.npz os_cethiel.json boss_resculpte.glb bete.blend
    python3 trois_vues.py bete.blend trois_vues.jpg                         # face, profil, trois quarts, au sol

- `conformer_os.py` : les poids de la base, renommés par `reperes_R.json`, disent quel os de Cethiel porte chaque sommet ;
  les ailes (et la tête) partent avec leurs poids (`SEUIL`). `portion` raccourcit les os des pieds, plus longs que la chair.
- `recaler.py` : la forme lisse de la base vient se poser sur la peau de Cethiel, os par os ; le relief est remis par-dessus.
- `assembler.py` : tête, crête, défenses, pointes des épaules, du dos et de la queue prises sur la Cethiel du jeu ; le
  corps prend les couleurs de sa peau au même endroit.
- `silhouette.py` : ajustement radial autour des os, remplacé par `recaler.py` (il laissait des marches entre os).

## La chaîne sur L (sans os)

    AILE="((np.abs(X) > 0.16) & (Z > 0.28) & (Y > -0.68)) | (np.abs(X) > 0.45)" python3 extraire.py lantra.blend base.npz
    python3 conformer2.py base.npz reperes_L.json os_cethiel.json pose.npz
    ZONE="lambda c: c.z > 4.8 and abs(c.y) < 0.8" LMIN=0.5 python3 boucher_npz.py pose.npz bouche.npz   # attache d'aile, pied du cou
    RECOUVRE=0.3 TROUS=1 TROUS_OS=neck1,neck3,base TROU=0.12 HMIN=0.45 NMIN=40 DEPASSE=0.2 DESSUS=-2 \
        python3 assembler.py bouche.npz cethiel_repos.npz os_cethiel.json boss_resculpte.glb bete.blend
    GARDER="tete:(M == 0) | ((M == 1) & ((Y < -1.9) | (Z > 8.1)))" AUSSI="(M == 1) & (Y > -2.4) & (Z < 8.1)" \
        FERME2=0.5 RETRAIT=0.08 python3 peau_close.py bete.blend peau.blend
    GAIN=2 EFFACE=0.85 DMAX=1.2 FIN=2 HMAX=0.25 HMIN=-0.2 python3 plaques.py peau.blend cethiel_repos.npz plaques.blend
    python3 cuire.py plaques.blend cuit.blend <dossier des textures>
    GRIS=1 LUMIERE=0.5 python3 trois_vues.py cuit.blend vues.jpg
    RAYON=0.9 python3 greffer.py cuit.blend bouche.npz cethiel_repos.npz boss.glb greffe.blend cethiel_neuve.glb
    python3 gestes_vues.py greffe.blend gestes.jpg

  (`recaler.py` avec `ESPACE=1` pose en plus la forme sur la peau de Cethiel ; essayé, mais la masse de lantra, que le
  juge a retenue, s'y perd : la planche du 30/12 au soir est sans recalage.)

- `reperes_L.json` : repères relevés sur `ortho_grille.py`, dans le repère de Cethiel (`"repere": "blender"`). Poids
  tirés de la seule place des sommets (`douceur`) : les pièces non soudées qui se chevauchent bougent ensemble. Le cou,
  trop court, est une copie de la queue, retournée pour que ses épines restent sur le dessus (`copies`, `copie_retourne`).
- `recaler.py` avec `ESPACE=1` : le déplacement est lissé dans l'espace et non le long du maillage, pour la même raison.
- `assembler.py` lit alors la couleur de la base dans ses textures (le grain) et pose son relief (`*_normal`) ; les
  trous qui restent (attache des ailes) montrent la peau de Cethiel.
- Pieds avant : ceux de lantra sont levés et crispés ; ils sont remplacés par une copie des pieds arrière (`copies` en
  groupes, chacun avec son épaisseur et son demi-tour).
- `assembler.py` : les pointes de Cethiel sont prises par leur hauteur au-dessus de sa propre peau lissée (soudée aux
  coutures d'UV), la nuque suit la tête (`NUQUE`).
- `planche_silhouettes.py` : les bases en gris, même longueur, de profil et de trois quarts, pour choisir.
- `refondre.py` : essai de peau close par le remaillage en voxels de Blender, remplacé par `peau_close.py`.
- `peau_close.py` : une seule peau close autour du corps : surfaces posées dans une grille, deux fermetures par
  distances (fentes fines ; trous des pièces ouvertes, enfoncés de `RETRAIT`), marching cubes, lissage de Taubin. La
  tête, les cornes et les pointes de Cethiel (`GARDER`) restent hors de la grille, nettes, dans l'objet « garde ».
- `plaques.py` : le relief moyen de la peau de Cethiel (écailles des flancs, plaques du ventre et du cou), pris entre
  deux lissages, reporté sur la peau close au plus proche point ; pieds, griffes et bout de queue ne sont pas touchés.
- `cuire.py` : la peau close réduite à 36 000 faces, dépliée ; relief (avec un grain d'écailles) et couleurs cuits
  depuis la peau fine en deux textures 2048. Les couleurs des pointes sont lues dans les textures de Cethiel (sRGB vers
  linéaire).
- `greffer.py` : la bête cuite sur les os et les dix gestes de `boss.glb`, noms inchangés. La peau close prend les poids
  du corps posé ; près de la tête gardée (`RAYON`), ceux de Cethiel, pour que la nuque ne s'ouvre pas quand le cou plie.
- `gestes_vues.py` : la bête greffée au milieu de six gestes, de trois quarts, pour voir si la peau suit.
- `trois_vues.py` : `GRIS=1` garde les cartes de normales, pour juger le relief cuit ; la bête neuve est tout objet
  visible hors de la référence (la sphère cachée de la référence n'entre plus dans le calage au sol).

## La chaîne sur B et C (première piste)

Tout se lance avec le Python qui a `bpy` (Blender en module), depuis n'importe quel dossier, sur des copies dans `/tmp`.

1. `comparer.py` : la base et Cethiel côte à côte, même échelle, mêmes vues.
2. `ortho.py` : vues quadrillées pour écrire la règle des ailes et relever les repères des os.
3. `sans_ailes.py` : efface les faces des ailes (règle `AILE`).
4. `boucher.py` : soude, jette les miettes, bouche en bombé les trous des épaules.
5. `voiles.py` : retire les restes de membrane minces.
6. `os_cethiel.py` puis `conformer.py` : pose la bête sur les os de Cethiel ; ses poids servent à la peau du jeu.
7. À venir : maillage léger, cuisson couleur/relief/matière, couleurs de Cethiel, crête, défenses, pointes, puis
   greffe sur `boss.glb` (os et dix gestes) comme le fait `../resculpter.py`, dans un fichier à part.

`solide.py` et `lisser_dos.py` : première piste (fermer par voxels), trop molle sur ces maillages ; gardés pour mémoire.

Règle des ailes de C (repère du modèle : x avant, y gauche, z haut) :

    AILE="((np.abs(Y) > 0.175) | (np.abs(Y) > 0.11) & (Z > -0.03) & (X > 0.1) & (X < 0.4)
          | (np.abs(Y) > 0.095) & (Z > -0.09) & (X > 0.22) & (X < 0.36))
          & ~((X > 0.3) & (Z > 0.12)) & ~((Z < -0.25) & (np.abs(Y) < 0.19))"
    ZONE="lambda c: c.z > -0.2 and 0.1 < c.x < 0.42"          # boucher.py
    ZONE="lambda c: abs(c.y) > 0.055 and 0.08 < c.x < 0.42 and c.z > -0.22"   # voiles.py
