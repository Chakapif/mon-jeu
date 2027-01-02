# Réserve : Combats à reprendre (code compris)

Rassemblé le 2 janvier 2027 depuis des branches jamais fusionnées, pour en avoir moins. Ce n'est pas à fusionner tel quel : on y prend ce qui sert. Base : `main` ad159e1fe.

## boss-pont
- **Quoi** : le chevalier du pont : duel complet, essayé le 30 décembre ; le corps est à changer.
- **D'où** : `chantier-boss-pont`, commit b530690f9a5ca3c0548fde4b41dc76026ce4bbfb.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/duelliste/License.txt`, `assets/creatures/duelliste/duelliste_Image_0.jpg`, `assets/creatures/duelliste/duelliste_Image_1.jpg`, `assets/creatures/duelliste/duelliste_Image_2.jpg`, `assets/creatures/duelliste/duelliste_Image_3.jpg`, `assets/creatures/duelliste/duelliste_Image_4.jpg`, `assets/creatures/duelliste/duelliste_Image_5.jpg`, `assets/creatures/duelliste/duelliste_Image_6.jpg`, `assets/creatures/duelliste/duelliste_Image_7.jpg`, `assets/creatures/duelliste/duelliste_Image_8.jpg`, `assets/creatures/duelliste/gestes.res`, `assets/lieux/pont_pierre/brasero.glb`, `assets/lieux/pont_pierre/pont_pierre.glb`, `outils/pont_pierre.py` et 16 autres.
- **Changements** : `reserve/changements/boss-pont.patch` (207 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/duelliste` — « Paladin » (https://sketchfab.com/3d-models/paladin-4f1c320f2cec49dc9bf38c6aad2d8ea9), os renommés, taille et textures réduites, armure et cape assombries en jeu, gestes de KayKit (CC0) recopiés | DJMaesen (compte bumstrum) | CC-BY 4.0 | citer auteur, titre, page, licence et modifications, aussi dans le jeu distribué
  - gestes.res : gestes de KayKit Character Animations (CC0), recopies sur ce corps par
- **Origine** : le pont et le brasero sont faits par le projet (`outils/pont_pierre.py`).

## boss-vieille-bete
- **Quoi** : la vieille bête : éléphant géant qu'on escalade ; à montrer en plusieurs vues avant toute entrée.
- **D'où** : `chantier-boss-vieille-bete`, commit a2157ddaddae4bb3119230b5f303a598374f945a.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/elephant_afrique/License.txt`, `assets/creatures/elephant_afrique/elephant_afrique.glb`, `assets/creatures/elephant_afrique/elephant_afrique.tscn`, `assets/creatures/elephant_afrique/elephant_afrique_oeil.webp`, `assets/creatures/elephant_afrique/elephant_afrique_peau.webp`, `assets/creatures/elephant_afrique/elephant_afrique_relief.webp`, `assets/creatures/elephant_afrique/elephant_afrique_rugosite.webp`, `assets/creatures/elephant_afrique/oeil.tres`, `assets/creatures/elephant_afrique/peau.tres`, `outils/elephant/alleger_elephant.py`, `outils/rendu/photo_vieille_bete.gd`, `scenes/essais/vieille_bete.tscn`, `scripts/bdd/data/fiches_essais/vieille_bete.json`, `scripts/bdd/data/vieille_bete.json` et 6 autres.
- **Changements** : `reserve/changements/boss-vieille-bete.patch` (174 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/elephant_afrique` — « African Elephant Bull - Rigged & Animated » (https://sketchfab.com/3d-models/african-elephant-bull-rigged-animated-436483857ce84c77bd0f6c76fb3d4d2d, https://animalanimator.com, https://animalanimator.com/the-ultimate-african-elephant-for-animal-animators/) : allégé, à sa vraie taille, images réduites, une ombre simple ajoutée, noms raccourcis ; forme, peau et gestes tels quels (`outils/elephant/alleger_elephant.py`, détail dans `creatures/elephant_afrique/License.txt`) | Animal Animator | CC-BY 4.0 | citer l'auteur, le titre, la page, les deux liens, la licence et les modifications, aussi dans le jeu distribué
  - L'éléphant d'Afrique (elephant_afrique.glb et les images elephant_afrique_*.webp)

## siege-deux-temps-3
- **Quoi** : siège : la dernière charge à cheval derrière le roi.
- **D'où** : `chantier-siege-deux-temps-3`, commit a28e916af50fb3553843d93fb162fe3e9b2d56d2.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/grand_siege/cheval/SOURCES.md`, `scripts/bdd/data/mondes/grand_siege/derniere_charge.json`, `scripts/grand_siege/derniere_charge.gd`, `scripts/photo_derniere_charge.gd`, `scripts/test_derniere_charge.gd`.
- **Changements** : `reserve/changements/siege-deux-temps-3.patch` (53 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## mine-du-siege-2
- **Quoi** : siège : les porteurs de mine, la branche la plus propre.
- **D'où** : `chantier-mine-du-siege-2`, commit 843a2aaf967e0ea8548ce9ad1624dc08cd965cdf.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `outils/photo_mine_du_siege.gd`, `scripts/grand_siege/mine.gd`, `scripts/test_mine_du_siege.gd`.
- **Changements** : `reserve/changements/mine-du-siege-2.patch` (144 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## mine-du-siege-c39
- **Quoi** : siège : les porteurs de mine, reprise avec essai vert.
- **D'où** : `chantier-mine-du-siege-c39`, commit 9be3e852732f33d12c929f3450616e2fafc87d8c.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scenes/siege_deux_temps/mercenaire.tscn`, `scripts/bdd/data/fiches_essais/siege_deux_temps.json`, `scripts/bdd/data/siege_deux_temps.json`, `scripts/grand_siege/archer.gd`, `scripts/grand_siege/fleches.gd`, `scripts/grand_siege/flot.gd`, `scripts/grand_siege/pose_d_archer.gd`, `scripts/grand_siege/soldat_simple.gdshader`, `scripts/siege_deux_temps/LISEZMOI.md`, `scripts/siege_deux_temps/arrivee_gorge.gd`, `scripts/siege_deux_temps/compagnie.gd`, `scripts/siege_deux_temps/mercenaire.gd`, `scripts/siege_deux_temps/siege_deux_temps.gd`, `scripts/test_flot_du_siege.gd` et 6 autres.
- **Changements** : `reserve/changements/mine-du-siege-c39.patch` (1464 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## siege-renforts-2
- **Quoi** : siège : les deux temps, le flot, la mine et de vrais soldats réunis ; pas fini.
- **D'où** : `chantier-siege-renforts-2`, commit 46e73c3d18c59114b29fdd843c42c16ade510d5a.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `reserve/autres-versions/chantier-siege-renforts-2/scripts/grand_siege/archer.gd`, `reserve/autres-versions/chantier-siege-renforts-2/scripts/grand_siege/flot.gd`, `reserve/autres-versions/chantier-siege-renforts-2/scripts/grand_siege/soldat_simple.gdshader`, `reserve/autres-versions/chantier-siege-renforts-2/scripts/test_flot_du_siege.gd`, `scripts/test_herse_retient.gd`, `scripts/test_soldats_du_siege.gd`.
- **Changements** : `reserve/changements/siege-renforts-2.patch` (1777 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## siege-seigneur-2
- **Quoi** : siège : le seigneur des morts en trois moments ; des coups ne comptent plus, à corriger d'abord.
- **D'où** : `chantier-siege-seigneur-2`, commit aa65822d62885d4fe0ede4cdeb7c076c3c5f108e.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/grand_siege/seigneur.gd`, `scripts/test_seigneur_du_siege.gd`.
- **Changements** : `reserve/changements/siege-seigneur-2.patch` (76 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## train-d73
- **Quoi** : siège : la foule et les soldats qui blessent ; trop cher pour l'image.
- **D'où** : `chantier-train-d73`, commit d3d7376af8ea9d7cf363db5121f785c7ece2b0c7.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `outils/mesurer_bataille.gd`, `reserve/autres-versions/chantier-train-d73/scripts/grand_siege/archer.gd`, `reserve/autres-versions/chantier-train-d73/scripts/grand_siege/flot.gd`, `reserve/autres-versions/chantier-train-d73/scripts/grand_siege/soldat_simple.gdshader`, `reserve/autres-versions/chantier-train-d73/scripts/test_flot_du_siege.gd`, `reserve/autres-versions/chantier-train-d73/scripts/test_soldats_du_siege.gd`.
- **Changements** : `reserve/changements/train-d73.patch` (1646 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## siege-aube
- **Quoi** : siège : l'aube, le flot et la herse.
- **D'où** : `chantier-siege-aube`, commit e7925580eb053761f7a533928af5f88ef91ca99d.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-siege-aube/scripts/grand_siege/flot.gd`, `reserve/autres-versions/chantier-siege-aube/scripts/grand_siege/soldat_simple.gdshader`.
- **Changements** : `reserve/changements/siege-aube.patch` (1400 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## train-c46
- **Quoi** : siège en deux temps, réunion.
- **D'où** : `chantier-train-c46`, commit f4fc63e91d06946e12cd9296542128ddbab6c30c.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-train-c46/scripts/grand_siege/flot.gd`, `reserve/autres-versions/chantier-train-c46/scripts/grand_siege/soldat_simple.gdshader`, `reserve/autres-versions/chantier-train-c46/scripts/test_flot_du_siege.gd`.
- **Changements** : `reserve/changements/train-c46.patch` (1522 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## dragons-une-boucle-2
- **Quoi** : Vorndrak en vol en trois temps, et les runes de Cethiel qu'on lui renvoie.
- **D'où** : `chantier-dragons-une-boucle-2`, commit 8312082f971803ce73d2bbf458c3a77525dfe24b.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/dragons-une-boucle-2.patch` (4757 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Pas repris** : `scripts/bdd/data/duel_dragons.json (écarté au contrôle)`, `scripts/duel_dragons/moments_dragons.gd (écarté au contrôle)`.

## butin-4
- **Quoi** : butin et expérience sans hasard : la pierre d'expérience à ramasser.
- **D'où** : `chantier-butin-4`, commit eba63c8cb21ffa19f16546e693b0488e98672c8f.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/icones/objets/pierre_experience.svg`, `scenes/pierre_experience.tscn`, `scripts/bdd/data/fiches_essais/experience_sans_squelette.json`, `scripts/pierres_experience.gd`, `scripts/test_pierres_experience.gd`.
- **Changements** : `reserve/changements/butin-4.patch` (1086 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## sauron-ombres-7
- **Quoi** : combat final, cinquième duel : toujours un coup à parer après la bascule.
- **D'où** : `chantier-sauron-ombres-7`, commit 62b93c31d5889404f9f16097df25cb3a7e90ad87.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/sauron-ombres-7.patch` (208 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## butin-3
- **Quoi** : expérience donnée une seule fois par victoire, sans hasard.
- **D'où** : `chantier-butin-3`, commit 947ecaf1d690bf1b8b981d98cb7aec81a2607d97.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/butin-3.patch` (603 lignes). À relire et reposer à la main, pas à appliquer tel quel.

## cibles-des-ennemis-2
- **Quoi** : cibles des ennemis, avant la version ouverte en PR.
- **D'où** : `chantier-cibles-des-ennemis-2`, commit 9075b015ffecbbe8db139fbf3802214e30480f85.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-cibles-des-ennemis-2/outils/mesurer_cibles.gd`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/outils/trace_ennemis.gd`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/scripts/allie_d_essai.gd`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/scripts/allie_vise.gd`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/scripts/bdd/data/cibles_des_ennemis.json`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/scripts/cibles_des_ennemis.gd`, `reserve/autres-versions/chantier-cibles-des-ennemis-2/scripts/test_cibles_des_ennemis.gd`.
- **Changements** : `reserve/changements/cibles-des-ennemis-2.patch` (776 lignes). À relire et reposer à la main, pas à appliquer tel quel.
