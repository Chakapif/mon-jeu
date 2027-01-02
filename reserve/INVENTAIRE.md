# Réserve : Idées pour la bêta

Rassemblé le 2 janvier 2027 depuis des branches jamais fusionnées, pour en avoir moins. Ce n'est pas à fusionner tel quel : on y prend ce qui sert. Base : `main` ad159e1fe.

## prospecteur-2
- **Quoi** : métier de prospecteur et de graveur : ouvrir un filon de cristal, graver une rune sur un geste du héros.
- **D'où** : `chantier-prospecteur-2`, commit 599a4205fb7d45246f6f71f39bca7f2e1fec8a0f.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `assets/icones/objets/cristal.svg`, `assets/metiers/ciseau.glb`, `assets/metiers/filon.glb`, `assets/metiers/pierre_a_graver.glb`, `assets/metiers/pioche_fer.glb`, `scripts/bdd/data/fiches_essais/metiers_cristal.json`.
- **Changements** : `reserve/changements/prospecteur-2.patch` (486 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-prospecteur-2`.
- **Étapes du travail** : Filons : posés sur un sol plat et libre, et la lueur ne reste jamais derrière le héros (écrit, pas encore testé) ; Métiers : ouvrir un filon de cristal, graver une rune sur un geste du héros (écrit, pas encore testé) ; Idées : le lien des métiers va vers la nouvelle PR ; Catalogue : refait à la fusion ; Forge : une vraie enclume de fer sur son billot, et un foyer de pierre ; Idées : les deux premiers métiers sont en essai ; Métiers : le geste du héros se voit, il s'approche, et le marteau fait des étincelles ; Forgeron : fichiers d'import du marteau ; Forgeron : un vrai marteau en main (Poly Haven, CC0), et les documents de l'essai ; Métiers : fichiers d'import, et le dépeçage dans le test des traces ; Métiers : test, fiche d'essai et documents ; Forgeron : retremper à l'enclume une pièce qu'on porte.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `metiers/filon.glb`, `pierre_a_graver.glb`, `pioche_fer.glb`, `ciseau.glb` — « Boulder 01 », « Pick Axe », « Chisel », refaits ou habillés (voir `metiers/SOURCES.md`) | Rico Cilliers, Poly Haven ; The Base Mesh | CC0 | aucune
  - `filon.glb` : la roche, `pierre_a_graver.glb` | [Boulder 01](https://polyhaven.com/a/boulder_01), refait en une seule peau légère, moins roux ; la pierre à graver est dressée, taillée, gravée par nous, et porte `assets/matieres/roche.webp` | Rico Cilliers, Poly Haven | CC0 1.0
  - `filon.glb` : les cristaux | faits par nous | — | celle du jeu
  - `pioche_fer.glb` | [Pick Axe](https://www.thebasemesh.com/asset/pick-axe), habillée du fer et du bois de l'enclume | The Base Mesh | CC0 1.0
  - `ciseau.glb` | [Chisel](https://www.thebasemesh.com/asset/chisel), habillé de même | The Base Mesh | CC0 1.0

## metiers
- **Quoi** : forgeron, équarrisseur : gestes et fenêtres des métiers, première version.
- **D'où** : `chantier-metiers`, commit 4e0d0430027cdcf67ab46cff49abb0b8f5347b5f.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/metiers.patch` (227 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-metiers`.
- **Étapes du travail** : Forgeron : un vrai marteau en main (Poly Haven, CC0), et les documents de l'essai ; Métiers : fichiers d'import, et le dépeçage dans le test des traces ; Métiers : test, fiche d'essai et documents ; Forgeron : retremper à l'enclume une pièce qu'on porte ; Équarrisseur : dépecer un corps, la dernière frappe décide de la matière ; Métiers : les matières, leurs icônes et tous les réglages.

## classes-2
- **Quoi** : le Sicaire : une façon de jouer par les ombres et les coupures.
- **D'où** : `chantier-classes-2`, commit d344481c3c5386b6e66d414fe2ca7e4d4ea107e2.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/icones/classes/sicaire.svg`, `scripts/bdd/data/classes_jouables.json`, `scripts/bdd/data/fiches_essais/classes_jouables.json`.
- **Changements** : `reserve/changements/classes-2.patch` (199 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-classes-2`.
- **Étapes du travail** : Sicaire : la barre de souffle prend sa couleur dans chaque style d'interface, même changé en jeu ; Sicaire : la volte est une esquive pour les combats dynamiques ; documents laissés comme sur main ; Sicaire : entailles et gouttes plus grandes, voile sombre ; l'outil « attaque 1 en zone » ne vaut pas pour une classe ; Une volte peut éviter un coup de justesse, comme le dash ; Sicaire : souffle à 11 par seconde en combat et dos à × 1,6, après mesure ; Sicaire : gouttes montrées dès l'ouverture de la carte, nom réservé corrigé, test ajusté ; Document de la carte d'essai : le Sicaire ; Fiche d'essai du Sicaire : suivi dans l'issue #530 ; Sicaire : du sang seulement sur les vivants, de la poussière sur les autres ; Première classe au choix sur la carte d'essai : le Sicaire (à l'essai).

## talents-sicaire
- **Quoi** : le Sicaire dans l'arbre des talents.
- **D'où** : `chantier-talents-sicaire`, commit c4ab8b7ecb280f9ab20aa2dcfe8e8ba39f0ec3bd.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/talents-sicaire.patch` (277 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-talents-sicaire`.
- **Étapes du travail** : Tests du Sicaire et des onglets : photos à part, et rien ne s accumule en ouvrant la fenêtre ; Test des onglets : reprendre un point sans maître d armes ; Sicaire : la mana rendue est une part de la barre, comme pour la mise à mort ; Test du Sicaire : un talent de trop dans la liste ; Documents : la branche du Sicaire ; Tests de la branche du Sicaire ; photos des onglets dessinées seulement au besoin ; Talents : la branche du Sicaire, des plaies et le dos de l ennemi ; Talents : un onglet par branche, et « Mon héros » qui réunit tout ce qui est pris ; Test de l arbre : la règle voulue est remise après chaque relecture des données ; Tests des talents : joués avec l ancienne règle, puis avec toutes les branches ; Document de la carte d essai refait ; Tests des talents : les deux anciens gardent la règle d avant, le nouveau part d un arbre vide.

## talents-vrais-choix
- **Quoi** : talents : de vrais choix pour la magie et le Sicaire.
- **D'où** : `chantier-talents-vrais-choix`, commit 51c8e14948ffb04595dc56726ee133c2e16c3cf9.
- **Essayé** : non, son auteur le dit.
- **Changements** : `reserve/changements/talents-vrais-choix.patch` (672 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-talents-vrais-choix`.
- **Étapes du travail** : Talents : la magie et le Sicaire, avec Mille coupures (en cours) ; Talents : fenêtre, tests et documents du nouvel arbre (en cours) ; Test de l épée : ses outils ; Talents : l épée et la branche commune (en cours) ; Test de l arc : le bon nom des contrôles ; Talents : vingt points, chacun un choix ; la branche de l arc (en cours).

## talents-6
- **Quoi** : talents à douze points, et talents appris ailleurs.
- **D'où** : `chantier-talents-6`, commit cb422ff1acc8ec19310a5da646063dbc6febc610.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/talents-6.patch` (292 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-talents-6`.
- **Étapes du travail** : Essais adaptés aux douze points : soin à part, barre à garder, Tisseombre à deux points ; Talents : une partie neuve ne montre plus, grisés, les sorts d'une classe qu'elle n'a jamais eus ; Essai : la barre d'une partie neuve ne montre aucun sort à reprendre ; L'objectif dit « niveau 5 », pas « 5.0 » ; les essais de l'arbre partent sans aucun sort su ; Quête 16 : Maëlle dit avant le portail noir qu'il faut savoir parer et esquiver, une fois, partie rouverte comprise ; la fenêtre des talents dit que replacer est gratuit ; essais adaptés, relevé des deux autres cartes ; Inventaire : au niveau 1, l'attaque automatique seule ; Essais et documents à jour : douze points, aucun sort au départ ; les essais de combat donnent ses sorts au héros sans point ; Talents : une case vide dit quand et où un sort s'apprend, le premier point s'annonce, un coup doré non paré dit où la parade s'apprend ; une partie d'avant lit la nouvelle règle ; une torche part sans la parade ; l'étape « point » de la quête 2 attend le premier point ; Talents : rien n'est su au niveau 1, douze points, un tous les 5 niveaux, trois points avant un coup ultime ; premiers pas et fiches d'essai à jour (carte d'essai, choix provisoire) ; test_talents_ailleurs : ce que sait un héros sur la carte de jeu et Jeanzantest, pour prouver que l'arbre n'y change rien.
- **Pas repris** : `scripts/parties_d_essai/talents_ailleurs.json`.

## themes
- **Quoi** : habillages de l'interface au choix : pierre, sobre, et leur fabrique.
- **D'où** : `chantier-themes`, commit 2cd5c4bf4c0d442a6355659334f47d4b99bf0b45.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/README_themes.md`, `scripts/bdd/data/themes.json`, `themes/bois.tres`, `themes/pierre.tres`, `themes/sobre.tres`.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-themes`.
- **Étapes du travail** : interface: regenere les trois themes (info-bulles foncees, barres de defilement, reputation) ; interface: les themes habillent le sac, la boutique, la reputation et le cadre de cible ; test: les styles de hud.tscn ne masquent pas les themes ; tests et notes des themes d'interface ; interface: trois themes d'habillage et bouton sous la minimap pour en changer.

## tornades-colonnes
- **Quoi** : Vorndrak : des tornades en colonne qui portent le héros, et des souffles chauds.
- **D'où** : `chantier-tornades-colonnes`, commit f2111c7bfae7282324ad8427915cf763961a3b7b.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `scripts/bdd/data/tornades.json`.
- **Changements** : `reserve/changements/tornades-colonnes.patch` (77 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-tornades-colonnes`.
- **Étapes du travail** : Tornades en colonne : pas fini : photos avant et après à lire et à faire juger, duel de l'histoire à rejouer ; Photos des tornades en vol : rien n'est dessiné entre deux vues ; Photos des tornades en vol : un type à donner ; Tornades : une colonne pleine et sombre qui tourne, du sol jusqu'en haut, vue de loin le jour comme la nuit ; Photos des tornades vues du héros en vol, de jour et de nuit, et leur coût ; test_duel_dragons : un nom de variable déjà pris ; Inventaire : Vorndrak avec les tornades, un essai à trancher ; test_duel_dragons : mort à plus de 80 m du sol ne se lit plus « 0 m de haut » ; À tester : quoi faire et regarder avec les tornades ; Tornades : la force des coups en vol ne change que dans leur essai, le duel de l'histoire garde la sienne ; Tornades : elles portent jusqu'à 150 m, sous la couche où le héros se posait sans pouvoir repartir ; on les voit monter jusqu'à 220 m ; Tornades : posé haut (île, sommet), il saute et la voile s'ouvre en tombant ; le pilote saute vers une tornade au lieu de rester sur place ; test_duel_dragons : l'essai des tornades se juge à l'instant où il s'arrête, avant que la mana remonte.

## charge-en-vol
- **Quoi** : Vorndrak : une charge en vol qui laisse un couloir de braise.
- **D'où** : `chantier-charge-en-vol`, commit cb8a5574db2320433c5c8ade891810302e19280a.
- **Essayé** : non, son auteur le dit.
- **Changements** : `reserve/changements/charge-en-vol.patch` (88 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-charge-en-vol`.
- **Étapes du travail** : Charge en vol de Vorndrak : un couloir d'éclats de braise et de dents de roche, soufflé à son passage (écrit, pas testé) ; Flaque de feu : chaque flamme a sa forme, elles étaient toutes pareilles (écrit, pas testé) ; Météorites de Cethiel : moins d'herbe jaunie et de fumée, des fentes plus larges, pour qu'on lise chaque impact (écrit, pas testé) ; Zones des dragons : sur un pont ou au bord d'une île, rien ne se dessine dans le vide (écrit, pas testé) ; Rayon des dragons : son bout s'effiloche juste sous le sol ; Rayon des dragons : son bout s'effiloche au sol, le vert de Vorndrak reste vert, plus de reflet en boule sur l'eau ; Document des essais refait avec les fiches des dragons ; Tests des dragons : comptés sur les vrais dessins, et sur le nom de la carte ouverte ; Rayon des dragons : ses lignes au journal de partie (écrit, pas testé) ; Souffle des dragons : un rayon continu de la gueule au sol, les bouffées volent autour (écrit, pas testé) ; Souffle des dragons : un vrai jet, des traînées qui se rejoignent au lieu de boules ; Effets des dragons : tests du bord rapide et des flammes partagées.

## runes
- **Quoi** : runes et météores de Cethiel à renvoyer.
- **D'où** : `chantier-runes`, commit 7d8b5086f86ac66e5ce531ab8b0529c7a3c73db2.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/runes.patch` (484 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-runes`.
- **Étapes du travail** : test: /kill attend le nom Vorndrak ; fix: la morsure du dragonnet se compte sans la vie de l'équipement, comme celle des boss ; test : le joueur des runes a vraiment l'épée en main ; liste des essais à jour ; feat: les runes de Cethiel et de Vorndrak punissent les tirs de loin ; docs: nouvelles attaques de Cethiel ; feat: les météorites suivent le mur de feu et laissent des dragonnets ; feat: Cethiel vise là où le joueur va être et ne le laisse plus tirer de loin.

## cethiel-attaques
- **Quoi** : attaques d'adresse de Cethiel.
- **D'où** : `chantier-cethiel-attaques`, commit 3cb26020e620ccfe6b2ede7d8d67f5509a784788.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/cethiel-attaques.patch` (285 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-cethiel-attaques`.
- **Étapes du travail** : fix: la morsure du dragonnet se compte sans la vie de l'équipement, comme celle des boss ; docs: nouvelles attaques de Cethiel ; feat: les météorites suivent le mur de feu et laissent des dragonnets ; feat: Cethiel vise là où le joueur va être et ne le laisse plus tirer de loin.

## combat-dragons
- **Quoi** : combat à deux dragons : premiers réglages.
- **D'où** : `chantier-combat-dragons`, commit da1a1dd62e61f25100aef84d02f84496db50cff3.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/combat-dragons.patch` (289 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-combat-dragons`.
- **Étapes du travail** : Test du duel : le feu au sec se vérifie pendant le combat, pas avant ; Runes : le signe se lit à l'endroit des deux côtés, braise moins blanche ; Duel des dragons : erreur du coup « mur et charge » corrigée, vie des tours 2 et 3, tableau des essais ; Duel des dragons : son coût par image mesuré à part, tableau des essais à jour ; Runes : leur zone suit les effets en relief des dragons ; Documents : le combat à deux sans pause, /dragons, les runes gravées ; Tests d'origine des deux dragons : sans le combat à deux, qui a le sien ; Runes des boss : des éclats de roche gravés, la braise au fond du signe (écrit, pas encore vu) ; sorties mesurées ; Duel des dragons : temps de calcul mesuré, fichiers uid ; Duel des dragons : le pilote et le juge voient les runes ; Duel des dragons : un mur trop large cède la place au côté suivant ; pilote à l'arc, dragonnets à la demande (écrit, test à suivre) ; Duel des dragons : le nouveau mur compte dans les 60 %, ouvertures plus courtes.

## trains-boss-pont-labyrinthe
- **Quoi** : le chevalier du pont : un duel sur un pont de pierre.
- **D'où** : `chantier-trains-boss-pont-labyrinthe`, commit 26e8f0a57b8f095a7f508a0babb6c1167b829ce7.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/duelliste/License.txt`, `assets/creatures/duelliste/duelliste_Image_0.jpg`, `assets/creatures/duelliste/duelliste_Image_1.jpg`, `assets/creatures/duelliste/duelliste_Image_2.jpg`, `assets/creatures/duelliste/duelliste_Image_3.jpg`, `assets/creatures/duelliste/duelliste_Image_4.jpg`, `assets/creatures/duelliste/duelliste_Image_5.jpg`, `assets/creatures/duelliste/duelliste_Image_6.jpg`, `assets/creatures/duelliste/duelliste_Image_7.jpg`, `assets/creatures/duelliste/duelliste_Image_8.jpg`, `assets/creatures/duelliste/gestes.res`, `assets/lieux/pont_pierre/brasero.glb`, `assets/lieux/pont_pierre/pont_pierre.glb`, `scripts/bdd/data/fiches_essais/duelliste_pont.json` et 2 autres.
- **Changements** : `reserve/changements/trains-boss-pont-labyrinthe.patch` (114 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-trains-boss-pont-labyrinthe`.
- **Étapes du travail** : Fiche du chevalier du pont : son onglet F1, avec les autres boss (choix provisoire) ; Test du pont dans la vraie carte : aucun ennemi de passage près de la rivière pendant la mesure ; Test du pont dans la vraie carte : sans météorites tombées au hasard pendant qu'on mesure la chute ; Test du pont dans la vraie carte : un coup du chevalier avant la chute n'est pas une chute qui blesse ; Test du pont dans la vraie carte : s'il perd de la vie en tombant, il dit ce que le journal a noté ; Duel du pont : une faute légère coûte 17 % (provisoire), le test sort le héros du pont avant de lire la règle d'après la mort ; Le chevalier du pont (#885) reposé sur le main du jour : duel sur un pont qui se casse, carte d'essai, /lieu duelliste.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/duelliste` — « Paladin » (https://sketchfab.com/3d-models/paladin-4f1c320f2cec49dc9bf38c6aad2d8ea9), os renommés, taille et textures réduites, armure et cape assombries en jeu, gestes de KayKit (CC0) recopiés | DJMaesen (compte bumstrum) | CC-BY 4.0 | citer auteur, titre, page, licence et modifications, aussi dans le jeu distribué
  - gestes.res : gestes de KayKit Character Animations (CC0), recopies sur ce corps par
- **Origine** : le pont et le brasero sont faits par le projet (`outils/pont_pierre.py`).

## lieu-orages
- **Quoi** : le cercle des orages : la foudre n'obéit qu'au fer.
- **D'où** : `chantier-lieu-orages`, commit bfb6a5e7f09e21551182d56df0ea5606fd7352d3.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-lieu-orages/assets/creatures/duelliste/gestes.res`, `reserve/autres-versions/chantier-lieu-orages/assets/lieux/pont_pierre/brasero.glb`, `reserve/autres-versions/chantier-lieu-orages/assets/lieux/pont_pierre/pont_pierre.glb`, `reserve/autres-versions/chantier-lieu-orages/scripts/bdd/data/fiches_essais/duelliste_pont.json`, `reserve/autres-versions/chantier-lieu-orages/scripts/bdd/data/lieux_vivants/duelliste.json`.
- **Changements** : `reserve/changements/lieu-orages.patch` (252 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-lieu-orages`.
- **Étapes du travail** : Le cercle des orages : la foudre n'obéit qu'au fer ; Le chevalier du pont : un duel à lire, qui s'adapte ; Le retour du sorcier : son portail et un premier monde vide ; Lieux vivants : base commune ; Un héros peut partir dans un autre monde et en revenir ; Un sol peut glisser : ce qu'on y pousse part plus loin.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/duelliste` — « Paladin » (https://sketchfab.com/3d-models/paladin-4f1c320f2cec49dc9bf38c6aad2d8ea9), os renommés, taille et textures réduites, armure et cape assombries en jeu, gestes de KayKit (CC0) recopiés | DJMaesen (compte bumstrum) | CC-BY 4.0 | citer auteur, titre, page, licence et modifications, aussi dans le jeu distribué
  - gestes.res : gestes de KayKit Character Animations (CC0), recopies sur ce corps par
- **Origine** : le pont est fait par le projet (`outils/pont_pierre.py`).

## train-d74
- **Quoi** : siège : la dernière charge et la foule de soldats simples.
- **D'où** : `chantier-train-d74`, commit efd46061232968f2eda854bbb38c79c035006dc5.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/grand_siege/cheval/SOURCES.md`, `scripts/bdd/data/mondes/grand_siege/derniere_charge.json`.
- **Changements** : `reserve/changements/train-d74.patch` (157 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-train-d74`.
- **Étapes du travail** : Essai des soldats : la nuit perdue pendant la mesure ne l'arrête plus ; Essai du siège : un poste où il ne reste que deux hommes finit par tomber ; Essai du siège : l'autre attente garde sa durée ; Essai du siège : sept hommes sans renfort tiennent des minutes, puis cèdent ; Archer du siège : une constante de moins ; Siège : ce que nos soldats abattent ne laisse rien à fouiller, leurs signes cachaient la bataille (provisoire) ; Essai des moments du siège : la herse soulevée les retient ; Essai des soldats : les ennemis abattus se comptent par minute ; Siège : un ennemi loin du héros ne change plus de corps trois fois par seconde ; nos soldats cherchent leur ennemi cinq fois par seconde ; Essais du siège : les ennemis abattus disent si nos soldats comptent, et sans le héros la nuit se perd ; Essai du flot : joué sans les coups des nôtres ; Grand siège : la force des ennemis reste celle d'avant ; l'essai du flot se joue sans les coups des nôtres.

## siege-du-chateau-2
- **Quoi** : siège : l'infernal ouvre les murs.
- **D'où** : `chantier-siege-du-chateau-2`, commit d2847596b952d0209e44ea48c0366f1c55893f0f.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/bdd/data/fiches_essais/siege.json`, `scripts/bdd/data/siege.json`.
- **Changements** : `reserve/changements/siege-du-chateau-2.patch` (59 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-siege-du-chateau-2`.
- **Étapes du travail** : Siège : il défend le coffre de la grande tour, jamais celui de la maison du joueur ; Siège : fichiers d'identité des quatre derniers scripts ; Test des missions : pour mesurer la rancune, le héros est trop loin pour être rejoint ; Test des missions : une cible retirée du jeu, et le geste vu entre deux coups ; Siège : contourner le château à pied n'est plus être bloqué ; l'infernal se place mieux devant un mur ; Infernal : une ligne au journal quand il se penche sous une arche ; Infernal penché : un type manquant, un schéma que le validateur sait lire, et ses os vérifiés dans le modèle ; Infernal : il se penche sous une arche plus basse que lui, et frappe une porte fermée de devant ; Fiche du siège : l'infernal ouvre les murs, et le coffre est dans la grande tour ; Siège : l'infernal abat un mur si la porte est trop loin, bouchée, défendue, ou si la vague le prévoit ; Mur du château : il tremble avant le coup, et ses fentes ont un creux et des bords ébréchés ; Mission : l'infernal frappe un coffre ou un mur de son vrai coup, annoncé, bien en face.

## mercenaires-3
- **Quoi** : des mercenaires à recruter, avec leurs corps.
- **D'où** : `chantier-mercenaires-3`, commit 557f0edf5497dad2806fa42281f9e7d873bd9475.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/creatures/magiciennes/License.txt`, `assets/creatures/magiciennes/ancienne_des_bois.glb`, `assets/creatures/magiciennes/ancienne_des_bois_bande_ancienne.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_bande_ancienne_e.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_bande_ancienne_v.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_bande_ancienne_v_e.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_chev_long01.png`, `assets/creatures/magiciennes/ancienne_des_bois_l_mousse.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_peau2_ancienne2.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_r_mousse.jpg`, `assets/creatures/magiciennes/ancienne_des_bois_runes_1024.png`, `assets/creatures/magiciennes/ancienne_des_bois_tons_1024.jpg`, `assets/creatures/magiciennes/gardienne_du_grimoire.glb`, `assets/creatures/magiciennes/gardienne_du_grimoire_bande_or.jpg` et 12 autres.
- **Changements** : `reserve/changements/mercenaires-3.patch` (157 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-mercenaires-3`.
- **Étapes du travail** : Mercenaires : plus d'erreur quand le coffre tombe, et un test qui attend la gardienne et le chef ; Mercenaires : le branchement de leurs corps réalistes, en attendant les modèles (ne se joue pas encore) ; Mercenaires : un bilan au journal quand le dernier tombe, un test qui ne lisait pas la vie des ennemis, et une mesure du siège sans eux puis avec eux ; Mercenaires : la porte qu'ils gardent est défendue, et le recruteur n'est plus dans la charrette ; Sceau de la gardienne : runes d'or gravées dans la pierre, vraie poussière ; Magiciennes : textures et fichiers d'import, licence exacte dans le catalogue ; Sceau de la gardienne : des pierres gravées sortent de terre et se referment ; Mercenaires : l'ancienne des bois et la gardienne du grimoire ont leurs vrais modèles ; Test des mercenaires : la mission est déclarée ; Mercenaires : deux types que Godot ne devinait pas ; Fichiers d'identité et d'import de Godot ; Siège : la fumée du chef sort de son casque, où que soit sa tête.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/magiciennes/ancienne_des_bois.glb` — robe « Medieval Dress » (copie prise dans https://github.com/RavinMaddHatter/Madhatters-Table-Top-RPG-Mini-Maker), couleurs changées, découpée, allégée ; le reste en CC0 (voir son `License.txt`) | punkduck | CC-BY 4.0 | citer auteur, titre, page, licence et modifications, aussi dans le jeu distribué
  - gardienne_du_grimoire.glb : robe et capuche « Monk robe » de Donitz, CC0 1.0
  - ancienne_des_bois.glb : robe « Medieval Dress » par punkduck, CC-BY 4.0, AUTEUR A CITER

## grand-siege-arrivee-3
- **Quoi** : l'arrivée au siège posée dans le monde, neige et lueur de glace.
- **D'où** : `chantier-grand-siege-arrivee-3`, commit 32c60aca29964b6ba6280db3c703a861f05ab398.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `scripts/bdd/data/fiches_essais/siege_du_monde.json`.
- **Changements** : `reserve/changements/grand-siege-arrivee-3.patch` (169 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-grand-siege-arrivee-3`.
- **Étapes du travail** : Siège : des flocons ronds et serrés, une lueur de glace haute au nord ; Liste des récompenses : retour au texte d'avant, à la ligne il faisait grandir toutes les fenêtres ; Siège : une cendre froide annonce l'assaut ; coffre vers la cour, poussière beige, texte entier, un seul ordre à l'armée ; Siège du monde : le journal garde le départ du héros ; les deux heures de vagues se mesurent sans lui ; Le grand siège branché sur l'horloge du monde ; les ronds de pluie s'arrêtent avec elle ; Le grand siège vient tout seul : son essai, et la commande qui l'appelle ; Le grand siège vient tout seul, avec ou sans le héros (en cours : attend l'horloge du monde dans main).

## grand-siege-2
- **Quoi** : le ciel qui pâlit avant l'aube du siège.
- **D'où** : `chantier-grand-siege-2`, commit 81386079d453b29be6a352eb1d870a1b6fc02502.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-grand-siege-2/scripts/bdd/data/fiches_essais/siege.json`, `reserve/autres-versions/chantier-grand-siege-2/scripts/bdd/data/siege.json`.
- **Changements** : `reserve/changements/grand-siege-2.patch` (342 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-grand-siege-2`.
- **Étapes du travail** : Grand siège : le ciel pâlit à l'est dans les trois minutes avant l'aube ; Grand siège : l'éboulis de la brèche, plus large et moins raide ; Grand siège : les traces du combat restent jusqu'à l'aube, soldats du fond en images plates, pluie fine, vraies parois ; Grand siège : l'armée en silhouettes sans passe de lumière, plus d'à-coup au premier ennemi ; Grand siège : bélier et porte lisibles, flaques qui reflètent le ciel, roche moins brillante ; Grand siège : le retour recule avec le front, ennemis préparés avant l'assaut, vrai éboulis à la brèche ; Grand siège : le sol lit la roche et son relief par deux fonctions ; Grand siège : un sol moins cher à dessiner, la carte décrite dans le contexte ; Grand siège : une nuit lisible, des feux sans carré de brouillard, le bélier éclairé ; Grand siège : la mine, la brèche, la herse et l'aube ; pièces définitives, falaises et matières ; Grand siège, actes 1 à 3 : la nuit, l'armée au loin, les échelles et le bélier ; Mondes : les systèmes peuvent lire leurs données selon le monde ouvert.

## lieu-tumulus-7
- **Quoi** : feux d'alarme à protéger ou à éteindre.
- **D'où** : `chantier-lieu-tumulus-7`, commit 0ad898b51bbad7d2342cc76fe7b31ca77f9fda5e.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/lieu-tumulus-7.patch` (366 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-lieu-tumulus-7`.
- **Étapes du travail** : Feux d'alarme : une clairière autour de chaque bûcher, et une égratignure n'éteint plus le bois qui prend ; Feux d'alarme : une colonne de fumée éclairée par le feu, vue de toute la carte et dessinée en une fois ; Tumulus : issue 849 dans la fiche, et le système éteint sur Jeanzantest dans son test ; Feux d'alarme : issue 848 dans la fiche, et le système éteint sur Jeanzantest dans son test ; Tumulus : le roi est assis sur son trône, plus d'herbe dans la salle, une ligne au journal par attaque ; Tumulus : les pierres de la salle ne se dessinent plus au-delà de 45 m, et sans ombre ; Tumulus : identifiants Godot des nouveaux scripts ; Tumulus : on distingue le héros dans la salle, même les feux morts ; Tumulus : le roi ne reste plus pris entre un tombeau et le mur, et se dégage après la voûte ; Tumulus : après la voûte, le roi ne frappe plus deux fois du même endroit ; Test du tumulus : le joueur moyen et le maladroit se lancent à part, par petits lots ; Le tumulus : un roi mort va où est sa couronne et frappe là.

## oeuf-de-dragon
- **Quoi** : un œuf de dragon à rapporter.
- **D'où** : `chantier-oeuf-de-dragon`, commit db225d64ae8a250884bc0d214c1ec49371a1e0f7.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/oeuf-de-dragon.patch` (74 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-oeuf-de-dragon`.
- **Étapes du travail** : Le dragon : son modèle se change dans les données, et il se pose quand le héros s'arrête ; Dragon : types écrits, il se charge ; L'œuf de dragon : test, fiche d'essai et documents ; L'œuf de dragon : on le pose devant un feu, il éclot, grandit et devient une monture (carte d'essai).

## tremplin-idees-2
- **Quoi** : catapulte et trébuchet pour lancer le héros.
- **D'où** : `chantier-tremplin-idees-2`, commit 70c9f0a8768512ab716b0e26bb4ca662276f04ac.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/tremplin-idees-2.patch` (23 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-tremplin-idees-2`.
- **Étapes du travail** : Tremplins à choisir : réglages mesurés de la catapulte et du trébuchet ; Tremplins à choisir : roche du geyser, sac du trébuchet à taille d'homme ; Tremplin des îles : catapulte plus claire, trébuchet écarté du pin ; Tremplin des îles : la catapulte et le trébuchet trouvés, armés et posés (à choisir, modèles pas encore au dépôt) ; Tremplin des îles : un geyser entre des rochers numérisés (Poly Haven, CC0), à choisir ; Tremplin des îles : trois autres dessins à choisir (faille, trébuchet, main du géant), le jeu garde les mâts.

## iles-cascades
- **Quoi** : cascades qui tombent des îles.
- **D'où** : `chantier-iles-cascades`, commit 650213b6cd075717143220d9fae34f9a8cd9d430.
- **Essayé** : pas sur le main du 2 janvier.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-iles-cascades`.
- **Étapes du travail** : feat: cascades qui tombent des iles dans le lac, avec ecume et brume ; refactor: mecanisme des iles commun, disposition du lac dans sa scene; outil de mesure ; refactor: les iles volantes vont dans la carte d'essai, main.tscn reste intacte ; feat: le tremplin se pose au sommet des iles quand sa scene existe ; test: parcours, chutes, lac, camera et chemins des iles volantes ; fix: un squelette rentre quand le joueur est perche hors d'atteinte ; feat: iles volantes autour du lac, reliees par des ponts et un seul escalier.

## nourriture-loup
- **Quoi** : le loup se nourrit et mord plus fort.
- **D'où** : `chantier-nourriture-loup`, commit b294f5b07ba2fb38b9bca84101f206e4f8bcd012.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/nourriture-loup.patch` (13 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-nourriture-loup`.
- **Étapes du travail** : Nourriture : le loup sauvé se nourrit, mord plus fort nourri et moins fort affamé.

## cibles-des-ennemis
- **Quoi** : un allié peut attirer les ennemis.
- **D'où** : `chantier-cibles-des-ennemis`, commit a5448e6e50fe9b47a802398401026f19f8a5edc7.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `reserve/autres-versions/chantier-cibles-des-ennemis/scripts/bdd/data/cibles_des_ennemis.json`.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-cibles-des-ennemis`.
- **Étapes du travail** : Essais : chaque genre d'ennemi face à un allié d'essai, trace avant/après, mesure à trente (pas encore joués) ; Ennemis : un allié déclaré peut les attirer un moment, puis ils reviennent au héros (écrit, pas encore essayé) ; Ennemis : « _joueur » devient « _cible », rien d'autre ne change (même valeur, même moment).

## butin-6
- **Quoi** : pierres d'expérience en trois tailles.
- **D'où** : `chantier-butin-6`, commit 2dc916588ee1c7b21e49b830152805d46bcef17d.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `assets/icones/objets/pierre_experience.svg`, `scripts/bdd/data/fiches_essais/experience_sans_squelette.json`.
- **Changements** : `reserve/changements/butin-6.patch` (389 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-butin-6`.
- **Étapes du travail** : Butin sans hasard : une source vidée est notée entière, relue même à l'accueil ; le test des coffres garde la note de l'objet remplacé ; Test du fichier de partie : la fouille ne prend que l'objet posé sur le corps ; Butin sans hasard : la ligne du journal d'un objet ramassé suit la fiche ; la fiche le dit ; Sac du héros : une seule ligne pour le butin sans hasard ; Butin sans hasard : chaque objet est gagné quand il est ramassé, pas à la mort du boss ; un coffre garde ce qui n'est pas pris ; Butin sans hasard et expérience : leurs fiches d'essai ; les notes restent dans les réglages communs ; Test du coffre de l'aube : une condition sur deux lignes, entre parenthèses ; Grand siège : le coffre de l'aube sans hasard, ses jambières bleues en trois versions, une fois par héros ; Test des caractéristiques du butin : la boutique tirée au sort vérifiée sans le butin sans hasard ; Tests des marchands : sans hasard, jamais mieux que vert ; le tirage d'avant vérifié après chaque relecture ; Test du marchand de la carte d'essai : le tirage selon la réputation vérifié sans le butin sans hasard ; Marchands sans hasard : un stock fixe sur la carte d'essai, blanc puis vert, écrit au journal.

## histoire-4
- **Quoi** : jouer une quête seule, depuis un bouton.
- **D'où** : `chantier-histoire-4`, commit 81b99d7f0526aad6dd2d645a70e4ce202089ecd4.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/histoire-4.patch` (118 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-histoire-4`.
- **Étapes du travail** : Histoire : les boutons 8 et 9 emmènent chez Garm et au tumulus ; le jeu normal ne perd rien, c'est testé ; Histoire : ses commandes rangées, ses boutons « Revenir », CARTE_D_ESSAI.md et les .uid ; test_essai_de_quete : comparer le lancement suivant à ce qu'il lisait avant l'essai ; Histoire : le bouton d'une quête prête un héros d'essai, la vraie partie ne change jamais.

## eglise-noire
- **Quoi** : l'église noire : une ombre qui frappe si on la regarde.
- **D'où** : `chantier-eglise-noire`, commit e9c699cd90391f57d983380e11269b6782ea0274.
- **Essayé** : non, son auteur le dit.
- **Changements** : `reserve/changements/eglise-noire.patch` (21 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-eglise-noire`.
- **Étapes du travail** : L'église noire, première version jouable : la règle du regard, l'ombre qui frappe, deux Veillés (écrit, pas testé).

## essai-garm
- **Quoi** : Garm : sa chaîne s'enroule autour des pierres et l'étrangle.
- **D'où** : `chantier-essai-garm`, commit 4dd706e1ea126d311cf4a36d428c36be27799705.
- **Essayé** : pas sur le main du 2 janvier.
- **Fichiers** : `reserve/autres-versions/chantier-essai-garm/assets/creatures/duelliste/gestes.res`, `reserve/autres-versions/chantier-essai-garm/assets/lieux/pont_pierre/brasero.glb`, `reserve/autres-versions/chantier-essai-garm/assets/lieux/pont_pierre/pont_pierre.glb`, `reserve/autres-versions/chantier-essai-garm/scripts/bdd/data/fiches_essais/duelliste_pont.json`, `reserve/autres-versions/chantier-essai-garm/scripts/bdd/data/lieux_vivants/duelliste.json`.
- **Changements** : `reserve/changements/essai-garm.patch` (230 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-essai-garm`.
- **Étapes du travail** : Essai de Garm : sa chaîne s'enroule autour des pierres et l'étrangle ; Le chevalier du pont : un duel à lire, qui s'adapte ; Le retour du sorcier : son portail et un premier monde vide ; Lieux vivants : base commune ; Un héros peut partir dans un autre monde et en revenir ; Un sol peut glisser : ce qu'on y pousse part plus loin.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `creatures/garm` — « Black Wolf – Pale-Eyed Fierce Dark Predator » (https://sketchfab.com/3d-models/d14d5e0957f5450eb025a18635bb0d77), fait par son auteur avec un outil d'IA : allégé, squelette et collier de fer ajoutés ; ses gestes viennent de « Gray Wolf (Northwestern Wolf) Rigged, Animated » (https://sketchfab.com/3d-models/747ff8f2e4ca4a4c8df2ae315db97c7b, https://animalanimator.com), recopiés sur son corps, et six autres en sont tirés | Pigcraft (le corps) ; Animal Animator (les gestes) | CC-BY 4.0 pour les deux | citer auteurs, titres, pages, licence et modifications, aussi dans le jeu distribué
  - `creatures/duelliste` — « Paladin » (https://sketchfab.com/3d-models/paladin-4f1c320f2cec49dc9bf38c6aad2d8ea9), os renommés, taille et textures réduites, armure et cape assombries en jeu, gestes de KayKit (CC0) recopiés | DJMaesen (compte bumstrum) | CC-BY 4.0 | citer auteur, titre, page, licence et modifications, aussi dans le jeu distribué
  - gestes.res : gestes de KayKit Character Animations (CC0), recopies sur ce corps par
  - Garm, le chien enchaîné (garm.glb), assemblé par outils/gestes_garm.py à partir de deux œuvres :
  - Modifié : seuls le squelette et les gestes sont repris, posés sur l'autre corps. Six gestes (ramasse,
- **Origine** : le pont est fait par le projet (`outils/pont_pierre.py`).

## carte-du-nord
- **Quoi** : le pays du Nord : lac, relief, neige et roche.
- **D'où** : `chantier-carte-du-nord`, commit d9c01d4eb8da78d1ef1fc6191e551adafb65076f.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/carte-du-nord.patch` (2421 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-carte-du-nord`.
- **Étapes du travail** : Les terres du Nord : lac plus grand, berges douces, vraie neige et roche sans damier ; Les terres du Nord : routes en pente douce, ruines, pierres levées et colosse ; Les terres du Nord : une grande carte en cercle autour du lac ; Les systèmes suivent la carte ouverte : taille, places et données du monde ; Mondes : les systèmes peuvent lire leurs données selon le monde ouvert ; Mondes décrits par des données : relief, lieux, liste des cartes.

## boss-sorcier
- **Quoi** : le Sorcier : réglages de son combat.
- **D'où** : `chantier-boss-sorcier`, commit 796073cf9b9745d2184e9f73ee82e1972a4637c3.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/boss-sorcier.patch` (239 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-boss-sorcier`.
- **Étapes du travail** : Le Sorcier : la vue recule assez pour que sa tête reste sous sa barre de vie ; Boss final : la barre de vie du Sorcier part avec lui ; Pilote du Sorcier : évite les vrais fantômes, même pendant le gong ; BOSS_FINAL.md : les phases du Sorcier sont plus courtes en attendant ses nouvelles attaques ; Le Sorcier : jamais une attaque à parer trop près de celle d'un fantôme ; Le regard du Sorcier : il recule s'il est trop près, sinon la caméra le verrait encore de dos ; Le Sorcier : le passage s'ouvre toujours là où le joueur peut aller ; Pilote du Sorcier : contourne les armes, repart du bord d'un trou, et un test de ses trajets ; Fiche d'essai du boss final : le vrai Sorcier et deux de ses réglages ; Pilote du Sorcier : plus de boucle sans fin ni d'aller-retour devant un trou ; Pilote du Sorcier : il cherche d'où sauter ; une mort, une arme ou un élément perdu fait échouer le test ; Sorcier : la vue recule quand il grandit, la molette et la souris restent libres.
