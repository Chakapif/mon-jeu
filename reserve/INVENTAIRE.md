# Réserve : Modèles, décors et effets

Rassemblé le 2 janvier 2027 depuis des branches jamais fusionnées, pour en avoir moins. Ce n'est pas à fusionner tel quel : on y prend ce qui sert. Base : `main` ad159e1fe.

## talents-vingt-points
- **Quoi** : vraies esquilles d'os quand une plaie se rouvre.
- **D'où** : `chantier-talents-vingt-points`, commit cf3cfac036f6a9b09d04fbbc1a388943bfefb613.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/esquilles_os.gd`.
- **Changements** : `reserve/changements/talents-vingt-points.patch` (1036 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## essai-marteau-en-main
- **Quoi** : les deux mains restent sur le manche des armes à deux mains en courant.
- **D'où** : `essai-marteau-en-main`, commit 3776f2be0efb4667ef8516a65c6f9f100a4ab15a.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/essai-marteau-en-main.patch` (1588 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## trois-lieux-du-nord
- **Quoi** : trois lieux finis pour le Nord : caverne au lac, canyon de lave, col enneigé, avec 27 rochers de Poly Haven.
- **D'où** : `chantier-trois-lieux-du-nord`, commit 064928a747f6a6bd96656459c2e7b45b6fd25602.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/mondes_modeles/caverne_au_lac.glb`, `assets/mondes_modeles/chute_d_eau.gdshader`, `assets/mondes_modeles/coulee_de_lave.gdshader`, `assets/mondes_modeles/eau_de_grotte.gdshader`, `assets/mondes_modeles/poudre_de_neige.gdshader`, `assets/mondes_modeles/roche_scan.gdshader`, `assets/mondes_modeles/roches/colonne.glb`, `assets/mondes_modeles/roches/falaise_blocs.glb`, `assets/mondes_modeles/roches/falaise_fracturee.glb`, `assets/mondes_modeles/roches/falaise_grise.glb`, `assets/mondes_modeles/roches/falaise_grise_couleur.webp`, `assets/mondes_modeles/roches/falaise_grise_relief.webp`, `assets/mondes_modeles/roches/grotte_ecailles.tres`, `assets/mondes_modeles/roches/grotte_flanc.tres` et 46 autres.
- **Changements** : `reserve/changements/trois-lieux-du-nord.patch` (33 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `roches/falaise_fracturee.glb`, `roches/falaise_blocs.glb` | les mêmes scans que `falaise_fracturee.glb` et `falaise_blocs.glb`, avec leur forme simple dedans (`Forme-colonly`) ; leurs images sont celles du défilé
  - `roches/falaise_grise*` | https://polyhaven.com/a/coastal_cliff_02 (Poly Haven, CC0), allégée
  - `roches/paroi_strates*` | https://polyhaven.com/a/rock_face_02 (Poly Haven, CC0), allégée
  - `roches/rochers_1*`, `roches/rochers_2*` | https://polyhaven.com/a/rock_moss_set_01 et https://polyhaven.com/a/rock_moss_set_02 (Poly Haven, CC0), allégés
  - `roches/tronc_mort*` | https://polyhaven.com/a/dead_tree_trunk_02 (Poly Haven, CC0), allégé
  - `roches/lave_couleur.webp`, `lave_relief.webp`, `lave_hauteur.webp` | « Lava001 », https://ambientcg.com/a/Lava001 (Lennart Demes, ambientCG, CC0), réduites
  - `roches/paroi_ecailles*` | https://polyhaven.com/a/mountainside (Poly Haven, CC0), allégée
  - `roches/stalactites.glb`, `stalagmites.glb`, `colonne.glb` | faits ici, sans modèle extérieur (brouillons de `chantier-paysages-nord-brouillons`)
  - `caverne_au_lac.glb`, `roches/grotte_*.tres`, `eau_de_grotte.gdshader`, `chute_d_eau.gdshader` | faits ici (`outils/mondes/caverne_au_lac.py`) : le sol, la voûte et le flanc de la caverne ; l'eau noire du lac, la cascade

## paysages-nord-brouillons
- **Quoi** : les maquettes d'où viennent ces trois lieux, et leurs outils Blender.
- **D'où** : `chantier-paysages-nord-brouillons`, commit d7cbcfdc5a95de96fdc9b77271cb3a369bd8b941.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `banque/brouillons/paysages-nord/.gitignore`, `banque/brouillons/paysages-nord/README.md`, `banque/brouillons/paysages-nord/SOURCES.md`, `banque/brouillons/paysages-nord/caverne/assets/mondes_modeles/caverne_nord.tres`, `banque/brouillons/paysages-nord/caverne/scenes/mondes/caverne_nord.tscn`, `banque/brouillons/paysages-nord/essai-a-sec.sh`, `banque/brouillons/paysages-nord/essai-caverne.gd`, `banque/brouillons/paysages-nord/essai-caverne.sh`, `banque/brouillons/paysages-nord/essai-grotte.gd`, `banque/brouillons/paysages-nord/essai-grotte.sh`, `banque/brouillons/paysages-nord/essai-horizon.gd`, `banque/brouillons/paysages-nord/essai-horizon.sh`, `banque/brouillons/paysages-nord/essai-lieux.gd`, `banque/brouillons/paysages-nord/essai-lieux.sh` et 36 autres.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `lieux/…/roches/falaise_blocs.glb` | https://polyhaven.com/a/namaqualand_cliff_01 | Poly Haven | CC0
  - `lieux/…/roches/falaise_fracturee.glb` | https://polyhaven.com/a/namaqualand_cliff_02 | Poly Haven | CC0
  - `lieux/…/roches/falaise_grise.glb` | https://polyhaven.com/a/coastal_cliff_02 | Poly Haven | CC0
  - `lieux/…/roches/paroi_strates.glb` | https://polyhaven.com/a/rock_face_02 | Poly Haven | CC0
  - `lieux/…/roches/rochers_1.glb` | https://polyhaven.com/a/rock_moss_set_01 | Poly Haven | CC0
  - `lieux/…/roches/rochers_2.glb` | https://polyhaven.com/a/rock_moss_set_02 | Poly Haven | CC0
  - `lieux/…/roches/tronc_mort.glb` | https://polyhaven.com/a/dead_tree_trunk_02 | Poly Haven | CC0
  - `grotte/…/roches/paroi_ecailles.glb` | https://polyhaven.com/a/mountainside | Poly Haven | CC0
  - `grotte/…/roches/stalactites.glb`, `stalagmites.glb`, `colonne.glb` | faits ici par `outils-copies/concretions.py`, aucun modèle extérieur | le projet | CC0

## gnipa
- **Quoi** : monde de glace : réglages et terrain propres au monde.
- **D'où** : `chantier-gnipa`, commit 19381ee6db64c72c473aa9e71ac67d5372932c20.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/mondes/gnipa/SOURCES.md`, `assets/mondes/gnipa/ambiance.tres`, `scripts/mondes/terrain_du_monde.gd`, `scripts/mondes/terrain_glace.gdshader`.
- **Changements** : `reserve/changements/gnipa.patch` (1245 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## paysage-ouest
- **Quoi** : paysage du sud et de l'ouest : ferme brûlée, puits, convoi, vieux mur, bosquets.
- **D'où** : `chantier-paysage-ouest`, commit 4e5367229ad833a4a75ff5e464cb48abd8ab5b91.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/bris/bois_brule.tres`, `assets/bris/ferme_brulee.glb`, `assets/bris/puits.glb`, `scripts/bdd/data/paysage_ouest.json`, `scripts/bdd/data/paysage_sud.json`.
- **Changements** : `reserve/changements/paysage-ouest.patch` (513 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `lance`, `lance_brisee`, `cloture`, `cloture_brisee`, `charrette_brisee`, `gibet`, `palissade`, `ferme_brulee`, `puits` | faits par `outils/bris/fabriquer.py`, avec le bois, la pierre et l'acier de `assets/chateau_nord/` | le projet, CC0

## poseur-village
- **Quoi** : quête 3 : vaisselle, pains et tabouret réalistes à la place des boîtes.
- **D'où** : `chantier-poseur-village`, commit 33f9153af899e948c9d14652b923c39ecc088ddf.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/village_vide/SOURCES.md`, `assets/village_vide/assiette.glb`, `assets/village_vide/bougeoir.glb`, `assets/village_vide/ecuelle.glb`, `assets/village_vide/miche.glb`, `assets/village_vide/pain.glb`, `assets/village_vide/tabouret.glb`, `outils/poseur/photos_village.gd`, `outils/poseur/village_q3.py`, `scripts/test_poseur_village.gd`.
- **Changements** : `reserve/changements/poseur-village.patch` (194 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `tabouret.glb` | « Wooden Stool 01 », https://polyhaven.com/a/wooden_stool_01 | Kuutti Siitonen (Poly Haven) | CC0 | allégé de 10 946 à 1 800 triangles
  - `assiette.glb` | « Carved Wooden Plate », https://polyhaven.com/a/carved_wooden_plate | Jan Martens (Poly Haven) | CC0 | allégée à 500 triangles, images en 512
  - `ecuelle.glb` | « Wooden Bowl 02 », https://polyhaven.com/a/wooden_bowl_02 | Kuutti Siitonen (Poly Haven) | CC0 | allégée à 600 triangles, images en 512 ; sert de gobelet
  - `pain.glb` | « 3D Bread 006 », https://ambientcg.com/a/3DBread006 | Lennart Demes (ambientCG) | CC0 | converti, images en 512
  - `miche.glb` | « 3D Bread 003 », https://ambientcg.com/a/3DBread003 | Lennart Demes (ambientCG) | CC0 | converti, images en 512
  - `bougeoir.glb` | « Wooden Candlestick », https://polyhaven.com/a/wooden_candlestick | Josh Dean (Poly Haven) | CC0 | allégé de 212 992 à 1 500 triangles, images en 512
- **Origine** : la table et la porte de The Dark Mod (licence SA) ne sont pas reprises.
- **Pas repris** : `assets/village_vide/LICENCE_THE_DARK_MOD.txt`, `assets/village_vide/porte.glb`, `assets/village_vide/table.glb`.

## plus-de-cartoon-11
- **Quoi** : quête 3 : autre vaisselle de Poly Haven (assiette, bol, bougeoir, gobelet, tabouret).
- **D'où** : `chantier-plus-de-cartoon-11`, commit 6e75b4a1fe15fd75fd0f89faeb386b75d6d1b6dd.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/objets/village_assiette.glb`, `assets/objets/village_bol.glb`, `assets/objets/village_bougeoir.glb`, `assets/objets/village_gobelet.glb`, `assets/objets/village_tabouret.glb`, `outils/plus_de_cartoon/prendre_polyhaven.py`, `scripts/bdd/data/essai/histoire/objets_du_village.json`.
- **Changements** : `reserve/changements/plus-de-cartoon-11.patch` (142 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - - **Le village vide** (quête 3), tous de Poly Haven, CC0 (licence et auteurs lus sur leurs pages et sur api.polyhaven.com le 31 décembre 2026) : `village_tabouret.glb`, « Wooden Stool 01 » de Kuutti Siitonen (https://polyhaven.com/a/wooden_stool_01) ; `village_assiette.glb`, « Carved Wooden Plate » de Jan Martens (https://polyhaven.com/a/carved_wooden_plate) ; `village_gobelet.glb`, un des « Brass Goblets » de Tina (https://polyhaven.com/a/brass_goblets) ; `village_bol.glb`, « Wooden Bowl 02 » de Kuutti Siitonen (https://polyhaven.com/a/wooden_bowl_02) ; `village_bougeoir.glb`, « Wooden Candlestick » de Josh Dean (https://polyhaven.com/a/wooden_candlestick), allégé à 4000 triangles. Images réduites à 512 pixels par `outils/plus_de_cartoon/prendre_polyhaven.py`.

## train-d27
- **Quoi** : scierie et carcasse de bateau pour la côte.
- **D'où** : `chantier-train-d27`, commit cf9af42a8acbaebd6be1a1a7faf8d9971f6e3823.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/lieux/cote/License.txt`, `assets/lieux/cote/carcasse.glb`, `assets/lieux/scierie/SOURCES.md`, `assets/lieux/scierie/scierie.glb`, `outils/poseur/scierie.py`, `outils/poseur_cote/carcasse.py`, `scenes/lieux/scierie.tscn`, `scripts/bdd/data/lieux_vivants/scierie.json`, `scripts/lieux/scierie.gd`, `scripts/test_cote_modeles.gd`, `scripts/test_lieu_scierie.gd`.
- **Changements** : `reserve/changements/train-d27.patch` (125 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `lieux/cote/carcasse.glb` — « Shipwreck » (https://sketchfab.com/3d-models/shipwreck-1bedc7892b9e4666b89c0d25cf2a6d1e), allégée, sans le sable du scan, taches claires teintées rouille. Détail dans `lieux/cote/License.txt` | bckface | CC-BY 4.0 | citer l'auteur, le titre, la page, la licence et les modifications, aussi dans le jeu distribué
  - `lieux/scierie/scierie.glb` — « Sawmill in Trenta, Slovenia » (https://sketchfab.com/3d-models/sawmill-in-trenta-slovenia-6c28f95f49d1480f923acb60ea18fc30), allégée, image réduite | fotogram | CC-BY 4.0 | citer auteur, titre, page, licence et modifications
  - carcasse.glb — la carcasse dans le sable, au pied du phare :
  - `scierie.glb` : « Sawmill in Trenta, Slovenia », par fotogram (https://sketchfab.com/fotogram),
  - de 8192 à 2048 (WebP), matière qui prend la lumière. Outil : `outils/poseur/scierie.py`.

## poseur-4-scierie-3
- **Quoi** : scierie : version de loin, mesures.
- **D'où** : `chantier-poseur-4-scierie-3`, commit 7172a19662d58e69fdaa7eb7defdf1c979bd2e27.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-poseur-4-scierie-3/assets/lieux/scierie/SOURCES.md`, `assets/lieux/scierie/scierie_loin.glb`, `outils/lieux/comptes_scierie.gd`, `outils/poseur/loin.py`, `reserve/autres-versions/chantier-poseur-4-scierie-3/scripts/bdd/data/lieux_vivants/scierie.json`, `reserve/autres-versions/chantier-poseur-4-scierie-3/scripts/lieux/scierie.gd`, `reserve/autres-versions/chantier-poseur-4-scierie-3/scripts/test_lieu_scierie.gd`.
- **Changements** : `reserve/changements/poseur-4-scierie-3.patch` (58 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `lieux/scierie/scierie.glb` — « Sawmill in Trenta, Slovenia » (https://sketchfab.com/3d-models/sawmill-in-trenta-slovenia-6c28f95f49d1480f923acb60ea18fc30), allégée, image réduite, et sa version de loin (`scierie_loin.glb`) | fotogram | CC-BY 4.0 | citer auteur, titre, page, licence et modifications
  - `scierie.glb` : « Sawmill in Trenta, Slovenia », par fotogram (https://sketchfab.com/fotogram),
  - de 8192 à 2048 (WebP), matière qui prend la lumière. Outil : `outils/poseur/scierie.py`.
  - `scierie_loin.glb` : sa version de loin, tirée de `scierie.glb` (même auteur, même licence) : allégée à

## poseur-2-carcasse-2
- **Quoi** : carcasse de bateau au pied du phare : pose et outil.
- **D'où** : `chantier-poseur-2-carcasse-2`, commit f3eafdeb8c115ad57fd0028aca396f51cc3dd8f6.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/poseur-2-carcasse-2.patch` (71 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## poseur-5-chevaliers-2
- **Quoi** : Aeldric, chevalier en armure, garde la porte.
- **D'où** : `chantier-poseur-5-chevaliers-2`, commit fe085afe62a6625d31ff412d8205dc983ffe5c4f.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/chevaliers-armure/License.txt`, `assets/creatures/chevaliers-armure/aeldric.glb`, `outils/chevaliers/fiches/aeldric.json`, `scenes/chevaliers_armure/aeldric.tscn`, `scenes/chevaliers_armure/chevalier_maudit.tscn`, `scenes/chevaliers_armure/gardes_de_la_porte.tscn`, `scripts/bdd/data/fiches_essais/gardes_de_la_porte.json`, `scripts/bdd/data/gardes_de_la_porte.json`, `scripts/chevaliers_armure/chevalier_en_armure.gd`, `scripts/chevaliers_armure/gardes_de_la_porte.gd`, `scripts/test_chevaliers_en_armure.gd`.
- **Changements** : `reserve/changements/poseur-5-chevaliers-2.patch` (182 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - 1. aeldric.glb : « AELDRIC // The Silver Oathblade », par Atahan3D.
  - https://sketchfab.com/3d-models/aeldric-the-silver-oathblade-9225975259e34b7eb19108e4ee9bef71
  - Crédit obligatoire, aussi dans le jeu distribué. Modèle modifié : allégé de 2 millions à 20 000 triangles, images réduites à 1024, morceaux réunis, os et gestes de KayKit (CC0) recopiés sur ses os, épée tenue par la main droite, morts posées au sol, version simple ajoutée pour le lointain (outils/chevaliers/chaine.py, fiche outils/chevaliers/fiches/aeldric.json).

## poseur-5-hollow
- **Quoi** : armure vide, pour les morts du vieux roi.
- **D'où** : `chantier-poseur-5-hollow`, commit 29b940e60f4fca5828ed65ab170e7546d5ba42c9.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/chevaliers-morts/License.txt`, `assets/creatures/chevaliers-morts/hollow.glb`, `outils/chevaliers/fiches/hollow.json`, `scripts/test_chevalier_creux.gd`.
- **Changements** : `reserve/changements/poseur-5-hollow.patch` (52 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - 1. hollow.glb : « Hollow Warrior – Cursed Empty Knight Armor », par Pigcraft, fait avec Tripo.
  - https://sketchfab.com/3d-models/hollow-warrior-cursed-empty-knight-armor-56328a8ca69f422bbc64fa9ec2906488
  - Crédit obligatoire, aussi dans le jeu distribué. Modèle modifié : allégé de 2 millions à 20 000 triangles, images réduites de 4096 à 1024, morceaux réunis, os et gestes de KayKit (CC0) recopiés sur ses os, épée tenue par la main gauche, morts posées au sol, version simple ajoutée pour le lointain (outils/chevaliers/chaine.py, fiche outils/chevaliers/fiches/hollow.json).

## poseur-4-ville-de-garm
- **Quoi** : arche sombre à l'échelle de la ville de Garm.
- **D'où** : `chantier-poseur-4-ville-de-garm`, commit faf95cdbb7a9f75def214b8d2cbaca9cd595f82d.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/lieux/ville_de_garm/SOURCES.md`, `assets/lieux/ville_de_garm/arche_sombre.glb`, `assets/lieux/ville_de_garm/arche_sombre_loin.glb`, `outils/poseur/preparer.py`, `scripts/test_ville_de_garm_pierres.gd`.
- **Changements** : `reserve/changements/poseur-4-ville-de-garm.patch` (12 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `lieux/ville_de_garm/arche_sombre.glb` et `_loin` — « Ancient arch » (https://sketchfab.com/3d-models/ancient-arch-499ca58b5f8f4d59bb0109e43e570a85), mise à l'échelle de la ville, images réduites | Marsy | CC-BY 4.0 | citer auteur, titre, page, licence et modifications
  - `arche_sombre.glb` | Ancient arch | Marsy (https://sketchfab.com/Olexandr.Dotsenko) | https://sketchfab.com/3d-models/ancient-arch-499ca58b5f8f4d59bb0109e43e570a85 | CC-BY 4.0 | 43,6 × 8,1 m, 26 m de haut ; passage de 16,3 m sur 20,5 m

## poseur-3-bucher
- **Quoi** : bûcher funéraire : un seul objet, qui s'allume et s'éteint.
- **D'où** : `chantier-poseur-3-bucher`, commit 0962f1cfeb93eaa295bfa5b7e9954b1c543148ae.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scenes/lieux/bucher_funeraire.tscn`, `scripts/bdd/data/bucher_funeraire.json`, `scripts/lieux/bucher_funeraire.gd`.

## poseur-4-etal-brule
- **Quoi** : matière de bois brûlé pour les étals.
- **D'où** : `chantier-poseur-4-etal-brule`, commit fe8066ce5abfcc84ac81aff3237982060be2b71c.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/poseur-4-etal-brule.patch` (146 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## poseur-4-pierre-galerie-2
- **Quoi** : trois pierres pour les murs du château, à choisir.
- **D'où** : `chantier-poseur-4-pierre-galerie-2`, commit 8fce5ca8f5c28c0d91974d3fbbfdc25fb7520a3e.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `banque/pierre_chateau/SOURCES.md`, `banque/pierre_chateau/ardoises.webp`, `banque/pierre_chateau/ardoises_relief.webp`, `banque/pierre_chateau/briques.webp`, `banque/pierre_chateau/briques_relief.webp`, `banque/pierre_chateau/moellons.webp`, `banque/pierre_chateau/moellons_relief.webp`, `banque/pierre_chateau/pierre_monde.gdshader`, `outils/lieux/photos_pierre_chateau.gd`.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `ardoises`, `ardoises_relief` | https://polyhaven.com/a/castle_wall_slates | Rob Tuytel (Poly Haven) | 2,5 × 2,5 m
  - `moellons`, `moellons_relief` | https://polyhaven.com/a/broken_wall | Rob Tuytel (Poly Haven) | 3 × 3 m
  - `briques`, `briques_relief` | https://ambientcg.com/view?id=Bricks089 | ambientCG | 2,2 × 1,1 m
