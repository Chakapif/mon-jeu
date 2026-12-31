# Tous les outils

Écrit par `outils/depot/lister_outils.py` d'après l'en-tête de chaque outil : pour changer une ligne, changer
l'en-tête de l'outil, puis relancer. Les grands outils ont leur mode d'emploi dans [`LISEZMOI.md`](./LISEZMOI.md).

344 outils, 0 sans en-tête.

| Outil | À quoi il sert |
|---|---|
| `adoucir_etoiles.py` | Enlève les étoiles de l'image de la Voie lactée et garde ses lueurs. |
| `arene_vide.py` | taille l'arène de pierre qui flotte derrière le portail du sorcier. |
| `armes/bandes_bouclier_rond.py` | Bouclier rond : cinq bandes de fer égales, à bouts droits et rivetés, à la place des huit du modèle. |
| `armes/fabriquer.py` | Fabrique les armes du héros : assets/armes_heros/<id>.glb et <id>_neant.glb. |
| `armes/marteler.py` | Refait l'acier du marteau de guerre d'Isaure : martelé, sombre, usé aux arêtes ; et amincit son manche. |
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
| `benkei/tete_extraite.py` | tete_extraite.py original.glb tete.npz : la peau, la capuche et les yeux du modèle d'origine, avant allégement |
| `benkei/tete_origine.py` | tete_origine.py modele.glb tete.npz : retrouve la place de la tête d'origine (avant allégement) dans notre modèle, par l'image (mêmes UV). |
| `benkei/tete_posee.py` | tete_posee.py modele.glb tete.npz sortie.glb : remplace la tête allégée (visage, capuche, yeux) par celle du modèle d'origine : même place, même image, sans déchirure. |
| `benkei/transposer.py` | transposer.py corps.glb sortie.glb dossier_des_gestes nom=Fichier/Clip … [ecart=8] [jambe=1.2] [garder=1 : garde aussi les anciens gestes] [zero=1 : le corps flottait debout, ses pieds sont ramenés à la hauteur zéro] : pose nos gestes sur un corps humanoïde, sans Blender ni serveur (numpy, quelques secondes). |
| `benkei/voir.py` | voir.py modele.glb sortie.jpg vue … ; vue = geste@instant,angle,hauteur visée,rayon[,x,z] : dessine un modèle animé sur le processeur, en deux secondes, sans carte graphique ni file d'attente. |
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
| `chateau_nord/vantaux.py` | les battants ferrés de la grande porte et des portes de côté. |
| `chevaliers/assembler.py` | assembler.py chevalier/statue entrée.glb sortie.glb : range un modèle fini pour qu'il coûte peu à dessiner. |
| `controle_signes.py` | Refuse, dans nos signes gravés, toute lettre runique connue et toute croix. |
| `corps_des_squelettes.gd` | Les morceaux à réunir de chaque squelette du jeu, habillé et armé comme en jeu. |
| `deplacer_ennemis.gd` | Dégage la porte et les murs du château (carte d'essai) |
| `depot/controler_branche.py` | Ce qu'une branche change, avant de la fusionner : outils/depot/controler_branche.py <branche> [base : origin/main] |
| `depot/lister_outils.py` | Écrit le tableau outil par outil (outils/TOUS_LES_OUTILS.md) d'après l'en-tête de chaque outil, et signale ceux qui n'en ont pas. |
| `depot/perdu_entre.py` | Ce qu'une version du jeu a perdu ou gagné par rapport à une autre : outils/depot/perdu_entre.py <avant> <après> |
| `depot/reunir` | reunir <branche neuve> <base> <tête> <message> [<tête> <message>…] : réunit plusieurs branches en une, un commit de fusion par tête, sans toucher aux fichiers de la copie de travail. |
| `depot/test_listes.py` | Vérifie les deux listes écrites d'après le dépôt (outils et banque) : python3 outils/depot/test_listes.py |
| `depot/test_verifier_prive.py` | Vérifie verifier_prive.py dans un dépôt jetable : python3 outils/depot/test_verifier_prive.py |
| `depot/verifier_prive.py` | Cherche ce qui ne doit jamais entrer dans ce dépôt public : clés, adresses, noms de personnes et de machines. |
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
| `ecrire_parties_a_la_longue_vue.gd` | Des parties enregistrées longue-vue en main |
| `ecrire_parties_a_sa_place.gd` | Des parties où la longue-vue a déjà son emplacement |
| `ecrire_parties_anciennes.gd` | Les fausses parties de scripts/parties_d_essai/ |
| `ecrire_parties_de_main.gd` | Quatre parties enregistrées par le jeu d'avant #703 |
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
| `foudre/chevalier/attente.py` | attente.py corps.glb : « attente », sa pose d'origine (les deux mains sur l'épée plantée), qui respire à peine ; « a_terre » ; et la course calmée. |
| `foudre/chevalier/au_sol.py` | au_sol.py entree.glb sortie.glb [nom de geste …] : pose le corps au sol pendant une mort (sinon il finit couché dans le vide). |
| `foudre/chevalier/planche.py` | planche.py corps.glb sortie.jpg nom@t … : chaque geste à un instant donné, de trois quarts et de côté. |
| `foudre/chevalier/squelette.py` | squelette.py B.glb sortie.glb : le chevalier sans tête, allégé, sur les os des gestes KayKit. |
| `foudre/chevalier/transposer.py` | transposer.py corps.glb sortie.glb dossier_des_gestes nom=Fichier/Clip … [ecart=8] [jambe=1.2] [garder=1 : garde aussi les anciens gestes] [zero=1 : le corps flottait debout, ses pieds sont ramenés à la hauteur zéro] : pose nos gestes sur un corps humanoïde, sans Blender ni serveur (numpy, quelques secondes). |
| `foudre/pierres.py` | Taille les pierres de la plateforme de foudre : assets/boss_final/foudre/pierres.glb. |
| `galerie/galerie` | Galerie locale : on voit les candidats (modèles, lieux, images) dans son navigateur, et on clique. |
| `galerie/test_galerie.py` | Vérifie la galerie avec son sujet d'exemple, dans un dossier temporaire : python3 outils/galerie/test_galerie.py |
| `galerie/test_page.py` | Vérifie dans Firefox qu'aucune réponse ne se perd : python3 outils/galerie/test_page.py |
| `generer_carte.gd` | Dessine la carte du monde vue de dessus (relief, eau, rochers, forêts, château) à partir des données du monde, sans caméra ni rendu : marche en --headless. |
| `generer_carte_essai.gd` | Récrit CARTE_D_ESSAI.md d'après les fiches : |
| `generer_ciel.gd` | Prépare les images du ciel spatial (assets/ciel/) |
| `generer_terrain.gd` | Outil "source de verite" -- generation. |
| `generer_themes.gd` | Écrit les thèmes de l'interface (assets/interface/themes/) |
| `gestes/copier.py` | modele.glb sortie.glb source.glb table.json geste=Clip … : recopie les gestes d'une bête sur une autre. |
| `gestes/fabriquer_gestes.gd` | Fabrique les gestes réalistes des humanoïdes |
| `gestes/inventer.py` | source.glb sortie.glb gestes.json : invente des gestes sur le squelette KayKit, par directions. |
| `gestes/poser_gestes.py` | poser_gestes.py modele.glb sortie.glb [options] [nom=Fichier/Clip …] : pose nos gestes sur un corps humanoïde dont les os ont d'autres noms (quelques secondes). |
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
| `jouer_windows.sh` | depuis WSL, joue avec le Godot de Windows, donc avec la carte graphique. |
| `lance_orage.py` | forge la lance de fer du cercle des orages. |
| `lire_partie.py` | Ce qui est arrivé dans une partie : ennemis, objets, blocages, combats, essais faits. |
| `lister_combat.gd` | Écrit la liste des fichiers lus pour la première fois en combat |
| `lister_lieu.gd` | Écrit la liste des fichiers qu'un lieu lit en s'ouvrant |
| `maison/fabriquer.py` | les pièces de la maison à construire, en deux ensembles (« torchis », « rondins »). |
| `maison/formes.py` | les briques de fabriquer.py (poutres, pierres, enduit), en Python et numpy. |
| `maison/literie.py` | La literie du lit de la maison : une couverture de laine à plis (couverture.glb) et un drap de lin usé, à la place du drap uni de « Gothic Bed 01 ». |
| `maison/matieres.py` | prépare les images de la maison, à partir de photos de Poly Haven (CC0). |
| `matieres/matieres.py` | matieres.py mesurer modele.glb [...] : lumière renvoyée par chaque matière d'un modèle, pesée par la surface vraiment visible. |
| `matieres/metal_vrai.py` | metal_vrai.py entree.glb sortie.glb : rend leur métal aux armures qui sortent noires dans le jeu. |
| `matieres/sommets_en_image.py` | sommets_en_image.py entree.glb sortie.glb : range les couleurs par sommet (COLOR_0) dans une petite image. |
| `mesurer_combats.gd` | Le rythme des combats de la carte d'essai, en chiffres |
| `mesurer_iles.gd` | Coût d'affichage des îles volantes, avec et sans, depuis le départ et près du lac. |
| `mesurer_lointains.gd` | Ce que coûtent les ennemis vus de très loin (ennemis_lointains.gd), carte d'essai : au-dessus du château et de la plaine, à 110 m, sans puis avec. |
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
| `mondes/fond_marin.py` | fond_marin.py <dossier des rocs> <sortie.glb> : le fond de la boule d'eau, un temple noyé. |
| `mondes/glb.py` | écrit des maillages dans un .glb (positions, normales, ombre des creux, coordonnées d'image). |
| `mondes/ilots.py` | ilots.py <sortie.glb> : ce qui est bâti ou posé sur les îlots du Griffon, et les sommets au loin. |
| `mondes/ilots_releves.py` | ilots_releves.py <dossier des sources> : les trois îlots du ciel, dans de la vraie roche. |
| `mondes/images.py` | Les images d'un monde : relief.exr (hauteurs en mètres) et matieres.png. |
| `mondes/matieres_feu.py` | fabrique assets/boss_final/monde/croute[_relief].webp, la croûte de la lave, et scories[_relief].webp, le basalte cassé de la rive et des plateaux. |
| `mondes/matieres_roches.py` | matieres_roches.py <dossier des images> <sortie> <nom>=<image>:<saturation>:<clarté>… : prépare des roches Poly Haven. |
| `mondes/parois.py` | parois.py <dossier des sources> : les parois du cratère et les blocs de sa rive, tirés de vrais relevés. |
| `mondes/photographier_monde.gd` | Images d'un autre monde, sans ouvrir la carte ni jouer |
| `motifs_graves.py` | Les motifs gravés dans la pierre du combat final : portails, pierres de la foudre, signe du Sorcier, autels. |
| `nature/arbres.py` | une seule image pour tous les arbres (écorces + branches), et leurs maillages légers |
| `nature/cuire.py` | cuire.py essence indice nb_grappes nb_modeles : dessine à plat des branches de l'arbre source (vue de dessus et de côté) |
| `nature/eclaircir_herbe.py` | eclaircir_herbe.py <entrée> <sortie> : pied des touffes éclairci, tiges noires relevées, gazon court aux bords rongés |
| `nature/glb.py` | écrit un .glb simple : une maille, une ou plusieurs surfaces (positions, normales, uv, couleurs) |
| `nature/herbe.py` | touffes d'herbe vues de côté (4 par image), fougère, et rochers ramenés à la taille des anciens |
| `nature/legers.py` | legers.py [dossier] : la version vue de loin des gros rochers, à côté d'eux (<nom>_leger.glb). |
| `nature/lire.py` | lit les modèles .gltf de NATURE_TRAVAIL/sources (maillages, matières) pour les outils de la nature ; une bibliothèque, pas une commande. |
| `nature/masque.py` | masque.py <dossier du jeu> : masque.png, un point par mètre de carte : chemins, herbe, usure, distance aux arbres |
| `nature/nues.py` | branches nues (sans aiguilles) : pour les arbres morts et les moignons. |
| `nature/ombres.py` | pour chaque arbre, une silhouette pleine (tronc et branches en losanges), sans image ni transparence : elle ne sert qu'à faire l'ombre. |
| `nature/petits.py` | rochers, souches et troncs couchés allégés (Blender), sans image |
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
| `photo_armes.gd` | Une arme ou un objet tenu par le héros, sous tous les angles |
| `photo_avion.gd` | Un modèle en images, sous plusieurs angles |
| `photo_modeles/lumiere_jeu.py` | pose dans un mini-projet la lumière de la carte d'essai, prise dans les fichiers du jeu. |
| `photo_modeles/photo_modeles.py` | une planche de modèles .glb, photographiés par Godot dans la lumière de la carte d'essai. |
| `photo_modeles/silhouette.py` | silhouette.py <sortie.glb> : une silhouette humaine de 1,80 m, grise et mate, sans visage. |
| `photo_modeles/studio.gd` | Une planche de modèles .glb, photographiés par la carte graphique |
| `photo_tisseombre.gd` | Le Tisseombre en images, dans le jeu |
| `photos_objets.gd` | Les petites images des objets, photographiées sur leur modèle |
| `pilote_tisseombre.gd` | Les dégâts du Tisseombre, comparés à l'arc, l'épée et le bâton |
| `placer_ennemis.gd` | Calcule les postes des ennemis d'après la carte |
| `plus_de_cartoon/planche.py` | planche.py <dossier> <sortie> : range les photos en planches légères et numérotées (12 par planche). |
| `plus_de_cartoon/tour.gd` | Le tour en photos : la carte telle qu'on la voit, et ses fenêtres |
| `pointeurs_fer.py` | Sculpte et éclaire les pointeurs de la souris de la carte d'essai (assets/interface/signes/). |
| `porte_mcp/lancer.sh` | Démarre le serveur MCP du jeu ; prépare d'abord son environnement Python s'il manque. |
| `porte_mcp/passage.py` | Ce qui relie le serveur MCP au jeu : trois fichiers du dossier messages/. |
| `porte_mcp/serveur.py` | Serveur MCP du jeu : chaque action annoncée par la partie ouverte devient un outil. |
| `porte_mcp/test_bout_en_bout.py` | Du client MCP au vrai jeu, sans fenêtre : ramener des objets trop forts. |
| `porte_mcp/test_serveur.py` | Vérifie le serveur MCP avec un faux jeu, par le vrai protocole (stdio) : <venv>/bin/python outils/porte_mcp/test_serveur.py |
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
| `quetes_c2/photos.gd` | Les sept choses de la route des quêtes 7 à 9, dans la vraie carte d'essai : une photo chacune, en planche |
| `reglages.py` | Les réglages du poste pour les outils en Python : lire("MON_JEU_CACHE"). |
| `reglages.sh` | Lu par les outils en bash : les réglages du poste, sinon leurs valeurs habituelles (reglages.exemple). |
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
| `squelettes/champ.py` | outils de forme. |
| `squelettes/corps.py` | corps.py [finesse en mm] [variante] : un vieux mort-vivant à partir d'un vrai squelette (BodyParts3D, CC-BY 4.0) : les os, des tendons secs là où étaient les muscles, une peau tendue et déchirée par-dessus, le tout fondu en un seul maillage. |
| `squelettes/exporter.py` | exporter.py role... |
| `squelettes/gestes_kk.py` | relève les gestes du jeu : rotation de chaque os depuis la pose T, et déplacement des hanches |
| `squelettes/hache_en_main.py` | hache_en_main.py allegee.glb sortie.glb longueur prise : une hache prête pour la main d'un draugr (« arme_en_main », pnjs.json) : manche debout, tranchant vers +X, prise à l'origine |
| `squelettes/habiller.py` | habiller.py variante [triangles] : du maillage fin au corps du jeu : allège, relie aux os, déplie, peint (os taché et fissuré, peau et tendons bruns), met en pose T, range dans brouillons/corps-<v>.blend |
| `squelettes/lire_os.py` | la liste des os et des muscles pris dans BodyParts3D, et leur lecture (points et triangles, en millimètres) |
| `squelettes/loin.py` | loin.py modele.glb… : ajoute à un ennemi fini sa version simple, le maillage « Loin » : mêmes os, une seule matière. |
| `squelettes/monter.py` | outils communs. |
| `squelettes/photo_jeu.gd` | Squelettes et draugrs réalistes, dans la vraie carte d'essai : photos (jour, nuit, de près, à 20 m) et images par seconde avec vingt à l'écran, nouveaux corps puis anciens. |
| `squelettes/prendre.py` | Prend les douze modèles de départ (CC-BY 4.0, auteurs dans assets/creatures/squelettes/License.txt) dans Objaverse, où des copies sont publiées par l'Allen Institute for AI : python3 -I outils/squelettes/prendre.py <atelier> |
| `squelettes/prendre_os.py` | Prend les os et les muscles de `os_bp3d.txt` dans l'archive publique de BodyParts3D (© The Database Center for Life Science, CC-BY 4.0), sans la télécharger en entier : |
| `squelettes/roles.py` | roles.py role... |
| `squelettes/verif.py` | verif.py modele clip:image[:tete] ... |
| `suivi_chemins.gd` | Observe un ennemi qui court vers son but, image par image |
| `taille_de_pierre.py` | ce que partagent les décors taillés pierre par pierre. |
| `terrain_lib.gd` | Chargement : `const TerrainLib = preload("res://outils/terrain_lib.gd")` (pas de class_name : ce projet n'a pas de cache de classes globales en mode --script headless, le preload explicite est plus fiable). |
| `terrain_modifs.gd` | Coeur de calcul du pipeline : applique les modifications declarees en donnees (terrain_modifications.json) a une grille de base (la source de verite). |
| `test_lire_partie.py` | Vérifie outils/lire_partie.py sur une petite partie inventée : python3 outils/test_lire_partie.py |
| `textures_carte.py` | Dessine à l'encre les petites images de la carte en parchemin (assets/carte/parchemin/). |
| `textures_fer.py` | Dessine les textures du thème « Fer et parchemin » (assets/interface/themes/fer/). |
| `tracer_circuit_boss.gd` | Calcule la ronde du dragon autour du lac |
| `ver/exporter.py` | Range les images et les modèles dans le jeu. |
| `ver/fabriquer.py` | Les modèles du Ver et des ruines, calculés : tête, anneau, petite tête, colonnes, côtes. |
| `ver/matieres.py` | Les matières du Ver, calculées et sans couture : écailles, chair, os. |
| `ver/rochers.py` | Les trois rochers de Poly Haven, allégés, dans un .glb chacun (bpy). |
| `verif_chargement_scene.gd` | Verifie que la scene principale se charge et s'instancie sans erreur. |
| `verifier.sh` | la seule commande a lancer pour savoir si le projet est en bon etat. |
| `verifier_monde.gd` | contrôle permanent des invariants géométriques du monde |
| `verifier_terrain.gd` | Outil "source de verite" -- verification. |
| `version_testeur/essayer.sh` | Sur le serveur, un jeu à la fois : « complet », ou le nom d'un chapitre pas encore prêt. |
| `version_testeur/faire.sh` | Fabrique la version à donner à un testeur : un dossier compressé, sans installation. |
| `version_testeur/regler.sh` | Sur le serveur : un chapitre avec plusieurs héros, pour choisir sa difficulté. |
| `vignettes_montreur.gd` | Les petites images de la fenêtre du montreur |
