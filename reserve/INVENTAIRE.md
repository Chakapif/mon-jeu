# Réserve : Vitesse et pannes

Rassemblé le 2 janvier 2027 depuis des branches jamais fusionnées, pour en avoir moins. Ce n'est pas à fusionner tel quel : on y prend ce qui sert. Base : `main` ad159e1fe.

## premieres-fois
- **Quoi** : préparer les matières avant leur première apparition (moins de saccades).
- **D'où** : `chantier-premieres-fois`, commit 538abb24ac334f71b28485e200d450862dd24661.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `outils/fluidite/relever_matieres.gd`, `scripts/bdd/data/matieres_a_preparer.json`, `scripts/matieres/ambiance_matiere.gd`, `scripts/matieres/fiche_matiere.gd`, `scripts/matieres/matieres_en_jeu.gd`, `scripts/matieres/preparation.gd`, `scripts/matieres/releve_des_matieres.gd`, `scripts/test_matieres_d_avance.gd`.
- **Changements** : `reserve/changements/premieres-fois.patch` (177 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## matieres-d-avance
- **Quoi** : même sujet : mesure et relance.
- **D'où** : `chantier-matieres-d-avance`, commit d9c80b50d844cbb8a6635a33c781732e9dda64ac.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-matieres-d-avance/outils/fluidite/relever_matieres.gd`, `reserve/autres-versions/chantier-matieres-d-avance/scripts/matieres/fiche_matiere.gd`, `reserve/autres-versions/chantier-matieres-d-avance/scripts/matieres/preparation.gd`, `scripts/mesure/mesure_fluidite.gd`, `scripts/mesure/relance.gd`, `scripts/test_longue_vue_sans_arret.gd`, `reserve/autres-versions/chantier-matieres-d-avance/scripts/test_matieres_d_avance.gd`, `scripts/test_mesure_fluidite.gd`.
- **Changements** : `reserve/changements/matieres-d-avance.patch` (321 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## fiches-vides
- **Quoi** : même sujet : réserve allégée ; pas dans main avant une épreuve sur un vrai PC.
- **D'où** : `chantier-fiches-vides`, commit 40f98ddafa2c907da6988f3b7acd514dda4b0a8a.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `outils/fluidite/relever_empreintes.gd`, `reserve/autres-versions/chantier-fiches-vides/outils/fluidite/relever_matieres.gd`, `scripts/bdd/data/matieres.json`, `scripts/matieres/epreuve.gd`, `reserve/autres-versions/chantier-fiches-vides/scripts/matieres/fiche_matiere.gd`, `reserve/autres-versions/chantier-fiches-vides/scripts/matieres/preparation.gd`, `scripts/matieres/reserve_allegee.gd`, `reserve/autres-versions/chantier-fiches-vides/scripts/mesure/mesure_fluidite.gd`, `scripts/test_fiches_vides.gd`, `reserve/autres-versions/chantier-fiches-vides/scripts/test_mesure_fluidite.gd`.
- **Changements** : `reserve/changements/fiches-vides.patch` (259 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## retour-du-siege
- **Quoi** : retour du siège plus court : programmes et lectures gardés.
- **D'où** : `chantier-retour-du-siege`, commit 660a9356745c77c976ee5477ed0e7d2668d79364.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `scripts/lectures_gardees.gd`, `scripts/matieres/programmes_gardes.gd`, `scripts/test_lectures_gardees.gd`, `scripts/test_programmes_gardes.gd`.
- **Changements** : `reserve/changements/retour-du-siege.patch` (109 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## mondes-sans-arret
- **Quoi** : arrivée chez Sauron sans arrêt : liste à préparer.
- **D'où** : `chantier-mondes-sans-arret`, commit b4a05d9679fe29b3c8b30347c113fae06c9a948d.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `outils/lister_chargement.gd`, `scripts/chargement_carte.gd`, `scripts/chargements/essai.json`.
- **Changements** : `reserve/changements/mondes-sans-arret.patch` (531 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## ouverture-qui-avance
- **Quoi** : ouverture : la barre avance, les premiers dessins par lots.
- **D'où** : `chantier-ouverture-qui-avance`, commit 523b235ff78e06a783e600e35cbdb391b256682f.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-ouverture-qui-avance/scripts/chargement_carte.gd`.
- **Changements** : `reserve/changements/ouverture-qui-avance.patch` (442 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## interface-legere-2
- **Quoi** : interface dessinée une fois puis gardée en image.
- **D'où** : `chantier-interface-legere-2`, commit 12d4f50bd0255a35b43e2ae9850a06ef6fa67326.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/interface_en_image.gd`, `scripts/test_interface_en_image.gd`.
- **Changements** : `reserve/changements/interface-legere-2.patch` (146 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## fluidite-heros
- **Quoi** : le héros ne recalcule plus ce qui ne sert pas.
- **D'où** : `chantier-fluidite-heros`, commit 67be5b1a367653183e01b19b28801551976e8506.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/test_heros_leger.gd`.
- **Changements** : `reserve/changements/fluidite-heros.patch` (76 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## ennemis-sans-se-chercher
- **Quoi** : les ennemis ne se cherchent plus un par un.
- **D'où** : `chantier-ennemis-sans-se-chercher`, commit 4f9ea95b1820cba35e825be28906e27b3356eb3a.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/test_ennemis_sans_se_chercher.gd`.
- **Changements** : `reserve/changements/ennemis-sans-se-chercher.patch` (117 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## decision-legere
- **Quoi** : au-dessus du lac, un corps ne cherche plus l'eau à chaque pas.
- **D'où** : `chantier-decision-legere`, commit 398297b00c22b3ead81ec9d06cc4f5f24b0ce5ee.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/decision-legere.patch` (37 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## rendu-herbe
- **Quoi** : sol et herbe de la lande allégés.
- **D'où** : `chantier-rendu-herbe`, commit 0c92f2207ce90c3d257864301b08a05c582b910d.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `outils/rendu/photo_legers.gd`, `scripts/bdd/data/fiches_essais/herbe_legere.json`, `scripts/bdd/data/fiches_essais/sol_leger.json`.
- **Changements** : `reserve/changements/rendu-herbe.patch` (268 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## rendu-herbe-calcul
- **Quoi** : herbe : ordre de dessin ; pas fini.
- **D'où** : `chantier-rendu-herbe-calcul`, commit 8be8254cbf31d1716303c44f8a39b4ea28f1cc00.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `outils/rendu/photo_herbe.gd`.
- **Changements** : `reserve/changements/rendu-herbe-calcul.patch` (94 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## rendu-sol
- **Quoi** : sol allégé ; pas fini.
- **D'où** : `chantier-rendu-sol`, commit 61d74287d2a2b26acd39a5f51a7c521ee5cd4df1.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `outils/rendu/photo_double.gd`, `outils/rendu/photo_sol.gd`.
- **Changements** : `reserve/changements/rendu-sol.patch` (109 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## rendu-porte-nord
- **Quoi** : mesure de la porte du nord ; rien de changé encore.
- **D'où** : `chantier-rendu-porte-nord`, commit 013460305b08982c767a00868cc075e2f34dbc9b.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `outils/rendu/mesure_porte_nord.gd`.

## decor-des-deux-cotes-2
- **Quoi** : le héros n'est plus écrasé ni pris dans le décor.
- **D'où** : `chantier-decor-des-deux-cotes-2`, commit d0204797db52d51f851fd549119318ab9d1244a8.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/jamais_ecrase.gd`, `scripts/test_jamais_ecrase.gd`.
- **Changements** : `reserve/changements/decor-des-deux-cotes-2.patch` (14 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## maillages-pleins
- **Quoi** : le décor arrête des deux côtés.
- **D'où** : `chantier-maillages-pleins`, commit 7056472180c3b194235728728bd847552a96db85.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-maillages-pleins/scripts/jamais_ecrase.gd`.
- **Changements** : `reserve/changements/maillages-pleins.patch` (14 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## petits-restes-arete-des-socles
- **Quoi** : un ennemi ne reste plus collé à l'arête d'un socle.
- **D'où** : `chantier-petits-restes-arete-des-socles`, commit 9b6bb59698d88f6e75d9b9dc9a9f5e189bea08ac.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `outils/mesure_poursuites_porte_ouest.gd`, `scripts/arete_cachee.gd`.
- **Changements** : `reserve/changements/petits-restes-arete-des-socles.patch` (141 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## essai-passe-chemin-7
- **Quoi** : même panne des arêtes, autre réunion.
- **D'où** : `essai-passe-chemin-7`, commit 2e65472eae33f5ab27423fa5f082c1d85bfe3bad.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/essai-passe-chemin-7/scripts/arete_cachee.gd`.
- **Changements** : `reserve/changements/essai-passe-chemin-7.patch` (103 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## longue-vue-sans-arret
- **Quoi** : longue-vue sans arrêt au premier usage.
- **D'où** : `chantier-longue-vue-sans-arret`, commit b48ad8af87493a98b0830d30639f95e8b7974aff.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/longue-vue-sans-arret.patch` (98 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## longue-vue-allumee
- **Quoi** : longue-vue : un seul chemin pour tous les gestes.
- **D'où** : `chantier-longue-vue-allumee`, commit cc27c874824f621c60d9030f4f2f52543fd40a1a.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/longue-vue-allumee.patch` (509 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## plateforme-lue-avant
- **Quoi** : combat final : la plateforme suivante lue pendant le duel.
- **D'où** : `chantier-plateforme-lue-avant`, commit 5e28e4be334c7056c0b9a7d890166e2397736757.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/test_plateforme_lue_avant.gd`.
- **Changements** : `reserve/changements/plateforme-lue-avant.patch` (67 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## lecture-d-avance-2
- **Quoi** : sons et effets du combat lus d'avance.
- **D'où** : `chantier-lecture-d-avance-2`, commit a0e9c363ee70f46976e365f3fd44e625a45f9030.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/chargements/combat.json`.
- **Changements** : `reserve/changements/lecture-d-avance-2.patch` (335 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## c-mort-sans-recharger
- **Quoi** : mourir sans recharger la carte (voir aussi #1948).
- **D'où** : `chantier-c-mort-sans-recharger`, commit 65cf021f30d54fe8504e719278af80af6e7cb530.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `reserve/autres-versions/chantier-c-mort-sans-recharger/scripts/histoire/relever_sur_place.gd`, `reserve/autres-versions/chantier-c-mort-sans-recharger/scripts/test_mort_sur_place.gd`.
- **Changements** : `reserve/changements/c-mort-sans-recharger.patch` (270 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## porte-de-l-eglise-coins
- **Quoi** : porte de l'église : ne plus rester pris sur un coin.
- **D'où** : `chantier-porte-de-l-eglise-coins`, commit 3a9a2ef28770b989f30a34aae605a0366cfb6d19.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/porte-de-l-eglise-coins.patch` (104 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## portes-est-ouest-2
- **Quoi** : essai des portes sur toute leur largeur.
- **D'où** : `chantier-portes-est-ouest-2`, commit 972f05362140823fc5bf6e159eca1ec5a8a68d32.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/portes-est-ouest-2.patch` (310 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## rythme-options
- **Quoi** : rythme des images dans les options.
- **D'où** : `chantier-rythme-options`, commit 1f02e66d13703aec86c6ff9066e4e8ae1cac013c.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/rythme-options.patch` (147 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## siege-brute-2
- **Quoi** : ceux qui frappent la herse restent devant la grille.
- **D'où** : `chantier-siege-brute-2`, commit 822dcae78f171751a82b66cbfca1fc806bf0949e.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/siege-brute-2.patch` (231 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## herbe-legere
- **Quoi** : moins de touffes d'herbe au loin.
- **D'où** : `chantier-herbe-legere`, commit 90228040142542513276b8780b39350274623b19.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-herbe-legere/scripts/bdd/data/fiches_essais/herbe_legere.json`.
- **Changements** : `reserve/changements/herbe-legere.patch` (214 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## c3-labyrinthe
- **Quoi** : quête 12 : les seuils du labyrinthe.
- **D'où** : `chantier-c3-labyrinthe`, commit 591ee5ec48ec8dbb8b3cedd59de25f9b06455bc1.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/histoire_acte2b/seuils.gd`.
- **Changements** : `reserve/changements/c3-labyrinthe.patch` (84 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## souris-capturee
- **Quoi** : la souris ne reste plus capturée.
- **D'où** : `chantier-souris-capturee`, commit 94c45f8277f4139bf96419b7261245923a6d3d17.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/test_souris.gd`.
- **Changements** : `reserve/changements/souris-capturee.patch` (75 lignes). À relire et reposer à la main, pas à appliquer tel quel.
