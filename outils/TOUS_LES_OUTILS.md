# Tous les outils

Écrit par `outils/depot/lister_outils.py` d'après l'en-tête de chaque outil : pour changer une ligne, changer
l'en-tête de l'outil, puis relancer. Les grands outils ont leur mode d'emploi dans [`LISEZMOI.md`](./LISEZMOI.md).

538 outils, 2 sans en-tête.

| Outil | À quoi il sert |
|---|---|
| `adoucir_etoiles.py` | Enlève les étoiles de l'image de la Voie lactée et garde ses lueurs. |
| `arene_vide.py` | taille l'arène de pierre qui flotte derrière le portail du sorcier. |
| `armes/bandes_bouclier_rond.py` | Bouclier rond : cinq bandes de fer égales, à bouts droits et rivetés, à la place des huit du modèle. |
| `armes/fabriquer.py` | Fabrique les armes du héros : assets/armes_heros/<id>.glb et <id>_neant.glb. |
| `armes/marteler.py` | Refait l'acier du marteau de guerre d'Isaure : martelé, sombre, usé aux arêtes ; et amincit son manche. |
| `attentes_roi_dechu.py` | Compose les attentes du Sorcier : assets/boss_final/roi_dechu/attentes.glb. |
| `balayer_chemins.gd` | Où les ennemis se coincent, sur toute la carte d'essai |
| `banque/lister.py` | Écrit la liste de la banque (pack, nom, auteur, licence, lien) d'après les SOURCES.md de banque/, sans ouvrir un modèle. |
| `beaux_sorts/photos.gd` | Quatre photos des beaux sorts dans la vraie carte d'essai, puis la planche qui les réunit : feu dans la main, explosion, foudre dans la main, éclair. |
| `benkei/alleger.py` | alleger.py <motif dans $BANQUE> <sortie.glb> [triangles 250000] [image 2048] : ouvre le .zip s'il le faut, simplifie, images en WebP, un seul .glb sans extension de compression |
| `benkei/arsenal.py` | arsenal.py benkei.glb sortie.glb : forge les armes de Benkei (faites par nous) et les accroche dans son dos, en éventail, tenues par le buste. |
| `benkei/au_sol.py` | au_sol.py entree.glb sortie.glb [nom de geste …] : pose le corps au sol pendant une mort (sinon il finit couché dans le vide). |
| `benkei/benkei2.py` | benkei2.py entree.glb sortie.glb [essai.glb] : ferme les poings de Benkei autour d'un manche, pose deux repères « prise_r » et « prise_l » (axe Y = vers la tête de l'arme), et ajoute ecrase, ramasse, lance. |
| `benkei/bronze.py` | bronze.py entree.glb sortie.glb : le bronze de Benkei, plus sombre. |
| `benkei/corps.py` | un corps à partir du modèle humain CC0 de MakeHuman (copie MPFB2 sur GitHub) et de ses réglages CC0. |
| `benkei/elaguer.py` | elaguer.py entree.glb sortie.glb : enlève d'un .glb tout ce qui ne sert plus (images, maillages, valeurs, morceaux de données), sans rien changer à ce qu'on voit. |
| `benkei/fabrique.py` | habille, peint et écrit en .glb un corps de corps.py. |
| `benkei/gestes.py` | modele.glb sortie.glb dossier_kaykit nom=Fichier/Clip … [ecart=degres] [jambe=metres] : pose nos gestes KayKit sur un humanoïde dont les os ont d'autres noms. |
| `benkei/glbmat.py` | lit et réécrit un .glb (tableaux, images, matières) pour les outils de Benkei ; une bibliothèque, pas une commande. |
| `benkei/mannequin.py` | fabrique des gestes sur un corps debout, face à +Z, à partir de quelques poses clés (mains, pieds, bassin, buste). |
| `benkei/ossature.py` | modele.glb sortie.glb mesures.json : donne les os de KayKit à un corps debout qui n'en a pas (face à +Z du jeu). |
| `benkei/pieds.py` | pieds.py entree.glb sortie.glb os_du_bassin [sauf=chute,mort] : pose les pieds au sol dans chaque geste, image par image, en bougeant seulement la hauteur du bassin. |
| `benkei/reposer.py` | reposer.py entree.glb sortie.glb geste metres : à la fin d'une mort, descend encore le corps pour que son torse repose au sol. |
| `benkei/tete_extraite.py` | tete_extraite.py original.glb tete.npz : la peau, la capuche et les yeux du modèle d'origine, avant allégement |
| `benkei/tete_origine.py` | tete_origine.py modele.glb tete.npz : retrouve la place de la tête d'origine (avant allégement) dans notre modèle, par l'image (mêmes UV). |
| `benkei/tete_posee.py` | tete_posee.py modele.glb tete.npz sortie.glb : remplace la tête allégée (visage, capuche, yeux) par celle du modèle d'origine : même place, même image, sans déchirure. |
| `benkei/transposer.py` | transposer.py corps.glb sortie.glb dossier_des_gestes nom=Fichier/Clip … [ecart=8] [jambe=1.2] [garder=1 : garde aussi les anciens gestes] [zero=1 : le corps flottait debout, ses pieds sont ramenés à la hauteur zéro] : pose nos gestes sur un corps humanoïde, sans Blender ni serveur (numpy, quelques secondes). |
| `benkei/voir.py` | voir.py modele.glb sortie.jpg vue … ; vue = geste@instant,angle,hauteur visée,rayon[,x,z] : dessine un modèle animé sur le processeur, en deux secondes, sans carte graphique ni file d'attente. |
| `bris/fabriquer.py` | Les petites choses brisées au bord du chemin : lances plantées, clôtures, charrette, gibet, palissade. |
| `bruit_effets_zone.py` | Fabrique assets/effets/effets_zone/bruit.png, l'image commune des effets de zone. |
| `camp/fabriquer.py` | tente, bannière, feu de camp, cloche et son portique, or perdu, terrier. |
| `canon/fabriquer_canon.py` | le canon de la carte d'essai, à partir de « Cannon 01 » de Poly Haven (CC0). |
| `cape_roi_dechu.py` | La cape du roi déchu : un vrai drap qui tombe, puis déchiré. |
| `carrure_garm.py` | carrure_garm.py garm.glb garm.glb : à passer une fois, après gestes_garm.py. |
| `carte_lib.gd` | Ce qui est commun à la génération de la carte et à son contrôle : les fichiers dont elle dépend, et la somme de contrôle. |
| `catalogue_assets.py` | Ecrit assets/CATALOGUE.md : la banque d'assets (assets/ et banque/). |
| `chateau_nord/allees.py` | où l'on marche dans la cour. |
| `chateau_nord/cour.py` | la forge et l'arène de la cour (scenes/chateau_nord/cour.tscn les pose). |
| `chateau_nord/dedans.py` | l'intérieur de la grande tour et de la tour de guet, et leurs battants. |
| `chateau_nord/dome.py` | une tour du dôme (dome_magique.gd la pose quatre fois), dans la pierre du château. |
| `chateau_nord/etals.py` | les étals des marchands, l'allée de pavés et le mannequin de la cour. |
| `chateau_nord/formes.py` | les briques de la Forteresse du Nord (voir forteresse.py). |
| `chateau_nord/forteresse.py` | Fabrique la Forteresse du Nord : assets/chateau_nord/*.glb et scenes/chateau_nord.tscn. |
| `chateau_nord/matieres.py` | matieres.py <dossier des images Poly Haven> : les images de la Forteresse du Nord. |
| `chateau_nord/murs.py` | pans, coins et porte de la Forteresse du Nord. |
| `chateau_nord/objets.py` | objets.py <dossier des modèles> [nom ...] : les objets de la cour, allégés. |
| `chateau_nord/sol.py` | ce qui traîne dans la cour, la charrette de foin et la paille. |
| `chateau_nord/sol_images.py` | les images de la terre battue de la cour, lues par assets/chateau_nord/sol_cour.gdshader. |
| `chateau_nord/tours.py` | la grande tour et la tour de guet, creuses. |
| `chateau_nord/trone_de_pierre.py` | le trône de pierre de la grande salle, et ses deux tentures, faits ici. |
| `chateau_nord/vantaux.py` | les battants ferrés de la grande porte et des portes de côté. |
| `chemins_surs.py` | un modèle ne fait lire que les fichiers de son dossier. |
| `chevaliers/assembler.py` | assembler.py chevalier/statue entrée.glb sortie.glb : range un modèle fini pour qu'il coûte peu à dessiner. |
| `chevaliers/chaine.py` | chaine.py fiche.json [--photo] : un chevalier trouvé, debout, sans os ni gestes, devient un personnage du jeu. |
| `chevaliers/chaine_blender.py` | chaine_blender.py preparer/photo … : les deux étapes de chaine.py qui ont besoin de Blender (bpy en module Python). |
| `compter_matieres.gd` | Les matières de la carte d'essai, rangées par shader à préparer |
| `controle_signes.py` | Refuse, dans nos signes gravés, toute lettre runique connue et toute croix. |
| `corps_des_squelettes.gd` | Les morceaux à réunir de chaque squelette du jeu, habillé et armé comme en jeu. |
| `deplacer_ennemis.gd` | Dégage la porte et les murs du château (carte d'essai) |
| `depot/controler_branche.py` | Ce qu'une branche change, avant de la fusionner : outils/depot/controler_branche.py <branche> [base : origin/main] |
| `depot/lister_outils.py` | Écrit le tableau outil par outil (outils/TOUS_LES_OUTILS.md) d'après l'en-tête de chaque outil, et signale ceux qui n'en ont pas. |
| `depot/perdu_entre.py` | Ce qu'une version du jeu a perdu ou gagné par rapport à une autre : outils/depot/perdu_entre.py <avant> <après> |
| `depot/reunir` | reunir <branche neuve> <base> <tête> <message> [<tête> <message>…] : réunit plusieurs branches en une, un commit de fusion par tête, sans toucher aux fichiers de la copie de travail. |
| `depot/test_listes.py` | Vérifie les deux listes écrites d'après le dépôt (outils et banque) : python3 outils/depot/test_listes.py |
| `depot/test_train.py` | Vérifie train.py dans un dépôt jetable, sans serveur : python3 outils/depot/test_train.py |
| `depot/test_verifier_prive.py` | Vérifie verifier_prive.py dans un dépôt jetable : python3 outils/depot/test_verifier_prive.py |
| `depot/train.py` | réunir les branches prêtes, les essayer une seule fois ensemble, et trouver seul celle qui casse. |
| `depot/verifier_prive.py` | Cherche ce qui ne doit jamais entrer dans ce dépôt public : clés, adresses, noms de personnes et de machines. |
| `dossiers_de_test/controler_archive.py` | cherche dans tous les octets des archives d'une partie ce qui ne doit pas y être (essai_reel.sh). |
| `dossiers_de_test/essai_reel.sh` | essai_reel.sh <dossier du rapport> [cas…] : ferme le vrai jeu, avec une fenêtre (écran virtuel), et ouvre ce qu'il a rangé. |
| `dossiers_de_test/pilote_fermeture.gd` | ferme le jeu pour de vrai, avec une fenêtre, et regarde ce que voit le testeur. |
| `dossiers_de_test/ranger.py` | lit les archives que les testeurs nous envoient et les range par testeur et par version. |
| `dossiers_de_test/test_ranger.py` | ranger.py face à des archives fabriquées, bonnes et piégées. |
| `dragons/ailes/assembler.py` | Assemble la bête neuve : corps de la base (posé, bouché, ajusté) + tête, crête, défenses et pointes de la Cethiel du jeu. |
| `dragons/ailes/boucher.py` | Soude les sommets doublés, jette les miettes et bouche, en les bombant, les trous laissés par les ailes. |
| `dragons/ailes/boucher_npz.py` | Bouche, en bombé, les trous d'une bête rangée en .npz (V, F, COL ou UV, poids) : les sommets neufs prennent les poids et couleurs du plus proche sommet ancien. |
| `dragons/ailes/cethiel_repos.py` | Écrit la peau de la Cethiel du jeu au repos (repère Blender) : sommets, triangles, matière, os dominant, UV. |
| `dragons/ailes/comparer.py` | Photographie une base de dragon à la même échelle et dans les mêmes vues que Cethiel, pour les comparer. |
| `dragons/ailes/conformer.py` | Pose une bête sur le squelette de Cethiel : chaque os de la base est mené sur l'os de même nom (direction, longueur, épaisseur). |
| `dragons/ailes/conformer2.py` | Pose une bête sur les os de Cethiel d'après un fichier de repères ; peut copier des pattes sur d'autres os, et retirer une partie (la tête). |
| `dragons/ailes/conformer_os.py` | Pose une bête munie d'os sur ceux de Cethiel : ses propres poids, renommés, disent quel os de Cethiel porte chaque sommet. |
| `dragons/ailes/cuire.py` | Cuisson de la bête neuve sur un maillage de jeu : la peau close (fine, avec les plaques) est réduite à FACES triangles, dépliée, puis son relief est cuit dans une carte de normales et ses couleurs dans une texture. |
| `dragons/ailes/extraire.py` | Range l'objet « base » d'un .blend dans un .npz : sommets, triangles, UV par coin, matière par face, chemins des images. |
| `dragons/ailes/gestes_vues.py` | Planche des gestes : la bête greffée, de trois quarts, au milieu de chacun des gestes demandés, pour voir si la peau suit les os sans se déchirer. |
| `dragons/ailes/greffer.py` | Greffe la bête cuite sur le squelette du jeu : les os et les dix gestes de boss.glb, sans en changer un nom. |
| `dragons/ailes/lisser_dos.py` | Lisse fortement le solide près des coupes des ailes (dos, épaules), sans toucher aux pattes ni au ventre. |
| `dragons/ailes/npz_blend.py` | Range un maillage d'un fichier .npz (sommets, triangles) dans un .blend, pour le regarder. |
| `dragons/ailes/npz_scene.py` | Fait un .blend avec la bête posée (npz : V, F, UV, images) et, à côté ou superposée, la Cethiel du jeu au repos. |
| `dragons/ailes/ortho.py` | Vues orthographiques (dessus, côté, face, dos) d'un modèle, pour relever des repères au quadrillage. |
| `dragons/ailes/ortho_grille.py` | Vues orthographiques quadrillées (côté gauche, dessus, face) d'un .blend en repère de Cethiel (tête vers -y). |
| `dragons/ailes/os_cethiel.py` | Écrit la place des os de Cethiel au repos (début, fin, parent), d'après boss.glb. |
| `dragons/ailes/peau_close.py` | Une seule peau close autour de toutes les pièces d'un .blend (corps de la base, tête et pointes de Cethiel) : les surfaces sont posées dans une grille de voxels, les fentes plus étroites que FERME sont refermées, l'intérieur est rempli depuis le dehors, puis la surface est retirée (marching cubes) et adoucie. |
| `dragons/ailes/planche_silhouettes.py` | Planche de silhouettes : plusieurs bêtes en gris, même longueur (museau-bout de queue), posées au sol, de profil et de trois quarts, mêmes caméra et lumière. |
| `dragons/ailes/plaques.py` | Les plaques de Cethiel sur la peau close : le relief moyen de la peau du jeu (écailles des flancs, plaques du ventre et du cou), mesuré au-dessus d'elle-même lissée, est reporté le long des normales de la peau neuve, au plus proche point. |
| `dragons/ailes/recaler.py` | Recale la bête posée sur la peau de la Cethiel du jeu : sa forme lisse vient se poser sur la peau de Cethiel (os par os, champ de déplacement lissé), puis son relief (écailles, épines) est rajouté par-dessus. |
| `dragons/ailes/refondre.py` | Refond en une seule peau close (remaillage par voxels) les objets d'un .blend : corps de la base et pièces de |
| `dragons/ailes/sans_ailes.py` | Retire les ailes d'un dragon : réunit ses morceaux et efface les faces que désigne la règle AILE. |
| `dragons/ailes/silhouette.py` | Donne à la bête posée la silhouette de la Cethiel du jeu, en gardant son relief. |
| `dragons/ailes/solide.py` | Ferme une bête sans ailes par voxels : surface d'origine, solide sans trous, bouchons aux coupes. |
| `dragons/ailes/trois_vues.py` | Trois vues à hauteur d'homme, la bête posée au sol : face, profil, trois quarts. |
| `dragons/ailes/voiles.py` | Retire les restes de membrane : les nappes minces (une face qui en voit une autre, de dos, à moins de EPAIS). |
| `dragons/ailes/voir.py` | Quatre vues en perspective d'un objet d'un fichier .blend, en gris (ou avec ses couleurs, GRIS=0). |
| `dragons/alleger_vorndrak.py` | Allège la peau de Vorndrak sans la trouer, et la remet sur ses os. |
| `dragons/animer_volant.py` | Fabrique assets/dragons/na3ee1/dragon.glb : le modele d'origine plus son vol. |
| `dragons/animer_vorndrak.py` | Fabrique assets/dragons/vorndrak/dragon.glb : le modèle choisi, plus un squelette et ses gestes. |
| `dragons/convertir_boss.py` | Fabrique assets/dragons/cethiel/boss.glb a partir des fichiers Collada d'origine. |
| `dragons/creer_scene_boss.gd` | Construit scenes/boss_dragon.tscn autour de assets/dragons/cethiel/boss.glb : |
| `dragons/gltf_outils.py` | Lecture, ecriture, pose et rendu d'un modele glTF binaire a squelette. |
| `dragons/resculpter.py` | Fabrique assets/dragons/cethiel/boss_resculpte.glb : la nouvelle peau de Cethiel sur l'ancien squelette. |
| `dragons/sculpture/cethiel.py` | Piste 1 : le Cethiel actuel (Drummyfish, CC0) resculpté. |
| `dragons/sculpture/commun.py` | Ce que les bêtes partagent : points sur la peau, intérieur de la gueule, plis, dents, griffes. |
| `dragons/sculpture/fabrique.py` | python3 fabrique.py <bete> forme/tout [finesse] : fabrique une bête et ses aperçus dans sortie/. |
| `dragons/sculpture/finir.py` | La bête du jeu : maillage léger, textures cuites, squelette, gestes, GLB. |
| `dragons/sculpture/moteur.py` | Moteur de sculpture : un corps décrit par des volumes, une peau d'écailles, des cornes, un squelette, des textures. |
| `dragons/yeux_vorndrak.py` | Fabrique assets/dragons/vorndrak/yeux.glb : les deux yeux de Vorndrak, posés sous ses arcades. |
| `ecrire_partie_d_avant.gd` | La fausse partie de scripts/parties_d_essai/ |
| `ecrire_parties_a_la_longue_vue.gd` | Des parties enregistrées longue-vue en main |
| `ecrire_parties_a_sa_place.gd` | Des parties où la longue-vue a déjà son emplacement |
| `ecrire_parties_anciennes.gd` | Les fausses parties de scripts/parties_d_essai/ |
| `ecrire_parties_de_main.gd` | Quatre parties enregistrées par le jeu d'avant #703 |
| `eglise_noire/coque.py` | La coque de l'église noire, tirée du modèle d'origine (licence : assets/lieux/eglise_noire/License.txt). |
| `elephant/commun.py` | Outils partagés de l'atelier de l'éléphant : pièces, matières calculées, cuisson. |
| `elephant/corps.py` | Le corps de l'éléphant : celui de 0 A.D., arrondi, puis sculpté (plis, anneaux de la trompe, ongles). |
| `elephant/fabriquer.py` | Fabrique assets/creatures/elephant_guerre/elephant_guerre.glb. |
| `elephant/fabriquer_sauvage.py` | Fabrique elephant_sauvage.glb : l'éléphant de guerre de la carte d'essai. |
| `elephant/gestes.py` | Les gestes de l'éléphant, lus par fabriquer.py (qui fournit bpy, math, Vector, sc et arm). |
| `elephant/lire_dae.py` | Lit un modèle .dae de 0 A.D. |
| `equilibrage/simu_caracteristiques.py` | Caractéristiques : le joueur type et les vagues, aujourd'hui et avec le plan. |
| `equilibrage/simu_vagues.py` | Vagues : le joueur type (butin, boutique, quêtes) et ce que chaque vague lui prend. |
| `extraire_terrain.gd` | Outil "source de verite" -- extraction. |
| `fabriquer_anciens_heros.gd` | Les os de ceux qui sont venus trop tôt, devant le portail du sorcier |
| `fabriquer_infernal.py` | Fabrique assets/creatures/infernal/infernal.glb : une créature de blocs de roche et de lave. |
| `fabriquer_planeur.py` | Fabrique assets/planeur/planeur.glb : un deltaplane de toile, de cuir et de bois. |
| `ferronnerie/forger.py` | forger.py <ce qu'on forge> <entrée> <sortie>.glb : de la vraie ferronnerie, barre par barre. |
| `film_sorts_vide.gd` | Les versions des sorts du Tisseombre, filmées dans le jeu |
| `film_sorts_vide.sh` | film_sorts_vide.sh <sortie> <sort> : filme les versions d'un sort du Tisseombre dans le jeu (film_sorts_vide.gd), puis en fait les vidéos et le sujet de galerie (montage_sorts_vide.py). |
| `films/camera_film.gd` | La caméra d'observateur des films |
| `films/combat_esprit.gd` | La base des films d'un esprit : le combat entier |
| `films/film.gd` | La base d'un film : la carte, les titres, les fondus, la caméra |
| `films/filmer.gd` | Faire une vidéo du jeu, en une commande |
| `films/heros_film.gd` | Donner un niveau et un équipement au héros d'un film |
| `films/montage.sh` | colle des films de « filmer » bout a bout, un titre de 3 s avant chacun. |
| `films/pilote_chemin.gd` | Un héros qui marche tout seul dans un film |
| `films/scenarios/chateau.gd` | L'attaque du château, sur Jeanzantest : Luthien et la première vague, un chevalier qui tient la porte à la vague 7, puis le château qui tombe. |
| `films/scenarios/elephant.gd` | L'éléphant de guerre de la carte d'essai : deux charges esquivées, puis une reçue. |
| `films/scenarios/foudre.gd` | L'Élémentaire, l'esprit de la foudre, à l'épée. |
| `films/scenarios/griffon.gd` | Le Griffon, l'esprit de l'air, à l'arc. |
| `films/scenarios/kraken.gd` | Le Kraken, l'esprit de l'eau, à l'arc. |
| `films/scenarios/phenix.gd` | Le Phénix, l'esprit du feu, à l'arc, sur son lac de lave. |
| `films/scenarios/premier_film.gd` | Le plus petit film : le héros va voir Gaspard. |
| `films/scenarios/ver.gd` | Le Ver géant, l'esprit de la terre, à l'arc : au sol, sur son dos, puis dans son ventre. |
| `films/textes_film.gd` | Les petits textes dans le coin d'un film |
| `fluidite/allure.gd` | La façon de bouger du héros et d'un ennemi, écrite image par image |
| `fluidite/arrets.gd` | Combien de matières Godot fabrique encore après l'écran de chargement |
| `fluidite/carte_graphique.gd` | Où passe le temps de la carte graphique, en un seul lancement |
| `fluidite/chargement.gd` | <dossier> : ouvre la carte d'essai comme un premier lancement et photographie l'écran de chargement toutes les huit secondes. |
| `fluidite/coeurs.py` | combien de cœurs une partie seule occupe vraiment, et lesquels de ses fils travaillent. |
| `fluidite/comparer_allure.py` | comparer_allure.py avant.json apres.json : ce qui a changé dans la façon de bouger (fichiers de allure.gd). |
| `fluidite/lire_profil.py` | les vingt scripts qui prennent le plus de temps sur le fil principal. |
| `fluidite/loin.gd` | Ce que coûte, à chaque image, ce qui vit loin du héros sur la grande carte |
| `fluidite/partie.gd` | Une partie seule, dans un endroit donné, pour savoir où passe le temps |
| `fluidite/pas_au_sol.gd` | Ce que coûte un pas d'ennemi au grand siège, selon l'endroit et la façon de toucher le sol |
| `fluidite/passage_gel.gd` | l'accueil puis la carte d'essai, puis le grand siège, en 1280 x 720, avec photo_passage.gd. |
| `fluidite/passage_vue.gd` | <dossier> : avec un vrai écran, ce que voit le joueur en entrant au grand siège, puis s'il est parti ailleurs. |
| `fluidite/photo_passage.gd` | À chaque changement de carte : ce que la fenêtre montre pendant que l'image est arrêtée, et combien d'images ont dessiné le texte avant. |
| `fluidite/profil.sh` | profil.sh <siege/cour/lande> <secondes> <sortie.txt> : la même partie, avec le profileur de Godot. |
| `fluidite/serveur/arrets.sh` | arrets.sh <dossier des outils> : matières fabriquées après le chargement, données neuves |
| `fluidite/serveur/exporte.sh` | exporte.sh <sortie> <dossier « avant »> : la version Linux des joueurs, avec puis sans le changement, jouée comme eux : premier lancement, puis un second. |
| `fluidite/serveur/gel.sh` | gel.sh <outils> <liste des fichiers> : l'essai (rouge sans la réparation), puis : le texte est-il dessiné avant l'arrêt de l'image ? |
| `fluidite/serveur/images.sh` | images.sh <sortie> : sur chantier-textures-compressees, l'écart de chaque image, puis quatorze modèles de près. |
| `fluidite/serveur/loin.sh` | loin.sh <outils> : ce que coûte, sans fenêtre, ce qui vit à plus de 60 et 120 m du héros |
| `fluidite/serveur/mesures.sh` | mesures.sh <dossier des outils> <sortie> <base/jolt> : joué par nebula, dans une copie du jeu. |
| `fluidite/serveur/panne.sh` | panne.sh <outils> <sortie> [avant] : premier lancement (dossier vide), deuxième lancement à part (même dossier), puis préparation cassée exprès (dossier vide) |
| `fluidite/serveur/passage.sh` | passage.sh <dossier « avant »> : l'essai sur la version d'avant (il doit rougir), puis sur la branche |
| `fluidite/serveur/passage_vue.sh` | **sans en-tête** |
| `fluidite/serveur/planche.py` | planche.py avant/ apres/ sortie.jpg : paires de mêmes noms, et la différence dix fois plus forte |
| `fluidite/serveur/vues.sh` | vues.sh <outils> <sortie> <dossier de la branche> : les mêmes vues avant, encore avant (témoin), puis après, dans la même copie. |
| `fluidite/vues.gd` | <dossier> : la carte d'essai figée, mêmes endroits, à l'œil nu puis avec l'air de la longue-vue. |
| `forces_et_vies.gd` | Ce que le héros retire par seconde, et la vie de ceux qu'il affronte |
| `foudre/chevalier/attente.py` | attente.py corps.glb : « attente », sa pose d'origine (les deux mains sur l'épée plantée), qui respire à peine ; « a_terre » ; et la course calmée. |
| `foudre/chevalier/au_sol.py` | au_sol.py entree.glb sortie.glb [nom de geste …] : pose le corps au sol pendant une mort (sinon il finit couché dans le vide). |
| `foudre/chevalier/planche.py` | planche.py corps.glb sortie.jpg nom@t … : chaque geste à un instant donné, de trois quarts et de côté. |
| `foudre/chevalier/squelette.py` | squelette.py B.glb sortie.glb : le chevalier sans tête, allégé, sur les os des gestes KayKit. |
| `foudre/chevalier/transposer.py` | transposer.py corps.glb sortie.glb dossier_des_gestes nom=Fichier/Clip … [ecart=8] [jambe=1.2] [garder=1 : garde aussi les anciens gestes] [zero=1 : le corps flottait debout, ses pieds sont ramenés à la hauteur zéro] : pose nos gestes sur un corps humanoïde, sans Blender ni serveur (numpy, quelques secondes). |
| `foudre/pierres.py` | Taille les pierres de la plateforme de foudre : assets/boss_final/foudre/pierres.glb. |
| `galerie/galerie` | Galerie locale : on voit les candidats (modèles, lieux, images) dans son navigateur, et on clique. |
| `galerie/test_galerie.py` | Vérifie la galerie avec son sujet d'exemple, dans un dossier temporaire : python3 outils/galerie/test_galerie.py |
| `galerie/test_page.py` | Vérifie dans Firefox qu'aucune réponse ne se perd : python3 outils/galerie/test_page.py |
| `gardien_etoile/fabriquer.py` | le gardien de l'étoile, « Le damné », prêt pour le jeu (damne.glb). |
| `gare/commun.py` | Outils communs : ouvrir un modèle, le fondre en une maille, lire et poser ses points. |
| `gare/fabriquer.py` | blender -b -P outils/gare/fabriquer.py -- assets/gare : la gare de pierre et de vieux bois (quai, abri, lanterne, caisses, tonneaux) |
| `gare/halte.py` | blender -b -P outils/gare/halte.py -- assets/gare objets : la halte des bûcherons de la carte d'essai (quai de planches, halle de chaume, grumes, panneau) |
| `gare/loin.py` | python3 outils/gare/loin.py assets/gare : les versions simples, vues de loin (« -loin.glb »), des gros modèles de la gare gltfpack fond les pièces et enlève des triangles ; on retire ensuite les images : dans le jeu, vue_de_loin.gd leur donne les matières du modèle entier, par leur nom. |
| `gare/matiere.py` | Retouches de matière : ce sont les images elles-mêmes qui changent (comme dans le jeu), pas un réglage de rendu. |
| `gare/pieces.py` | ce qui sert à toutes les gares (fabriquer.py, halte.py) : blocs, planches, tubes, matières, vieux bois, écriture des .glb |
| `gare/roues.py` | blender -b -P outils/gare/roues.py -- voiture.glb reglages.json nom sortie.glb : des roues et des bielles qui bougent |
| `gare/separer_roues.py` | blender -b -P separer_roues.py -- voiture.glb reglages.json nom sortie.glb : les vraies roues d'un relevé, détachées pour tourner |
| `generer_carte.gd` | Dessine la carte du monde vue de dessus (relief, eau, rochers, forêts, château) à partir des données du monde, sans caméra ni rendu : marche en --headless. |
| `generer_carte_essai.gd` | Récrit CARTE_D_ESSAI.md d'après les fiches : |
| `generer_ciel.gd` | Prépare les images du ciel spatial (assets/ciel/) |
| `generer_terrain.gd` | Outil "source de verite" -- generation. |
| `generer_terrain_lande.gd` | Le sol de la carte d'essai avec la muraille : celui de la carte de jeu, montagne rabotée au bord et chemins aplanis vers le lac (bdd/data/muraille.json, « relief »). |
| `generer_themes.gd` | Écrit les thèmes de l'interface (assets/interface/themes/) |
| `gestes/copier.py` | modele.glb sortie.glb source.glb table.json geste=Clip … : recopie les gestes d'une bête sur une autre. |
| `gestes/fabriquer_gestes.gd` | Fabrique les gestes réalistes des humanoïdes |
| `gestes/inventer.py` | source.glb sortie.glb gestes.json : invente des gestes sur le squelette KayKit, par directions. |
| `gestes/poser_gestes.py` | poser_gestes.py modele.glb sortie.glb [options] [nom=Fichier/Clip …] : pose nos gestes sur un corps humanoïde dont les os ont d'autres noms (quelques secondes). |
| `gestes_du_gardien.gd` | Les gestes du corps du gardien des orages, et ceux de la banque |
| `gestes_garm.py` | gestes_garm.py loup.glb garm.glb : ajoute au loup son collier de fer et les gestes de Garm qui lui manquent. |
| `gestes_phenix.gd` | Prépare les gestes du corps du Phénix |
| `gestes_roi_dechu.gd` | Prépare les gestes et le bruit du corps du Sorcier |
| `gobelin/fabriquer.py` | Refait assets/creatures/gobelin_voleur/gobelin_voleur.glb. |
| `godot-tour` | lance Godot chacun son tour, sur un ordinateur a la memoire courte. |
| `grand_siege/cavalier.py` | les cavaliers de l'aube, un seul maillage et une image où tous leurs gestes sont écrits. |
| `grand_siege/forteresse.py` | Fabrique les pièces du Verrou, la forteresse du grand siège : assets/grand_siege/*.glb. |
| `grand_siege/foule.py` | les silhouettes de l'armée au loin. |
| `grand_siege/foule_image.py` | les soldats du fond de l'armée, en images plates (assets/grand_siege/foule_plate.png). |
| `grand_siege/foule_squelettes.py` | les premiers rangs de l'armée, tirés des squelettes du jeu (assets/creatures/squelettes). |
| `grand_siege/imports.py` | dit à Godot de reprendre, pour chaque pièce, les matières de la Forteresse du Nord. |
| `grand_siege/relief.py` | les hauteurs de la gorge du grand siège, et où vont ses matières. |
| `histoire_acte1a_anims.py` | **sans en-tête** |
| `histoire_acte1b/photos.gd` | Quêtes 4 à 6 de l'histoire, sur la vraie carte d'essai, la nuit : trois photos pour le juge. |
| `histoire_acte1b/photos_navire.gd` | Quête 5, la nuit, sur la vraie carte d'essai : ce qui montre au joueur le chemin à bord. |
| `iles/exporter_formes.gd` | Écrit formes.json : ce que l'on touche sur les îles (collisions), pour y coller le nouveau dessin. |
| `iles/fabriquer.py` | Refait les modèles des îles volantes de la carte d'essai (assets/iles/). |
| `iles/iles.py` | Les sept îles volantes : de la roche arrachée à la terre, collée à ce que l'on touche. |
| `iles/images.py` | Les images des îles volantes, tirées de celles du dépôt ou calculées ici. |
| `iles/maillage.py` | Outils communs aux modèles des îles volantes : lire et écrire un .glb, tirer une surface d'un champ de points, simplifier, fabriquer blocs, planches, cordes et racines. |
| `iles/pins.py` | pins.py <arbres de la lande> <sources Poly Haven> <branches nues .npz> <sortie> : les arbres des îles vus de près. |
| `iles/ponts.py` | L'escalier et les six ponts : vieille pierre ou cordes et planches. |
| `iles/tremplins.py` | Les deux tremplins : « la pierre du vent » (a) et « les mâts du vent » (b). |
| `infernal_lave/encombrement.py` | encombrement.py modele.glb : largeur et hauteur vraies, en mètres, par geste, et penché comme sous une porte. |
| `infernal_lave/habiller.py` | habiller.py fiche.json base.glb sortie : allège un modèle trouvé, lui donne le squelette et les gestes de l'infernal, et sort deux fichiers, sortie-orange.glb et sortie-vert.glb. |
| `infernal_lave/images_a_part.py` | images_a_part.py modele.glb dossier : sort les images du modèle à côté de lui, sinon Godot en garde deux copies. |
| `infernal_lave/lecture.py` | Lecture d'un modèle (zip ou glb) : tableaux numpy, à l'endroit, haut de 1,9, pieds à zéro, face à +Z. |
| `infernal_lave/passe.py` | passe.py modele.glb [sortie.glb] : ajoute le geste « Passe » (franchir une porte de côté, accroupi, épaule gauche devant). |
| `infernal_lave/points_de_feu.py` | points_de_feu.py modele.glb feu.jpg sortie.json [nombre] : où naissent les flammes de l'infernal. |
| `infernal_lave/squelette.py` | squelette.py A/B <projet> <sortie.glb> : le squelette et les gestes de l'infernal du jeu, aux proportions de chaque version. |
| `inventaire_release/avant_fusion.sh` | À lancer par l'intégrateur avant chaque fusion dans main, depuis la copie de la réunion : s'arrête (code 1) si un contenu neuf n'a pas sa ligne dans |
| `inventaire_release/ecrire.py` | Écrit docs/inventaire_release.md d'après outils/inventaire_release/inventaire.json. |
| `inventaire_release/epreuve.py` | L'épreuve du vérificateur : muet sur une copie complète, il retrouve un boss, un lieu et un sort cachés exprès dans une autre copie. |
| `inventaire_release/fin_de_tour.sh` | À ajouter au contrôle de fin de tour d'un agent du serveur (celui qui dit |
| `inventaire_release/images_des_modeles.py` | Un modèle dont le « .import » est dans le dépôt y a-t-il aussi ses images ? |
| `inventaire_release/modeles_repris.sh` | Tous les modèles se chargent-ils quand l'import est REPRIS d'une copie d'avant ? |
| `inventaire_release/verifier.py` | Le vérificateur de contenu : rien de fait n'est oublié. |
| `jouer_windows.sh` | depuis WSL, joue avec le Godot de Windows, donc avec la carte graphique. |
| `lance_orage.py` | forge la lance de fer du cercle des orages. |
| `lieux/geant.py` | geant.py os.npz sortie.glb : le géant assis dans sa tombe, un seul morceau et sa version de loin. |
| `lieux/photos_butte.gd` | Photos de la butte du tumulus (comme outils/lieux/photos_lieu.gd), dans la vraie carte d'essai : de jour, de nuit, à la torche |
| `lieux/photos_lieu.gd` | Photos d'un lieu, dans la vraie carte d'essai : de jour, de nuit, à la torche |
| `lire_partie.py` | Ce qui est arrivé dans une partie : ennemis, objets, blocages, combats, essais faits. |
| `lister_combat.gd` | Écrit la liste des fichiers lus pour la première fois en combat |
| `lister_lieu.gd` | Écrit la liste des fichiers qu'un lieu lit en s'ouvrant |
| `lister_ouverture.gd` | Écrit la liste des fichiers qu'une carte lit en s'ouvrant |
| `livraison/amorce_pilote.gd` | Fait jouer un de nos pilotes par le vrai jeu exporté, sans toucher à ses fichiers. |
| `livraison/assembler_pilote.sh` | assembler_pilote.sh <sortie.zip> <branche de l'outil> [branches des modules de combat…] : le pilote seul, pour piloter_paquet.sh. |
| `livraison/essayer_paquet.sh` | essayer_paquet.sh <…-linux.zip> <dossier du rapport> : la version Linux, dans un dossier neuf, sans Godot, sans dépôt ni réglages à nous : elle s'ouvre seule (comme un double-clic), puis, pilotée (pilote_paquet.gd), commence une partie, se ferme par Échap > Quitter, se rouvre et retrouve la partie, change de carte et revient ; seulement des touches et des clics (pilote_paquet.gd). |
| `livraison/fabriquer.py` | fabriquer.py <linux/windows/tous> <dossier de sortie> [--version v] [--projet dossier] [--travail dossier] [--liste fichiers] [--strict] [--sans-essai] : le jeu des joueurs en zip, prêt à dézipper et double-cliquer, fait par Godot 4.8 et ses modèles d'export officiels (somme vérifiée). |
| `livraison/licences_godot.gd` | licences_godot.gd <fichier> [auteurs] : écrit la licence de Godot et celles de ses composants (Engine), et la liste des auteurs rangée par nom (scripts/livraison/credits.gd), pour le dossier Licences de la version des joueurs (outils/livraison/fabriquer.py). |
| `livraison/pilote_paquet.gd` | joue une version des joueurs exportée, comme un joueur, pour essayer_paquet.sh. |
| `livraison/piloter_paquet.sh` | piloter_paquet.sh <…-linux.zip> <pilote.zip> <res://outils/…/pilote.gd> <dossier du rapport> [arguments du pilote…] |
| `livraison/release.py` | release.py <étiquette> --zips <dossier> --sortie <dossier> [--depuis <étiquette d'avant>] : le dossier prêt à verser d'une release. |
| `livraison/reserve.py` | reserve.py <projet> : ce que rien dans le jeu ne peut charger, dans les dossiers de reserve.txt. |
| `livraison/test_copie.py` | ce que fabriquer.py met dans la copie d'export, sans Godot et sans rien exporter. |
| `livraison/tester.sh` | tester.sh <test> <fichier> : un test (jeu-test), arrêté à la première faute de script ou s'il ne dit rien pendant 3 minutes ; code du test, ou 98 (faute de script), 97 (muet). |
| `maison/fabriquer.py` | les pièces de la maison à construire, en deux ensembles (« torchis », « rondins »). |
| `maison/formes.py` | les briques de fabriquer.py (poutres, pierres, enduit), en Python et numpy. |
| `maison/literie.py` | La literie du lit de la maison : une couverture de laine à plis (couverture.glb) et un drap de lin usé, à la place du drap uni de « Gothic Bed 01 ». |
| `maison/matieres.py` | prépare les images de la maison, à partir de photos de Poly Haven (CC0). |
| `matieres/matieres.py` | matieres.py mesurer modele.glb [...] : lumière renvoyée par chaque matière d'un modèle, pesée par la surface vraiment visible. |
| `matieres/metal_vrai.py` | metal_vrai.py entree.glb sortie.glb : rend leur métal aux armures qui sortent noires dans le jeu. |
| `matieres/sommets_en_image.py` | sommets_en_image.py entree.glb sortie.glb : range les couleurs par sommet (COLOR_0) dans une petite image. |
| `mesure_talos.gd` | Ce que Talos coûte à dessiner, dans le labyrinthe et ailleurs |
| `mesurer_arrivee.gd` | Ce que dessine la première image entière en arrivant dans un lieu |
| `mesurer_combats.gd` | Le rythme des combats de la carte d'essai, en chiffres |
| `mesurer_iles.gd` | Coût d'affichage des îles volantes, avec et sans, depuis le départ et près du lac. |
| `mesurer_lointains.gd` | Ce que coûtent les ennemis vus de très loin (ennemis_lointains.gd), carte d'essai : au-dessus du château et de la plaine, à 110 m, sans puis avec. |
| `mesurer_sorts.gd` | Ce que vaut chaque sort du héros sur la carte d'essai, en chiffres |
| `metiers/outils_metiers.py` | Le couteau à dépecer et la lame rougie de la forge. |
| `monde/bruit.py` | Le bruit des ciels, des nuages et du sable des plateformes : assets/boss_final/monde/bruit.webp. |
| `monde/roches.py` | De la roche calculée, pour les mondes du combat final : ce que partagent les scripts de |
| `monde_foudre/fissures.py` | Les fissures où court la foudre : assets/boss_final/foudre/fissures.webp, qui se répète sans couture. |
| `monde_foudre/roche_noire.py` | La roche des pics : assets/boss_final/foudre/roche_noire.webp et roche_noire_relief.webp. |
| `monde_foudre/rochers.py` | Les pics de roche sous le sanctuaire de foudre : assets/boss_final/foudre/rochers.glb. |
| `monde_terre/buttes.py` | Les buttes de grès à l'horizon du désert : assets/boss_final/terre/buttes.glb, gres.webp et gres_relief.webp. |
| `monde_terre/terrain.py` | Le désert autour du Ver : les images du sable et le relief des dunes, calculés d'avance. |
| `mondes/apercu.gd` | Photographie le monde d'un esprit, sans combat ni joueur. |
| `mondes/apercu_autels.gd` | Photographie les autels du combat final, éteints puis allumés. |
| `mondes/autels.py` | autels.py <sortie.glb> : l'autel commun des esprits et celui de l'air. |
| `mondes/clairiere_neige.py` | La neige vierge de la clairière, tirée de celle de Gnipa (Poly Haven, snow_02, CC0). |
| `mondes/clairiere_relief.py` | Le relief et les matières de la clairière de Garlon. |
| `mondes/cuire_chemins.gd` | La carte des chemins d'un monde, calculée d'avance |
| `mondes/cuire_formes.gd` | Ce qui bloque de chaque sorte de rocher, calculé d'avance |
| `mondes/cuire_lieu.py` | cuire_lieu.py <lieu…> : fabrique la scène d'un lieu fait de plusieurs modèles, légère à dessiner. |
| `mondes/defile.py` | Les falaises du défilé, seul passage entre la carte d'essai et les terres du Nord. |
| `mondes/dessiner.py` | Un monde vu de dessus : l'image de la grande carte du jeu, et le plan annoté pour choisir. |
| `mondes/fabriquer.py` | Fabrique les images d'un monde d'après relief.json et lieux.json. |
| `mondes/fond_marin.py` | fond_marin.py <dossier des rocs> <sortie.glb> : le fond de la boule d'eau, un temple noyé. |
| `mondes/garlon_matieres.py` | Réunit les matières de Garlon et de son cheval, sans changer leur allure. |
| `mondes/glb.py` | écrit des maillages dans un .glb (positions, normales, ombre des creux, coordonnées d'image). |
| `mondes/gnipa_relief.gd` | Fabrique le relief du monde de glace « gnipa » |
| `mondes/grand_arbre.py` | L'arbre-monde : un arbre mort de 75 m, vu de partout. |
| `mondes/ilots.py` | ilots.py <sortie.glb> : ce qui est bâti ou posé sur les îlots du Griffon, et les sommets au loin. |
| `mondes/ilots_releves.py` | ilots_releves.py <dossier des sources> : les trois îlots du ciel, dans de la vraie roche. |
| `mondes/images.py` | Les images d'un monde : relief.exr (hauteurs en mètres) et matieres.png. |
| `mondes/labyrinthe.py` | Fabrique le relief, les matières et les pièces du labyrinthe. |
| `mondes/leger.py` | Allège un scan : maillage réduit, dépliage neuf, couleur et relief d'origine cuits dessus. |
| `mondes/matieres_feu.py` | fabrique assets/boss_final/monde/croute[_relief].webp, la croûte de la lave, et scories[_relief].webp, le basalte cassé de la rive et des plateaux. |
| `mondes/matieres_roches.py` | matieres_roches.py <dossier des images> <sortie> <nom>=<image>:<saturation>:<clarté>… : prépare des roches Poly Haven. |
| `mondes/parois.py` | parois.py <dossier des sources> : les parois du cratère et les blocs de sa rive, tirés de vrais relevés. |
| `mondes/photographier_carte.gd` | Images d'une carte faite d'un monde, comme en jouant |
| `mondes/photographier_monde.gd` | Images d'un autre monde, sans ouvrir la carte ni jouer |
| `mondes/photos_tombe.gd` | Photos de la tombe du Livre, seule, sans la carte d'essai |
| `mondes/pieces.py` | Bâtit les pièces d'architecture des vues : pierres usées, colonnes, arbres géants, lames, chaîne, clocher, pont. |
| `mondes/pont_des_sabres_images.py` | Le relief et les images du pont des mille sabres. |
| `mondes/pont_des_sabres_pieces.py` | Bâtit les pièces du pont des mille sabres : le pont, trois sabres, le naginata. |
| `montage_sorts_vide.py` | Les films de film_sorts_vide.gd, prêts pour la galerie. |
| `motifs_graves.py` | Les motifs gravés dans la pierre du combat final : portails, pierres de la foudre, signe du Sorcier, autels. |
| `nature/arbres.py` | une seule image pour tous les arbres (écorces + branches), et leurs maillages légers |
| `nature/cuire.py` | cuire.py essence indice nb_grappes nb_modeles : dessine à plat des branches de l'arbre source (vue de dessus et de côté) |
| `nature/eclaircir_herbe.py` | eclaircir_herbe.py <entrée> <sortie> : pied des touffes éclairci, tiges noires relevées, gazon court aux bords rongés |
| `nature/glb.py` | écrit un .glb simple : une maille, une ou plusieurs surfaces (positions, normales, uv, couleurs) |
| `nature/herbe.py` | touffes d'herbe vues de côté (4 par image), fougère, et rochers ramenés à la taille des anciens |
| `nature/legers.py` | legers.py [dossier] : la version vue de loin des gros rochers, à côté d'eux (<nom>_leger.glb). |
| `nature/lire.py` | lit les modèles .gltf de NATURE_TRAVAIL/sources (maillages, matières) pour les outils de la nature ; une bibliothèque, pas une commande. |
| `nature/masque.py` | masque.py <dossier du jeu> : masque.png, un point par mètre de carte : chemins, herbe, usure, distance aux arbres masque.py <dossier du jeu> <marche_vers_le_nord.json> : le même avec les « routes » et les « usures » de ce fichier, sous le nom « masque » |
| `nature/muraille.py` | pans, tours, coins, arches et porte de la muraille, entièrement calculés (aucun modèle d'origine). |
| `nature/nues.py` | branches nues (sans aiguilles) : pour les arbres morts et les moignons. |
| `nature/ombres.py` | pour chaque arbre, une silhouette pleine (tronc et branches en losanges), sans image ni transparence : elle ne sert qu'à faire l'ombre. |
| `nature/petits.py` | rochers, souches et troncs couchés allégés (Blender), sans image |
| `nature/porte_de_guerre.py` | porte_de_guerre.py maquette.glb assets/portes/porte_de_guerre.glb : la porte de la muraille, prête pour le jeu. |
| `nature/prendre_ph.py` | prendre_ph.py res nom... |
| `nature/rides.py` | Fait l'image des rides du vent sur l'eau (assets/nature/rides.png), qui se répète sans couture. |
| `nature/rochers.py` | les rochers de petits.py, étirés à la taille des anciens rochers de la carte (leurs boîtes et leurs noms ci-dessous), puis rangés dans jeu/ sous leur nom d'aujourd'hui |
| `nature/segmenter.py` | segmenter.py essence indice : range les branches d'un arbre Poly Haven (une par grosse branche) |
| `nature/variation.py` | deux nappes de taches larges (R 5 à 12 m, G 15 à 40 m), répétée tous les 128 m |
| `neant/bruits.py` | Les hasards dessinés dont se servent les images du Néant. |
| `neant/depots.py` | Ce que chaque esprit a laissé sur son arche : assets/boss_final/neant/depot_<element>.glb. |
| `neant/emblemes.py` | Les signes des cinq esprits, à graver sur la clef de chaque arche. |
| `neant/images_portail.py` | Dessine les images des passages du Néant, dans assets/boss_final/neant : |
| `neant/portail.py` | Taille les pierres du portail du Néant : assets/boss_final/neant/portail.glb. |
| `neant/sol.py` | Dessine le sol du Néant, dans assets/boss_final/neant : |
| `objets/fabriquer.py` | Fabrique les objets réalistes de la carte d'essai : assets/objets/*.glb. |
| `objets/forge.py` | de quoi fabriquer un objet du jeu dans Blender (bpy), pièce par pièce. |
| `objets/meubles.py` | ce qui est plus gros : coffres, mannequin, lutrin (voir forge.py). |
| `objets/outillage.py` | ce qui se tient et ce qui se chausse : hache, pioche, flèche, gantelets, bottes, pierre (voir forge.py). |
| `objets/pieces.py` | la forme de chaque objet (voir forge.py). |
| `objets/ranger.py` | Range les modèles fabriqués dans le jeu, en partageant leurs matières. |
| `pannes/essai_trame_include.gd` | La copie tramée d'un shader garde ses #include |
| `photo_acte3.gd` | Les scènes de l'acte 3 de l'histoire (quêtes 12 à 15), dans le jeu |
| `photo_acte4.gd` | L'histoire, quêtes 16 à 18 : la scène la plus forte de chacune |
| `photo_arene.gd` | Une image d'un sujet de l'arène du montreur, sur la carte d'essai |
| `photo_armes.gd` | Une arme ou un objet tenu par le héros, sous tous les angles |
| `photo_barres_boss.gd` | Les barres de vie pendant un combat de boss, en photos |
| `photo_barres_plates.gd` | Les barres de vie à plat, en photos et mesurées |
| `photo_bouton_special.gd` | Le bouton de l'action du moment, allumé, au cercle des orages |
| `photo_chaudron_du_siege.gd` | Le chaudron du rempart, de nuit, pour le juge |
| `photo_choc_du_siege.gd` | L'aube du grand siège, trois vues pour le juge |
| `photo_cotes.gd` | Les cartes ne sont pas en miroir : quatre endroits autour de la forteresse |
| `photo_cour_roland.gd` | Roland et ses deux mannequins, dans la cour du château |
| `photo_dans_la_carte.gd` | Images d'un coin d'une carte, vues depuis un de ses nœuds |
| `photo_eglise.gd` | L'église noire dans la vraie carte d'essai : trois vues sur une planche |
| `photo_etapes.gd` | Une image par étape d'une quête de l'histoire, dans le jeu |
| `photo_flammes.gd` | Les flammes au sol des dragons, avant et après « flammes_legeres » |
| `photo_fosse_du_siege.gd` | Devant la tour de la porte du grand siège, deux vues pour le juge |
| `photo_gardiens_morts.gd` | Les gardiens des îles morts : couchés au sol, ou en l'air ? |
| `photo_histoire_acte1a.gd` | Les quêtes 1 à 3 en images, sur la carte d'essai |
| `photo_histoire_acte2a.gd` | Les quêtes 7 à 9 en images : la scène la plus forte de chacune |
| `photo_histoire_acte2b.gd` | La nuit du grand siège, deux images pour le juge |
| `photo_histoire_ecran.gd` | Ce que le joueur voit de l'histoire, en images |
| `photo_implosion.gd` | L'implosion de Sauron efface-t-elle le sol ? |
| `photo_kraken_au_bord.gd` | Le Kraken surgit au bord de la dalle du Néant (en images) |
| `photo_lance_chargee.gd` | La lance qui garde l'éclair, et le héros qui le porte |
| `photo_meurtrieres.gd` | Les meurtrières de la Forteresse du Nord, en images (carte d'essai) |
| `photo_modeles/lumiere_jeu.py` | pose dans un mini-projet la lumière de la carte d'essai, prise dans les fichiers du jeu. |
| `photo_modeles/photo_modeles.py` | une planche de modèles .glb, photographiés par Godot dans la lumière de la carte d'essai. |
| `photo_modeles/silhouette.py` | silhouette.py <sortie.glb> : une silhouette humaine de 1,80 m, grise et mate, sans visage. |
| `photo_modeles/studio.gd` | Une planche de modèles .glb, photographiés par la carte graphique |
| `photo_mort_sorcier.gd` | La mort du Sorcier en images, une par seconde, du début à la fin |
| `photo_navire.gd` | Le navire fantôme sur la carte d'essai, de nuit puis de jour |
| `photo_nuit_acte1a.gd` | La nuit de la quête 2, avant et après les torches |
| `photo_orages.gd` | Le gardien des orages fendu, en images, sur la carte d'essai |
| `photo_orbe_sceau.gd` | L'orbe et le sceau de Sauron en images, sur la dalle du Néant |
| `photo_peaux_vorndrak.gd` | Les peaux de Vorndrak côte à côte : de près, en vol, de nuit |
| `photo_pique.gd` | Le piqué du planeur en images (carte d'essai) |
| `photo_quetes_en_chemin.gd` | Les choses prises en chemin, quêtes 1 à 5, comme à l'écran |
| `photo_remparts.gd` | Le passage de la tour du rempart ouest, en images (carte d'essai) |
| `photo_repas.gd` | Le héros assis qui mange : de près, et à distance de jeu |
| `photo_rien_ne_depasse.gd` | Vu de l'intérieur, au pire moment du geste |
| `photo_sorcier.gd` | Le Sorcier en images, de près et de loin, avec ce que coûte son allure |
| `photo_statue.gd` | La statue du vainqueur, pour le juge : de loin, de près, la nuit |
| `photo_tetes_du_ver.gd` | Les têtes du Ver à choisir, dans les matières du jeu |
| `photo_tisseombre.gd` | Le Tisseombre en images, dans le jeu |
| `photo_ton_ombre.gd` | Ton ombre en images, sur la dalle du Néant |
| `photo_touches.gd` | Échap > Options > Touches, en photo, un échange proposé |
| `photo_trou_du_ver.gd` | Les trous du Ver, vus de près, de biais et du bord |
| `photos_arches/arches_allumees.gd` | Les cinq arches des esprits, toutes allumées, sur l'anneau de la dalle |
| `photos_objets.gd` | Les petites images des objets, photographiées sur leur modèle |
| `pilote_forme_tisseombre.gd` | Combien de temps tient la forme du Vide, et ce qu'elle fait |
| `pilote_tisseombre.gd` | Les dégâts du Tisseombre, comparés à l'arc, l'épée et le bâton |
| `pilote_vie_tisseombre.gd` | La vie que sa malédiction rend au Tisseombre, contre une vague et contre un gros ennemi seul, sans (0) puis avec (1) la vie rendue |
| `placer_ennemis.gd` | Calcule les postes des ennemis d'après la carte |
| `plus_de_cartoon/planche.py` | planche.py <dossier> <sortie> : range les photos en planches légères et numérotées (12 par planche). |
| `plus_de_cartoon/tour.gd` | Le tour en photos : la carte telle qu'on la voit, et ses fenêtres |
| `pointeurs_fer.py` | Sculpte et éclaire les pointeurs de la souris de la carte d'essai (assets/interface/signes/). |
| `porte_mcp/lancer.sh` | Démarre le serveur MCP du jeu ; prépare d'abord son environnement Python s'il manque. |
| `porte_mcp/passage.py` | Ce qui relie le serveur MCP au jeu : trois fichiers du dossier messages/. |
| `porte_mcp/serveur.py` | Serveur MCP du jeu : chaque action annoncée par la partie ouverte devient un outil. |
| `porte_mcp/test_bout_en_bout.py` | Du client MCP au vrai jeu, sans fenêtre : ramener des objets trop forts. |
| `porte_mcp/test_serveur.py` | Vérifie le serveur MCP avec un faux jeu, par le vrai protocole (stdio) : <venv>/bin/python outils/porte_mcp/test_serveur.py |
| `poses_du_gardien.gd` | Pour chaque geste du gardien des orages, à chaque vingtième de sa durée : la hauteur de sa tête, de ses genoux et de ses hanches, par rapport à debout (« Repos »). |
| `poseur/photos_osric.gd` | Osric sur son trône, de près et à distance de jeu |
| `poseur/roi_alleger.py` | le vieux roi (« Ancient Germanic Warrior King », Pigcraft) allégé, debout, face à +Z du jeu. |
| `poseur/roi_gestes.py` | les poses du vieux roi, sur le squelette d'outils/benkei/ossature.py. |
| `poseur_cote/phare.py` | Le phare aux deux étages (« Lighthouse_of_X-FivE ») mis aux mesures du phare du jeu : tout le dehors entre le mur du jeu (r >= 3.05) et la rampe (r <= 3.55), le sol de la terrasse du haut sous la dalle (y 14.9), la lanterne posée sur la dalle (y 15), la porte ouverte en +x, une brèche dans le parapet là où la rampe arrive. |
| `poseur_cote/phare_loin.py` | Version de loin du phare : allège le modèle, puis remet ses normales à l'endroit. |
| `poseur_cote/photos.gd` | Les modèles posés sur la côte de la quête 4 (le phare, la carcasse, la coque), sur la vraie carte d'essai : deux photos de chacun pour le juge, une de près, une à distance de jeu. |
| `poseur_cote/photos_phare.gd` | Le phare de près, pour le juge : le pied de la rampe, ses marches, le sommet, le foyer éteint puis allumé, et le passage du modèle à sa version légère (à 40 et 51 m). |
| `poste/au-calme` | au-calme <commande…> : lance une commande locale en basse priorité, peu à la fois sur le poste. |
| `poste/copie-legere` | copie-legere <branche> <dossier> : copie de travail git sans images ni modèles (environ 10 Mo au lieu de plusieurs Go), à partir de origin/main, ou de la branche si elle existe déjà. |
| `poste/degager-liaison` | répare la liaison WSL -> Windows quand powershell.exe ne répond plus. |
| `poste/envoyer` | envoyer <copie git> [options de git push] : envoie la branche de cette copie vers GitHub, un seul envoi à la fois sur le poste (la ligne est lente), après avoir cherché ce qui ne doit pas être public. |
| `poste/noter` | ajoute UNE ligne à l'historique du travail (dossier traces/ de MON_JEU_DONNEES). |
| `poste/regles` | regles [--nom <agent>] [arguments de l'outil…] : affiche les règles du moment (REGLES.md, dans MON_JEU_DONNEES) que cet agent n'a pas encore vues (deux fois chacune), et rien s'il n'y a rien de neuf. |
| `poulpe/arbre.py` | arbre.py <id> x y z : soude la numérisation, part de la bouche, trouve les huit bras et leur ligne du milieu |
| `poulpe/balanes.py` | vrais coquillages (balanes) semés sur la peau |
| `poulpe/bec.py` | le vrai bec du poulpe, tiré d'un calmar de Humboldt ; une bibliothèque, pas une commande. |
| `poulpe/bras.py` | prend le bras le plus net du grand poulpe (7fb48f6c), le déroule tout droit. |
| `poulpe/bras_jeu.py` | bras_jeu.py [gueule calmar poulpe] : le vrai bras de poulpe, allégé et à os, prêt pour ossature/tentacule.gd du jeu. |
| `poulpe/bras_vivant.py` | le bras du vieux poulpe, moins régulier, avec huit gestes de repos (Idle_0 à Idle_7) : les courbes de l'image choisie, en mouvement lent. |
| `poulpe/corps_jeu.py` | le vieux poulpe (k1.py, variante 2) sans ses bras, allégé et à os, prêt pour boss_final/eau/kraken.gd du jeu. |
| `poulpe/corps_jeu.sh` | Sur le serveur : copie jetable, le GLB et une planche reviennent dans zz_corps/ |
| `poulpe/glb.py` | lit un .glb en tableaux numpy pour les outils du poulpe ; une bibliothèque, pas une commande. |
| `poulpe/k1.py` | le grand poulpe des abysses, d'après un vrai poulpe géant du Pacifique |
| `poulpe/monstre.py` | outils communs. |
| `poulpe/oursin.py` | 1 = oursin des abysses (vraie coque + épines fines) ; 2 = mine vivante (vrai oursin rouge, épines épaisses, coquillages) |
| `poulpe/oursin_jeu.py` | l'oursin n° 1 de la galerie (« Épines fines »), allégé, prêt pour boss_final/eau/oursins.gd. |
| `poulpe/points.py` | points.py <id>... |
| `poulpe/voir_corps.py` | remonte le GLB du corps et ses huit bras comme le jeu, et photographie : repos, bec ouvert, avaler, mort |
| `quetes_c2/photos.gd` | Les sept choses de la route des quêtes 7 à 9, dans la vraie carte d'essai |
| `reglages.py` | Les réglages du poste pour les outils en Python : lire("MON_JEU_CACHE"). |
| `reglages.sh` | Lu par les outils en bash : les réglages du poste, sinon leurs valeurs habituelles (reglages.exemple). |
| `remplacements/carre_uv.py` | carre_uv.py scan.gltf : le plus grand carré de pierre pleine dans l image du scan, pour peindre le dessous que mailles.py ferme |
| `remplacements/mailles.py` | mailles.py (Blender) source.gltf sortie_dossier modeles.json [clé] : les remplaçants d'anciens modèles, tirés d'un scan |
| `remplacements/objets.py` | objets.py (Blender) modeles.json famille sortie_dossier : les remplaçants d'objets peints (tonneau, caisse…), pris d'un modèle |
| `remplacements/photo_seule.gd` | Un ancien modèle et son remplaçant, seuls dans une petite scène, avec leur mesure |
| `remplacements/recadre.py` | recadre.py source_dossier sortie_dossier gauche haut droite bas cote : les images d'un modèle à plusieurs pièces sur une seule planche, réduites au carré d'une pièce (fractions de la planche, l'origine en haut à gauche) et à cote x cote pixels. |
| `rendu/mesure_eglise.gd` | Ce que coûte l'église noire, dehors, dans la nef et au départ |
| `rendu/mesure_lenteur.gd` | Ce que la carte d'essai donne à dessiner, au château (88 ; 5) |
| `rendu/mesure_ombres.gd` | Les ombres d'avant contre les ombres réduites, mêmes vues, même partie |
| `rendu/mesure_premiere_partie.gd` | Ce que coûte la préparation des shaders à la première partie |
| `rendu/mesure_premiere_partie.sh` | La première partie d'un joueur neuf : ce que coûtent les shaders |
| `rendu/photo_question.gd` | La question du rendu, à l'accueil, pour le juge : |
| `rendu/preuve.sh` | preuve.sh <rendu> <dossier> : les mêmes vues de la carte d'essai dans un rendu nommé exprès (forward_plus ou gl_compatibility), pour comparer l'image de l'éditeur (F5) et celle de nos lanceurs. |
| `rendu/qualite.gd` | La même vue du camp de la carte d'essai à chaque niveau de « Qualité de l'image » (reglages_image.json, « largeur »), pour comparer les deux rendus. |
| `rendu/qualite.sh` | qualite.sh <rendu> <dossier> : les niveaux de « Qualité de l'image » dans un rendu nommé exprès. |
| `rendu/reglages.gd` | Écrit le rendu réellement pris et les réglages d'image qui pourraient différer entre deux lancements. |
| `rendu/relance_reelle.sh` | relance_reelle.sh <dossier> : la vraie relance, avec une fenêtre. |
| `renforcer_les_groupes.gd` | Des groupes plus nombreux, aux mêmes endroits |
| `reunir_les_corps.gd` | Écrit d'avance les corps réunis des squelettes |
| `serveur/agents` | nos agents vivent sur le serveur, on les tient d'ici. |
| `serveur/calcul` | lance un calcul sur le serveur, comme s'il était ici. |
| `serveur/cote-serveur/agents-cage/a-juger` | a-juger <image> "ce qui a changé" : range l'image là où le juge la trouve, et l'inscrit dans la liste |
| `serveur/cote-serveur/agents-cage/cage-interieure` | cage-interieure "<commande>" : Claude Code passe par ici pour chaque commande, crochet ou serveur MCP (CLAUDE_CODE_SHELL_PREFIX). |
| `serveur/cote-serveur/agents-cage/consignes` | consignes [--attendre 600] [--toutes] : les nouvelles consignes du lanceur, chacune une seule fois. |
| `serveur/cote-serveur/agents-cage/dire` | dire "…" : une ligne au journal, que le lanceur lit |
| `serveur/cote-serveur/agents-cage/essai` | demande un calcul à la file commune, sur le dernier commit de la copie. |
| `serveur/cote-serveur/agents.py` | fait vivre nos agents sur le serveur. |
| `serveur/cote-serveur/cage` | cage [--reseau] <commande> : la cage d'administration. |
| `serveur/cote-serveur/dans-cage/blender` | blender 4.5.18, le même que sur le PC, sans fenêtre, avec le nombre de fils réservé |
| `serveur/cote-serveur/dans-cage/godot` | godot, godot-tour : Godot 4.8 dans la cage du serveur. |
| `serveur/cote-serveur/dans-cage/godot-tour` | godot, godot-tour : Godot 4.8 dans la cage du serveur. |
| `serveur/cote-serveur/dans-cage/image.gd` | Ouvre une scène du jeu, laisse passer quelques images, enregistre la vue. |
| `serveur/cote-serveur/dans-cage/jeu-image` | jeu-image <scène> <sortie.jpg> [images à laisser passer : 60] [options de Godot…] : une vue du jeu, 1280×720, dessinée par le processeur |
| `serveur/cote-serveur/dans-cage/jeu-test` | jeu-test scripts/test_x.gd : un test comme outils/verifier.sh (options de l'en-tête). |
| `serveur/cote-serveur/detache` | detache [--reseau] <nom> <fichier de sortie> <commande> : lance dans la cage un travail qui continue si la connexion coupe. |
| `serveur/cote-serveur/jeu.py` | la file commune du serveur. |
| `serveur/cote-serveur/jumeaux.py` | Fichiers jumeaux : deux fichiers au contenu identique partagent leurs morceaux de disque. |
| `serveur/cote-serveur/tranche` | tient la limite commune de mémoire (MEMOIRE_GO, fichier « limites ») par le système (unité systemd temporaire, aucun fichier écrit par nous) et la vérifie. |
| `serveur/envoyeur/envoyer` | demande à l'envoyeur de porter ton travail sur GitHub. |
| `serveur/envoyeur/envoyeur.py` | L'envoyeur : porte sur GitHub le travail des agents du serveur. |
| `serveur/envoyeur/test_envoyeur.py` | Essaie l'envoyeur sans rien envoyer : un faux GitHub et un faux gh, dans un dossier jetable. |
| `serveur/journal-local` | un seul programme lit le journal du serveur, une fois par minute, pour tout le poste. |
| `serveur/test_agents.py` | Essais de l'outil « agents », sans serveur : ce qui ne doit jamais partir, et ce qui revient. |
| `signes_fer.py` | Dessine les signes flottants et les pointeurs de la carte d'essai (assets/interface/signes/). |
| `signes_halo.py` | Dessine la bande de signes du halo divin (scripts/halo_divin.gd) : |
| `sketchfab/sketchfab` | Cherche et prend des modèles libres sur Sketchfab. |
| `sketchfab/test_sketchfab.py` | Vérifie outils/sketchfab sans rien demander au site : un faux curl répond. |
| `sons/chercher.py` | Cherche des clips de FSD50K par mots (titre et mots-clés), licences acceptées seulement. |
| `sons/choix.py` | Écrit choix.json : quel clip pour quel emplacement (paquet 1). |
| `sons/lister_fsd50k.py` | Lit les fiches de FSD50K (Freesound, UPF, publié sur Zenodo, copie Hugging Face) et garde une ligne par son utile : licence CC0 ou CC-BY, classe utile. |
| `sons/preparer.py` | Prépare les sons provisoires, sur le serveur (ffmpeg, Internet). |
| `sons/preparer.sh` | Sur le serveur : prépare les sons de choix.json et les range dans sons.tar. |
| `sons/ranger.py` | Range ce que preparer.py a fait dans le dépôt. |
| `squelettes/champ.py` | outils de forme. |
| `squelettes/corps.py` | corps.py [finesse en mm] [variante] : un vieux mort-vivant à partir d'un vrai squelette (BodyParts3D, CC-BY 4.0) : les os, des tendons secs là où étaient les muscles, une peau tendue et déchirée par-dessus, le tout fondu en un seul maillage. |
| `squelettes/exporter.py` | exporter.py role... |
| `squelettes/gestes_kk.py` | relève les gestes du jeu : rotation de chaque os depuis la pose T, et déplacement des hanches |
| `squelettes/habiller.py` | habiller.py variante [triangles] : du maillage fin au corps du jeu : allège, relie aux os, déplie, peint (os taché et fissuré, peau et tendons bruns), met en pose T, range dans brouillons/corps-<v>.blend |
| `squelettes/hache_en_main.py` | hache_en_main.py allegee.glb sortie.glb longueur prise : une hache prête pour la main d'un draugr (« arme_en_main », pnjs.json) |
| `squelettes/lire_os.py` | la liste des os et des muscles pris dans BodyParts3D, et leur lecture (points et triangles, en millimètres) |
| `squelettes/loin.py` | loin.py modele.glb… : ajoute à un ennemi fini sa version simple, le maillage « Loin » : mêmes os, une seule matière. |
| `squelettes/monter.py` | outils communs. |
| `squelettes/photo_jeu.gd` | Squelettes et draugrs réalistes, dans la vraie carte d'essai : photos (jour, nuit, de près, à 20 m) et images par seconde avec vingt à l'écran, nouveaux corps puis anciens. |
| `squelettes/prendre.py` | Prend les douze modèles de départ (CC-BY 4.0, auteurs dans assets/creatures/squelettes/License.txt) dans Objaverse, où des copies sont publiées par l'Allen Institute for AI : python3 -I outils/squelettes/prendre.py <atelier> |
| `squelettes/prendre_os.py` | Prend les os et les muscles de `os_bp3d.txt` dans l'archive publique de BodyParts3D (© The Database Center for Life Science, CC-BY 4.0), sans la télécharger en entier : |
| `squelettes/roles.py` | roles.py role... |
| `squelettes/tas_d_os.py` | Le tas d'os que laisse un squelette tombé : les os du squelette archer, défaits et posés au sol. |
| `squelettes/verif.py` | verif.py modele clip:image[:tete] ... |
| `suivi_chemins.gd` | Observe un ennemi qui court vers son but, image par image |
| `taille_de_pierre.py` | ce que partagent les décors taillés pierre par pierre. |
| `terrain_lib.gd` | Chargement : `const TerrainLib = preload("res://outils/terrain_lib.gd")` (pas de class_name : ce projet n'a pas de cache de classes globales en mode --script headless, le preload explicite est plus fiable). |
| `terrain_modifs.gd` | Coeur de calcul du pipeline : applique les modifications declarees en donnees (terrain_modifications.json) a une grille de base (la source de verite). |
| `test_chemins_des_modeles.py` | Un modèle ou une archive piégés ne font lire aucun fichier hors de leur dossier. |
| `test_lire_partie.py` | Vérifie outils/lire_partie.py sur une petite partie inventée : python3 outils/test_lire_partie.py |
| `test_reparer_copie.sh` | la copie Windows abimee se repare-t-elle ? |
| `tests_groupes/empreinte.py` | ce qu'un test lit, d'après le dépôt git, et une empreinte de tout cela. |
| `textures_carte.py` | Dessine à l'encre les petites images de la carte en parchemin (assets/carte/parchemin/). |
| `textures_fer.py` | Dessine les textures du thème « Fer et parchemin » (assets/interface/themes/fer/). |
| `tracer_circuit_boss.gd` | Calcule la ronde du dragon autour du lac |
| `ver/exporter.py` | Range les images et les modèles dans le jeu. |
| `ver/fabriquer.py` | Les modèles du Ver et des ruines, calculés : tête, anneau, petite tête, colonnes, côtes. |
| `ver/gueules.py` | Trois têtes du Ver à proposer, calculées : une vraie gueule de ver géant, ronde, plusieurs rangs de dents, une peau plissée et usée, du volume même de profil. |
| `ver/matieres.py` | Les matières du Ver, calculées et sans couture : écailles, chair, os. |
| `ver/rochers.py` | Les trois rochers de Poly Haven, allégés, dans un .glb chacun (bpy). |
| `verif_chargement_scene.gd` | Verifie que la scene principale se charge et s'instancie sans erreur. |
| `verifier.sh` | la seule commande a lancer pour savoir si le projet est en bon etat. |
| `verifier_modeles.gd` | après l'import, compte tous les modèles, scènes et matières de la copie qui ne se chargent pas. |
| `verifier_monde.gd` | contrôle permanent des invariants géométriques du monde |
| `verifier_scripts.gd` | charge chaque script du jeu, et nomme ceux qui ne s'analysent pas. |
| `verifier_terrain.gd` | Outil "source de verite" -- verification. |
| `version_testeur/essayer.sh` | Sur le serveur, un jeu à la fois : « complet », ou le nom d'un chapitre pas encore prêt. |
| `version_testeur/faire.sh` | Fabrique la version à donner à un testeur : un dossier compressé, sans installation. |
| `version_testeur/regler.sh` | Sur le serveur : un chapitre avec plusieurs héros, pour choisir sa difficulté. |
| `vignettes_montreur.gd` | Les petites images de la fenêtre du montreur |
| `voix/cri_de_sauron.py` | Le cri provisoire de Sauron à l'implosion, « Destruction ! |
| `voix/ordres_du_seigneur.py` | Les ordres provisoires du seigneur draugr, à son entrée dans la salle : voix de synthèse (Supertonic 3, M4), plus grave, rauque, creuse, écho de crypte ; forte (-15 LUFS) sans saturer. |
| `voix/synthese.py` | Voix provisoires des esprits du boss final : Supertonic 3 (Supertone Inc., modèle sous OpenRAIL-M), puis un traitement (plus grave, écho de pierre, souffle, légère saturation). |
