# Mon Jeu 3D — contexte du projet

Pour reprendre le projet sans rien connaître. Ce que fait le jeu, ses commandes et les licences sont dans [`README.md`](./README.md) ; l'avancement dans [`ROADMAP.md`](./ROADMAP.md) ; les tâches dans [`TODO.md`](./TODO.md) ; la conception du boss final, pas encore jouable, dans [`BOSS_FINAL.md`](./BOSS_FINAL.md).

Ce fichier décrit la branche `main`.

## Règles de travail

- Répondre en français, simplement, à un débutant.
- Un changement passe par une branche puis une pull request.
- Ne pas recréer ni modifier ce qui est validé sans demande.
- Les décisions de game design passent par les issues. Les valeurs en attente sont marquées « provisoire » et restent dans les données.
- Avant de livrer : `outils/verifier.sh` doit être vert ([mode d'emploi](./outils/README_verification.md)).

## Arborescence

```
project.godot        table d'entrées ; autoloads Debug, Joueur, Sauvegarde, Sons, Exemplaires
scenes/
  accueil.tscn       démarrage : choix de la carte
  main.tscn          carte de jeu
  essai.tscn         carte d'essai, héritée de main.tscn
  jeanzantest.tscn   les styles du game designer, héritée de essai.tscn
  essais/            les essais, un par scène (LISEZMOI.md)
  player.tscn        chevalier (et rôdeur sur la carte d'essai), caméra, combat, cible
  ennemi.tscn, pnj.tscn, pnj_amical.tscn
  hud, minimap, carte, dialogue, cadre_cible, barre_vie_ennemi (.tscn)
  terrain.tscn       et les terrain_*.res
  chateau, decors, decors_forest, forest_far, decors_collines (.tscn)
  boss, boss_dragon, dragon_volant, iles_volantes, tremplin, tremplin_combat, canon (.tscn)
  donjon_ouvert, tour_ouverte, porte_battante, marche, coffre, coffre_personnel (.tscn)
                     pour la carte d'essai : bâtiments, marchands, coffres
  effets/            éclair, feu, montée de niveau
  bench.tscn         mesure de performance
scripts/             jeu, interface, données, sons, debug ; test_*.gd = tests
  bdd/               catalogue.gd, data/*.json, études de stockage
  boss_final/        boss final, en construction (éteint)
outils/              terrain, carte du monde, placement des ennemis, vérifications
outils/films/        filmer le jeu : lanceur, textes, pilote, scénarios (LISEZMOI.md)
scenarios/           suites de commandes pour piloter le jeu
docs/                conception, mesure de performance
assets/              modèles, icônes, sons, musiques, effets, matières, ciel, polices
banque/              modèles en réserve, que le jeu n'utilise pas (README.md)
```

## Comment c'est fait

### Cartes

`accueil.tscn` démarre le jeu et ouvre une des cartes de `scripts/cartes.gd` : la carte de jeu (`main.tscn`, celle du game designer) la carte d'essai (`essai.tscn`, qui en hérite et ajoute le nœud `Essais`) ou Jeanzantest (`jeanzantest.tscn`, qui hérite de la carte d'essai). Échap, quand rien d'autre n'est ouvert, donne le menu (`menu_pause.gd`) pour revenir à l'accueil. Le nom de la carte est écrit sous la minimap ; ce qui doit s'y ajouter va dans le groupe `zone_minimap`.

### Carte d'essai : ce qu'elle a en plus

Ce qui s'allume par système est dans `scripts/bdd/data/essai/systemes.json`, les valeurs qui diffèrent dans les autres fichiers de `essai/`. Un système cité dans `systemes_reserves.json` n'existe que sur les cartes nommées : une carte qui reprend ces réglages n'en hérite pas (`"x?"` : la carte x a le droit de l'allumer dans son propre dossier). Rien de ce qui suit n'est allumé sur la carte de jeu.

- Essais posés sous `Essais` : îles volantes et tremplin, dragon dans le ciel, boss Cethiel, coin d'essai (mannequins). À la manche 10 (`/vague 10`), un sorcier ouvre un évènement au bord du lac. La liste des essais (`F2`) est aussi un bouton sous la minimap ; aucun nom de lieu n'est écrit dans le décor.
- Le tremplin du départ monte à 36 m (`reglages_propres` du nœud), celui du toit du donjon aussi (`tremplin_donjon_hauteur_m` de `essai/reglages.json`), celui du sommet des îles à 12 m (`vol.json`).
- Dash : 6 m en 0,3 s, prêt toutes les 2 s. Maëlle envoie vers l'ouest, là où sont les squelettes (`essai/quetes.json`).
- Trois squelettes abattus (dix sur la carte de jeu) : Maëlle rejoint le joueur et le suit (`accompagnement.gd`, bloc `rejoint` de `essai/pnjs.json`), à 10 m tant qu'il se bat. On rend la quête en choisissant un objet légendaire, parmi toutes les pièces, rangées par emplacement (`choix_recompense.gd`), ou une somme d'argent (`argent` dans `essai/quetes.json`), qui se prend même sac plein. Elle rentre quand on accepte ou refuse la suivante.
- Héros : 1000 PV et 1000 de mana au niveau 1 (+100 de chaque par niveau), dégâts +10 % par niveau.
- Combat : coup puissant sur `1`, bouclier sur `2`, boule de feu et foudre à 40 m avec incantation. Attaque automatique comme dans WoW : le clic droit, ou une attaque physique (coup, tir, poignards), la lance ; choisir une cible ou lui jeter un sort magique, non. L'arme frappe alors seule la cible à portée et devant le héros (33 toutes les 1 s au niveau 1 ; 50 toutes les 2 s à l'arc et à l'arbalète, `reglages.json` ; en combats dynamiques, plus souvent et d'autant moins fort).
- Dégâts (`regle_degats`) et vie des squelettes (`vie_en_secondes`), deux systèmes séparés : une seule règle pour toutes les attaques, des deux côtés, dans `regle_degats.json` ([détail](./scripts/README_donnees.md)). Un sort incanté rapporte la moitié en plus, une zone les deux tiers par cible, l'arme compte autant pour toutes. Un squelette tient 2 à 5 s à tout niveau (`tient_s`). Un ennemi normal est réglé pour un équipement complet peu commun du niveau du joueur, un boss ou un gardien pour un rare, le Sorcier pour un épique (`equipement_de_reference`) : vie et coups, armure comptée, sans regarder ce que porte le joueur. `test_regle_degats.gd` refuse une attaque hors de la règle ; `/degats` montre le tableau.
- Caractéristiques (`caracteristiques`, éteint partout, réservé à la carte d'essai) : Force, Agilité, Intelligence, Endurance, Critique et Hâte, venues du niveau et des objets. Tout est prêt, du butin au combat ; à allumer sur la carte d'essai après une vidéo ([détail](./scripts/README_donnees.md)).
- Enchanteresse (`enchantements`, `scenes/enchanteresse.tscn`) : Mélusine enchante une pièce portée, contre de l'argent et un équipement du sac, détruit. Une arme reçoit un pouvoir (`pouvoirs_arme.gd`), le reste une caractéristique. Un seul par pièce, écrit à la fin de sa clé : il reste sur elle quand on en change. Réglages : `enchantements.json`.
- Arc et arbalète : l'attaque automatique devient un tir et `1` donne le tir puissant ([détail](./scripts/README_donnees.md)). L'arbalète et la hache de bûcheron sont redressées par `essai/objets.json`, la hache de combat et le sabre des squelettes par `objets.json` (toutes les cartes), et `arme_en_main.gd` l'applique au héros, au bûcheron et aux PNJ. Sans combat, l'arc et l'arbalète sont tenus bas ; ils montent en joue avec un tir.
- Contrôles (`controles.json`, `controles_ennemi.gd`) : coup puissant et tir puissant repoussent (5 m et 2 m), la foudre étourdit 1,5 s. Projeté contre un autre ennemi, un mur, un arbre ou un rocher : les deux sont étourdis. Répété, un contrôle vaut la moitié, puis « Résiste » 6 s ; jusqu'à 2 m, un recul n'est jamais refusé. Boss, gardiens et mannequins résistent. Un coup simple n'arrête plus un coup déjà parti.
- Combats dynamiques (`combats_dynamiques.json`, [détail](./scripts/README_donnees.md)) : une touche pressée un peu trop tôt est retenue, le dash coupe toute attaque, les coups simples sont plus rapprochés aux mêmes dégâts par seconde, et chaque coup fige un instant l'ennemi, qui bascule, pendant que l'écran tremble un peu (F1 règle la secousse). Contre un boss : le rythme d'avant, sans arrêt ni secousse en plus, et le dash attend la fin du geste.
- Coups d'adresse (`coups_d_adresse.json`, [détail](./scripts/README_donnees.md)) : un dash parti moins de 0,3 s avant un coup annoncé rend le prochain sort immédiat pendant 4 s, sauf le soin ; un ennemi sous 20 % de vie (35 % étourdi) s'achève au contact avec `1`, ce qui rend 3 % de vie et 6 % de mana. Jamais un boss, un gardien ni un éléphant.
- Quatre sorts de talents « frapper au bon moment » (`frappes_talents.gd`, posé sous `sorts_talents.gd`) : tourbillon, coup brutal, tir en éventail, flèche explosive (`fleche_explosive.gd`). `demande_arme` dans `capacites.json` dit s'il faut une arme à distance ou de contact. Le tourbillon garde le héros occupé jusqu'au bout : ni bouclier, ni dash, ni autre sort. Rappuyer sur la flèche explosive plantée la fait sauter, même pendant un autre geste. Ce qu'on voit est dans `signes_frappes.gd`.
- Squelettes plus vifs (`scripts/conduite_vive.gd`) : bond annoncé par la terre qui se fend, tour du héros entre deux coups, second coup suivi d'un repos, esquive d'un coup simple, pas de côté des tireurs. Pas plus d'ennemis, et à peu près autant de coups par minute.
- Effets des coups du héros (`effets_heros.json`, [détail](./scripts/README_donnees.md)) : lame, flèche, carreau, dash, parade et point touché, réglés par des données et réutilisables ailleurs.
- Le squelette à la hache annonce un gros coup (`geste_annonce` dans `essai/pnjs.json`) : la terre se fend 0,9 s dans un cercle au liseré doré, 24 % de la vie, 0,8 s étourdi. On s'écarte, on lève le bouclier ou on l'arrête par un contrôle. Un liseré rouge sombre voudra dire : le bouclier n'y peut rien. Après un étourdissement, le héros est à l'abri 6 s des ennemis ordinaires ([détail](./scripts/README_donnees.md)).
- Squelettes tireurs (arbalétrier, mages) : ils tirent à 20 m et reculent sous 5 m (`essai/pnjs.json`). Dans les vagues, un squelette sur cinq est un arbalétrier dès la troisième (`essai/vagues.json`).
- Étourdi, sans étoiles (système `etourdi_sans_etoiles`, réservé à la carte d'essai) : le corps titube, la tête tombe, des morceaux de sa matière en retombent, son souffle court se voit ; la vue du héros se brouille un peu (`vue_troublee.gd`). Rien ne flotte au-dessus de la tête. `signe_etourdi.gd`, matières dans `etourdi.json`. Partout ailleurs, les étoiles restent.
- Bois et pierre (carte d'essai) : clic droit bref sur un arbre ou un gros rocher tout proche, la hache ou la pioche vient seule en main. `mineur.gd` hérite de `bucheron.gd`. Les gros rochers (`scenes/essais/rochers.tscn`) servent aussi d'abris ; minés, ils reviennent après 3 minutes (`pierre.json`).
- Outils à qualités (carte d'essai, système `outils_qualite`) : pioche et hache de bûcheron en pierre, cuivre, fer, or ou cristal, temps divisé par 1 à 3, couleurs à elles. Le meilleur du sac sert seul ; vendus selon la réputation, parfois trouvés en plus du butin (`qualites_outils.json`, `outils.gd`).
- Construire une maison (carte d'essai) : `H` ouvre le mode, `1` à `4` choisissent la pièce, clic gauche pour poser, clic droit pour reprendre, `R` pour tourner. `construction.gd` dit ce que le monde permet et ce que cela coûte (`construction.json`), `plan_maison.gd` a les règles, `maison.gd` dessine. La maison est dans `Sauvegarde.compte` : elle reste après la mort. Les ennemis la contournent (`navigation_ennemis.gd`, `refaire`) et renoncent quand le joueur est dans une pièce fermée.
- Entraide : un ennemi blessé ou tué appelle ceux qui sont à moins de 8 m de lui (`alerte_rayon_m`, `essai/reglages.json`) ; un « ! » rouge s'affiche sur eux. Pas à travers un mur, et sans réaction en chaîne.
- Traverser les personnages (`traverser_personnages`, `passage_libre.gd`) : comme dans WoW, le héros et les PNJ (ennemis, gardiens, marchands, Maëlle) ne se bloquent plus. Coups, tirs et clics touchent toujours. Un ennemi à moins de `ecart_heros_m` du héros recule d'un pas, sans le pousser. Cethiel garde son corps : dans lui, on échapperait à sa charge. Réservé à la carte d'essai (`systemes_reserves.json`) : sur Jeanzantest, un groupe doit pouvoir piéger le héros (#146).
- Cible : Tab (60 m quand la cible est libre), clic gauche bref ; le dragon vert se vise dès qu'il est à portée.
- Un coup du héros passe par `CoupDonne.porter()` ou `Explosion.blesser()`, jamais par `subir_degats()` : sinon pas de chiffre à l'écran, et le journal ne sait pas d'où vient le coup ([détail](./scripts/README_donnees.md)). `test_coup_donne.gd` le vérifie.
- Attaque `1` en zone (`attaque_1_zone`) : un outil de test. Elle touche aussi les ennemis à 5 m de la cible (`attaque_1_zone_m`, `reglages.json`), en dehors de la règle des dégâts. À ne pas passer sur la carte de jeu.
- Butin à ton niveau (`butin_a_niveau`) : un équipement trouvé est au niveau du joueur, jamais au-dessus ; sa rareté monte juste assez pour battre ce qu'il a de mieux, le légendaire une fois sur dix seulement. Si rien n'y est meilleur, l'objet est pour l'emplacement le plus en retard (`Butin.piece_pour`, coffre personnel compris). Tout est au maximum : de l'or et des potions à la place (`tout_au_maximum`). Squelettes, coffres et boss donnent autant de chaque arme. Les armes ont toutes 10 de base, l'armure se juge au niveau du joueur.
- Le héros est un rôdeur encapuchonné (système `heros_rodeur`, réservé à la carte d'essai par `systemes_reserves.json` ; corps dans `heros.json`). Le chevalier `Knight` reste le pilote : il joue tous les clips sans être dessiné, et `heros_visible.gd` les fait suivre au rôdeur. Ni collision, ni vitesse, ni portée ne changent.
- Héros réaliste (`heros_realiste`, carte d'essai seulement) : un rôdeur à capuche, avec une cape à ressorts (`cape_heros.gd`) qui ne traverse pas son corps. Mêmes gestes, taille et collision que l'autre rôdeur. Réglages : `rodeur_realiste` dans `heros.json`.
- Seize emplacements d'équipement (`equipement_16`, `emplacements.json`) : l'armure est répartie entre dix pièces ; cou, anneaux et bijoux ajoutent de la vie ou de la mana au maximum. Clic droit dans le profil (`C`) : enlever.
- Potions : rouge (vie) et bleue (mana), 30 % du maximum, 10 s d'attente entre deux (`essai/butin.json`).
- Six potions de plus chez Gaspard (`potions_en_plus`) : grande vie et grand mana (60 %), puis vitesse, résistance, force et régénération, 20 s chacune, une seule à la fois (`une_potion_a_la_fois`) : en boire une autre remplace celle en cours. Un effet = le champ `effet` de l'objet dans `objets.json` ; `effets_potions.gd` décide, `barre_effets.gd` montre, à droite des barres de vie. `degats_portes()` compte la potion de force, `degats_de()` non : les ennemis réglés sur le héros ne durcissent pas.
- Objets à lancer (`objets_a_lancer`, [#285](https://github.com/Chakapif/mon-jeu/issues/285)) : bombe de feu, bombe de choc, fiole de givre, bombe fumigène, aimant. Depuis la barre d'objets : appui bref vers la cible, touche gardée pour viser. 4 s entre deux.
- Mort du héros : il tombe, l'écran devient noir avec « Tu es mort », puis tout repart de zéro : partie neuve et carte rechargée au départ. Seule la partie `compte` de la sauvegarde reste : le coffre personnel. Les squelettes abattus volent en morceaux.
- Dégâts reçus (système `degats_recus`, `degats_recus.gd`, `degats_recus.json`, carte de jeu et carte d'essai) : sur la barre de vie du héros, la partie perdue reste grise 0,8 s avec le nombre reçu, puis se vide. Des coups rapprochés s'additionnent. Il écoute le signal `blesse` de `stats_vitales.gd`.
- Cethiel : griffes, coup de pied, souffle (22 m, touché seulement dans la zone annoncée), charge, et une attaque sur quatre en météorites (`boss_meteores.json`). Il suit une carte des chemins à son gabarit (`navigation_ennemis.gd`, `pour_un_gros`) qui contourne le lac, l'escalier des îles et les murs ; il ne charge que si la voie est libre. Retombé dans la rampe de l'escalier, il en sort à plat avant d'attaquer. La vie des boss suit le niveau (`vie_selon_niveau.json`), et l'arme portée là où il n'y a pas d'équipement de référence.
- Équipement de référence (système `equipement_de_reference`, réservé à la carte d'essai) : les ennemis normaux sont réglés pour un équipement complet peu commun du niveau du joueur, les boss pour un rare, le Sorcier pour un épique (`regle_degats.json`). `RegleDegats.rarete_de_reference()` renvoie "" sur les autres cartes : vies et coups d'avant.
- Îles : un monstre sorti d'un portail garde chacune, une barrière ferme les ponts jusqu'à sa mort ; l'île du sommet est libre (`gardiens_iles.json`). Le dragon volant vaincu, les îles restent, mais plus aucun monstre n'y vient et les ponts sont ouverts (`veiller()`). Carte d'essai : le yéti a le corps de la Tisseuse, même combat (système `gardiens_realistes`, `gardiens_realistes.json`).
- Coffre personnel (clic droit ou `F`, dans le donjon, 100 cases) : son contenu survit à la mort, même quand elle efface la partie. Le sac se range en glissant ses objets.
- Un objet glissé hors du sac tombe au sol et se reprend comme du butin (`objets_au_sol.gd`) ; la mort l'efface.
- Barrière de foudre (`barriere_foudre.gd`) : celles des ponts sont solides des deux côtés pour tout le monde (`etanche`) ; celle de l'escalier n'arrête que le joueur, et le laisse ressortir. Tant qu'elle est fermée, qui se pose sur l'escalier est ramené devant elle (`redescente_m_s`, `evenement_manche.gd`) ; le survoler reste possible. Venir se poser en volant (tremplin ou canon) sur une île ou un pont, lui, tue : un éclair, aucun texte, et une ligne `[vol] mort : foudroyé…` dans le fichier de partie (`VolPlane._foudroyer()`). Rien pour qui était déjà là-haut, ou déjà en vol, quand elle s'est fermée.
- Tremplin du sommet : éteint tant que cette barrière est fermée (`eteint`). C'est `evenement_manche.gd` qui décide (`_boss_vaincu()`) : un vol parti alors que Cethiel n'est pas vaincu ne compte pas, d'où qu'il parte. Tout nouveau moyen de voler passe par `VolPlane.decoller()`, sans vol de combat s'il ne doit rien changer.
- Trois marchands dans la cour (`trois_marchands`, `scenes/marche.tscn`) : Isaure (armes et boucliers, chacun en deux qualités : `qualites_par_piece`), Thibault (armures et bijoux), Gaspard (potions et outils). Un seul stock, partagé par `rayons` (`essai/marchand.json`) : un exemplaire de chaque pièce au niveau du joueur, et des potions. Tous achètent tout, le rachat est commun. La réputation fait la rareté (`raretes_par_reputation`), tout légendaire à 10 / 10. Stock refait à chaque quête rendue.
- Boule de feu et foudre réalistes (système `beaux_sorts`, dossier `scripts/beaux_sorts/`) : charge dans la main, vol, explosion qui couche et roussit l'herbe jusqu'au bord exact de la zone (braises et fumée basse, aucun anneau de couleur), éclair ramifié sans clignotement. `effets_sorts.gd` et `projectile.gd` lui passent la main ; système coupé, les anciens effets reviennent. Allure dans `beaux_sorts.json` ; les sons ne changent pas. Un boss s'en sert par le groupe `beaux_sorts` : `exploser()`, `frapper()` (mode d'emploi en tête de `beaux_sorts.gd`).
- Annonces et coups de zone (`scripts/effets_zone/`, `scenes/effets_zone/`) : le sol prévient par sa matière, jamais par un disque de couleur. Mode d'emploi en tête d'`effet_zone.gd` ; réglages dans `effets_zone.json` : « gestes » (braise pour esquiver, rayons or pâle pour parer, les mêmes partout), « matieres » (une ligne par ennemi). Purement visuel : la zone, le délai et les dégâts viennent de l'attaque. Le bord dessiné est le bord qui blesse. `annonce.tscn` pour une attaque qui a déjà son effet de coup ; `ombre`, `vide`, `neant`, `griffe`, `cercle` pour Sauron, seul à avoir le violet et le noir. Dehors, donner `relief` ; dans une arène ronde, `limite`. Un sol en morceaux irréguliers : `annoncer_morceaux()`, et `sol_casse_seul` s'il tombe de lui-même. Un ordre donné au dernier moment : geste « aucun », puis `reveler()`. Un coup à parer qui suit sa cible : `annonce.gd`, `sous()`. `demonstration.tscn` les rejoue sans combat.
- Aspect des boutons : thème commun `assets/interface/themes/commun.tres`, donné à tout le jeu par `project.godot`. Un bouton le prend avec `theme_type_variation = &"BoutonCadre"` (fond, bord, survolé, appuyé, grisé) ; les autres ne changent pas. La boutique à onglets l'utilise ; Maëlle, le coffre et le menu d'Échap aussi, sur la carte d'essai (`boutons_cadres`, `bouton_cadre.gd`).
- Carte en parchemin, avec le style « Fer et parchemin » seulement : `carte_parchemin.gd` relève le monde ouvert (relief, eau, arbres debout, murs du château, muraille et chemins s'ils sont là) et le dessine une fois à l'encre, au chargement ; `vue_carte.gd` montre ce dessin à la place de `carte_monde.png`, avec les marques de cire et d'encre de `marques_parchemin.gd`. Un nouveau bâtiment sous `Chateau` ou un nouvel arbre `Tree*` apparaît donc tout seul. Réglages : `carte_parchemin.json` ; petits dessins : `outils/textures_carte.py`. Ligne au journal : `[carte] parchemin dessiné : `. Test : `test_carte_parchemin.gd`.
- Style de l'interface, carte d'essai (`themes_interface`, `theme_interface.gd`) : « Fer et parchemin » par défaut ; trois autres dans Échap > Options ; choix gardé dans `user://reglages.cfg`, section `interface`. Un script ou une scène ne fabrique pas son fond : il demande un aspect par son nom avec `theme_type_variation` (`Fenetre`, `Titre`, `Rubrique`, `BarreVie`, `LigneObjet`…). Son aspect d'origine est dans `commun.tres`, celui de chaque style dans les `.tres` à côté (écrits par `outils/generer_themes.gd`, images par `outils/textures_fer.py`). Une fenêtre qui peut avoir son papier à elle appelle `ThemeInterface.habiller(panneau, "journal")`. Liste des styles : `themes_interface.json`. Test : `test_themes_interface.gd`.
- Boutique à deux onglets (`boutique_a_onglets`, `boutique_onglets.gd`) : Acheter et Vendre. Même base que la fenêtre de Maëlle, `liste_par_emplacement.gd` : colonnes par emplacement, pièce portée en face, fond plein. Clic droit sur le sac : vendre, ou protéger de la vente (cadenas) ; dans le sac, Maj + clic droit fait la même chose. « Tout vendre » laisse les potions, les outils, ce qui est protégé et l'arme à reprendre après la longue-vue, et tout se rachète (`tout_vendre`).
- Caméra dos à un mur (`camera_dos_au_mur`, réservé à cette carte, `camera_rig.gd`, valeurs `camera_*` de `reglages.json`) : au lieu d'entrer dans la tête du héros, elle monte au-dessus de lui et regarde plus bas. Sans effet en vol ni quand un autre script tient la caméra.
- Une seule fenêtre à la fois (`une_seule_fenetre`, dans `main.gd`) : parler ferme le profil, le sac, la carte, le coffre.
- Coffres (clic droit ou `F`) : 70 % d'équipement, jamais deux de suite sans. En haut de chaque tour du dôme, un coffre d'une autre sorte (système `coffres_des_tours`, réservé à cette carte ; `sortes` de `coffres.json`) : toujours un équipement. Il ne s'ouvre pas d'un autre étage.
- Aussi : barre d'objets (`Alt` + `1` à `6`), rachat chez les marchands, animations et sensation d'impact (`animations.json`), obstacles invisibles retirés, vent en vol, corps des boss gardés jusqu'à la fouille (`corps_boss.gd` ; durée de corps à 0 dans leurs données).
- Ambiance spatiale (nœud `Ambiance`, valeurs dans `ambiance.json`) : ciel, lumière, matières du sol et du château, et dôme violet entre quatre tours (`TourNord`, `TourEst`, `TourSud`, `TourOuest`). Le groupe `dome_magique` donne le dôme : `eteindre_pan("Nord")` et `rallumer_pan("Nord")`. Les matières sont partagées avec la carte de jeu : `ambiance_matieres.gd` les remet comme avant en quittant la carte.
- Ombres légères (carte d'essai, système `ombres_legeres`) : le soleil dessine ses ombres sur 2048 pixels au lieu de 4096 (`ambiance.json`, « ombres »), toujours jusqu'à 70 m. Les deux autres cartes gardent 4096.
- Reflets du ciel (`reflets_du_ciel`, carte d'essai seulement) : le métal reflète un dégradé fixe, calculé une seule fois ; l'eau et le Néant n'en reflètent rien. Coût : 0,16 ms par image. Réglages : `ciel.reflet` dans `ambiance.json`, provisoires (#252).
- Étoiles rondes (carte d'essai, système `etoiles_rondes`) : le ciel spatial dessine lui-même ses étoiles vives (`ambiance_ciel.gdshader`), sur une Voie lactée sans étoiles (`voie_lactee.webp`). Jeanzantest garde `etoiles.webp`.
- Des cascades tombent de trois îles dans le lac et la rivière.
- Haute lande froide (carte d'essai, système `nature_lande`, `nature.gd`, `nature.json`) : pins, sapins, arbres morts et rochers réalistes dessinés à la place des anciens. Les corps qui bloquent, le bois et la pierre ne changent pas. Trois niveaux de détail selon la distance, un `MultiMesh` par modèle et par niveau ; au loin, deux panneaux croisés jusqu'au bout de la carte. Les gros rochers ont une version à 150 triangles au-delà de 45 m. L'ombre vient d'une silhouette pleine (`_ombre`), à moins de 40 m seulement. `arbres.gd` reste le seul accès à un arbre : il lit la fiche (`dessin_nature`) que `nature.gd` laisse sur le corps.
- Sol et herbe de la lande (carte d'essai, système `sol_lande`, `sol_lande.gd`, `sol_lande.json`) : seul le dessin du sol change, pas le relief. L'herbe est un tapis de touffes qui suit la vue ; `assets/nature/masque.png` (un point par mètre) dit où il n'y en a pas. Une annonce posée au sol la couche : `call_group("herbe_lande", "coucher", centre, rayon, duree)` ; une flamme la noircit avec `bruler`. L'eau (`eau_lande.gdshader`, lacs et rivières) : rides de vent sans houle, sombre avec la profondeur ; elle garde son maillage, donc sa hauteur.
- Îles volantes en vraie roche (carte d'essai, système `iles_realistes`, `iles_realistes.json`) : le dessin seul change, l'ancien maillage reste la forme que l'on touche.
- Attaques des gardiens des îles en relief (système `zones_en_relief`, réservé à la carte d'essai) : le sol se fend et se soulève là où le coup va porter, puis un cratère, une onde, une gerbe ou des sillons selon l'attaque ; la matière de chaque monstre est dans `gardiens_iles.json`. Ailleurs, la zone rouge reste.
- Objets, coffres et mannequins réalistes (carte d'essai, système `objets_realistes`, `objets_realistes.json`) : les deux autres cartes gardent les anciens modèles.
- Fluidité (carte d'essai) : `gestes_lointains` fait avancer moins souvent les gestes des personnages loin de la caméra, `particules_hors_de_vue` cache les feux que personne ne voit. Sur les trois cartes : les ennemis au repos, les postes vides, l'abri du héros, les éclats d'os et le butin à portée ne sont plus calculés soixante fois par seconde ; aucune distance, aucun délai, aucun dégât ne change.
- Longue-vue, un outil de MJ donné à chaque partie (système `longue_vue`, réglages `longue_vue.json`) : prise en main à la place de l'arme, elle permet de voler (`Espace`, `Maj`) et de viser un point (clic droit maintenu : tout le jeu est alors en pause, comme dans le chat) pour envoyer une remarque avec sa capture (clic gauche). Ni coup ni sort avec elle.
- Donjon ouvert (système `donjon_ouvert`) : tourné de -90°, porte face à l'entrée du château, salle, escalier, trappe, toit avec un tremplin. `donjon_ouvert.gd`, sur la base commune `batiment_ouvert.gd`, perce le modèle au chargement (`decoupe_maillage.gd`) ; murs, marches et collisions sont dans `scenes/donjon_ouvert.tscn`, à déplacer dans Godot. Le coffre personnel (`Essais/CoffrePersonnel` d'`essai.tscn`) est au repère `PlaceCoffrePersonnel`. Les ennemis n'entrent pas : joueur dedans ou sur le toit, ils rentrent chez eux (`porte()`, lu par `ennemi.gd` et `vagues.gd`). L'image de la carte, commune, montre encore le perron au sud.
- Tour de guet ouverte (système `tour_ouverte`, `tour_ouverte.gd`, `scenes/tour_ouverte.tscn`) : salle ronde, escalier en colimaçon calculé par `escalier_colimacon.gd`, sommet plat. Mêmes règles que le donjon pour les ennemis.
- Tours du dôme ouvertes (système `tours_du_dome`, `tour_du_dome.gd`, une seule scène `scenes/tour_du_dome.tscn` pour les quatre) : posées par `dome_magique.gd`. La porte orange du modèle devient le battant, l'escalier monte à 33,6 m, le cristal est aminci pour qu'on tourne autour. Les ennemis montent sur le perron, mais n'entrent pas. De l'intérieur, les coups du héros ne les blessent pas non plus (`abri_sans_tirs` dans la scène, lu par `coup_donne.gd`) ; au donjon et à la tour de guet, si. Avec `tours_du_nord` (réservé à cette carte), le modèle, la porte, les torches et les matières viennent de `ambiance.json` (`tour_du_nord`) ; la tour est fabriquée par `outils/chateau_nord/dome.py`. `batiment_ouvert.gd` remplace seulement le dessin de l'intérieur (métadonnée `interieur`), jamais les collisions.
- Les ennemis entrent dans ces six bâtiments (système `ennemis_dans_les_tours`, réservé à cette carte) : les trois lignes au-dessus ne valent plus que pour les gros (`laisse_entrer()`), ou pour tous si le système est éteint. `batiment_ouvert.gd` donne à chaque intérieur sa petite carte des chemins, reliée à la grande par la porte (`ouvrir_batiment()` de `navigation_ennemis.gd`). Ils forcent une porte fermée en 2 s (`porte_battante.gd`). Une vague arrive devant la porte (`_ou_arriver()` de `vagues.gd`).
- Portes qui s'ouvrent (`porte_battante.gd`, `scenes/porte_battante.tscn`) : `F` ouvre et referme, au donjon, à la tour de guet et aux tours du dôme. `F` y suit l'ordre commun de `touche_fouiller.gd`. Un clic droit bref fait comme `F` sur tout ce qui entre dans son `GROUPE` (coffre personnel, portes, canon). Les textes à portée viennent de `ToucheFouiller.invite()` : « Clic droit : … » sur la carte d'essai (`textes_clic_droit`), « F : … » sur la carte de jeu. `test_clic_droit_partout.gd` échoue si on en oublie un.
- Boss final (système `boss_final`, éteint) : le récit et les règles sont dans [`BOSS_FINAL.md`](./BOSS_FINAL.md). `scripts/boss_final/ossature/combat_final.gd` décide de tout l'enchaînement ; les plateformes, les fantômes et le vrai Sorcier se branchent tout seuls dès que leur scène existe (`LISEZMOI.md` du même dossier). Règles partagées : `scripts/boss_final/commun/`. Nombres : `scripts/bdd/data/boss_final/`. Commandes d'essai, sans perte ni sauvegarde : `/phase`, `/plateforme`, `/element`, `/chrono`. `combat_joueur.gd` signale chaque coup porté (`coup_porte`).
- Vagues (`vagues.gd`, `vagues.json`) : chaque vague ajoute 10 % de vie et 5 % de dégâts, cinq fois moins après la vague 20, sans plafond (`Vagues.renfort()`, donné à l'ennemi par `renforcer()`). Un squelette de vague ne garde que 35 % de son coup (`part_du_coup`, avec l'équipement de référence), car ils frappent à plusieurs. Toutes les dix vagues, des boss à la place des squelettes : la même hausse, comptée depuis la vague 10. Plus la vague est dure, plus un squelette donne d'expérience et de butin (`Vagues.gain_en_plus()`, système `recompenses_des_vagues`, réservé à la carte d'essai) : rien en plus à la vague 1, +50 % dès la vague 20 (`gain_en_plus_max`). Les boss de vague ne donnent rien de plus. Essai éteint (`vagues_solides`, F1, réservé à la carte d'essai) : 7 ennemis au plus, dont des chevaliers morts et un golem d'os (`renforts_vague.gd`, liste `renforts_vague`), qui attaquent chacun leur tour (`tours_de_frappe.gd`).
- Météorites (système `meteorites`, `meteorites.json`) : `meteorites.gd` choisit quand et où (toutes les 90 s sur la carte d'essai, à l'écart du départ et du château, ou `/meteorite`), `meteorite.gd` décide du choc (zone annoncée 2,5 s, 25 % de la vie, recul), `meteorite_vue.gd` montre la chute et le cratère, sans collision. `bousculade.gd` : le recul, commun au héros et aux ennemis.
- Lieux vivants (`scripts/lieux/`, réglages `data/lieux_vivants/<id>.json`) : des endroits où il se passe quelque chose, avec ou sans le joueur. `lieu_vivant.gd` est la base commune : place lue dans les données, étapes qui s'enchaînent, engagement (gagné, perdu, quitté), état gardé dans la partie, commande `/lieu`. Un lieu de plus : un script qui l'étend, une scène, un fichier de réglages, un système.
- Le retour du sorcier (système `lieu_sorcier`, éteint en attendant le portail en relief de #503) : `retour_du_sorcier.gd` le fait revenir dans la foudre, ouvrir son portail et partir. Le portail mène aux mondes nommés dans `lieux_vivants/sorcier.json` (clé `mondes`, noms de `mondes.json`), l'un après l'autre ; le voyage est à `mondes/passage_monde.gd`. Premier monde : `arene_vide` (`outils/arene_vide.py`). Un boss s'y branche au repère `Boss` ; `retenir()` et `liberer()` éteignent et rallument le retour.
- Géants des vagues (système `geants_vague`, `geants_vague.gd`, réglages `geants_vague.json`) : dès la vague 3, chaque vague a 4 chances sur 10 d'amener un éléphant ou un infernal, à la place de quatre petits. Passe par le signal `vague_preparee` ; `Vagues.faire_arriver()` dit comment il vient (de loin et là où il a la place, ou par une météorite). Sans place pour l'éléphant, les petits reviennent. `/geant` en impose un à la prochaine vague. Avec les vagues du château (`assauts`), il vient à côté des paquets : `geant_du_chateau.gd`.
- Infernal (`infernal.gd`, qui étend `ennemi.gd` ; `infernal_vue.gd` ; fiche `infernal` de `pnjs.json`) : il sort du cratère d'une météorite (`/infernal`). Coup annoncé 1,3 s devant lui, chaleur qui brûle qui reste collé, rien ne l'interrompt. Une carte en met dans ses vagues avec `renforts_vague`, `"arrivee": "meteorite"` et `ou` ([exemple](./scripts/README_donnees.md)), ou au hasard (`geants_vague`). `apparition.gd` crée un ennemi avec la scène de sa fiche. Infernal ou éléphant entre la caméra et le héros : on voit au travers (`geant_transparent.gd`, enfant de leur scène ; `geant_transparence` de `reglages.json`).
- Rochers à pousser (système `rochers_roulants`, réservé à la carte d'essai, `rochers_roulants.json`) : `rocher_roulant.gd` est un vrai corps physique de Godot (RigidBody3D), figé tant qu'on ne le frappe pas ; il écrase tout le monde, couche les arbres (`renverser()` dans `bucheron.gd`), fissure les murs cassables et rebondit sur les gros. `rocher_roulant_vue.gd` montre la poussière et le sillon, `rochers_roulants.gd` pose les quatre rochers et les remet à leur place. `/rocher`, `/rocher ici`.
- Canon (`canon.gd`, `scenes/canon.tscn`, nœud `Essais/Canon`, réglages `canon.json`) au sommet de la tour de guet : clic droit ou `F` pour entrer, la souris vise, clic gauche pour partir. La courbe montrée et le vol viennent de `vol_plane.gd` (`prevoir()`, `tirer()`). Barrière de l'escalier des îles fermée : un tir vers les îles, ou qui les frôle, est refusé, et y planer quand même tue (barrière de foudre, ci-dessus).
- Piqué (système `pique`, dans `vol_plane.gd`, réglages `vol.json`) : en vol plané, avancer en regardant vers le bas (dès 25°) descend et accélère, vers le haut remonte en dépensant la vitesse. La jauge (`barre_vitesse.gd`, sous la mana) est la vitesse au-dessus de 20 m/s. On regagne au plus 70 % de la hauteur descendue : pas de vol infini. Le vol de combat ne change pas.
- Dégâts de chute (système `degats_de_chute`, `degats_de_chute.gd`) : sur la carte d'essai, la règle du game designer, choisie aussi par l'utilisateur : rien jusqu'à 10 m, puis 8 % de la vie maximale par mètre, donc la mort à partir de 22,5 m. Le vol ne blesse jamais (`VolPlane.actif()`), même s'il s'arrête contre un mur ; une voile fermée par le joueur, si. Tout nouveau moyen de voler passe par `VolPlane`. Chaque carte peut avoir sa règle (réglages `chute_*`, `chute_moins_pct` d'un objet) ; un geste qui rattrape une chute appelle `se_rattraper()`. Les ennemis, sauf les boss : réglage `chute_ennemis`, 0 partout (rien) ; 1 leur applique la même règle. Un ennemi tué ainsi compte comme tué par le joueur ; hors de la carte, il meurt et son corps revient au dernier sol touché, pour le butin.
- Terminal de test : `Entrée`, puis `/aide`, `/vague 5`, `/kill`, `/immortel` (la vie s'arrête à 1) ou `/print` (`/p`) ; `F3` : capture commentée ; le jeu est en pause pendant la saisie ; onglets privés avec « + », seul le premier va à l'assistant ([détail](./scripts/README_debug.md)). `F1` ou `/systeme` allume et éteint chaque système.
- Liste des essais (`F2`, à droite de l'écran, `liste_a_tester.gd`) : elle se coche seule quand l'essai est fait, ou d'un clic. Avec `--terminal`, elle montre ce qu'il y a à tester (`messages/a_tester.jsonl`), sinon les fiches jouables ([détail](./scripts/README_debug.md)).
- Porte de l'assistant (système `actions_essai`, réservé à cette carte) : avec `--terminal`, l'assistant lit et change la partie ouverte, par un serveur MCP ([mode d'emploi](./outils/porte_mcp/LISEZMOI.md)). `porte_mcp.gd` reçoit, `actions_essai.gd` agit. Les mêmes actions s'écrivent au chat (`/heros`, `/objet_donner`, `/teleporter`…) : une action de plus s'ajoute par `Commandes.ajouter()` (`commandes_terminal.gd`), nulle part ailleurs.

Limites connues : Cethiel n'atteint pas un joueur perché sur l'escalier ou les îles ; la durée de 2 minutes contre lui est un calcul, pas une mesure.

### Les terres du Nord : la nouvelle grande carte, en essai

`scenes/mondes/nord.tscn` hérite de la carte d'essai : mêmes systèmes, mêmes réglages, sans copie. Tout ce qui lui est propre est dans des données (`scripts/bdd/data/mondes/`, mode d'emploi : `LISEZMOI.md` ; relief : `outils/mondes/README.md`).

- 1024 x 1024 m, en cercle autour du lac. Le départ est sur une colline au sud ; le lac est à 20 s de course, une région à chaque horizon. 112 m autour du lac restent sans arbre, pour les combats de dragons.
- La forteresse et la gare n'ont pas bougé. Le reste de la carte d'essai s'est déplacé par groupes (`lieux.json`, genre `groupe`) : `Monde.ici(point)` traduit une ancienne place.
- `carte_monde.gd` retire l'ancien terrain et ses ennemis, puis construit : `terrain_monde.gd` (sol, eau, bords), `decor_monde.gd` (arbres et rochers), `poser_lieux.gd` (lieux).
- Les 97 ennemis sont dans `postes_ennemis.json` du monde, sans hauteur : ils se posent sur le sol.
- `troupeau.gd` : la harde du lac fuit le héros, et s'en va dès qu'un boss se bat à moins de 170 m.
- `voie.json` : une voie ferrée de ceinture et sept arrêts, tracés et terrassés. Il n'y a encore ni rails ni train.
- `Navigation.chemin()` s'arrête après 4096 polygones : assez pour un ennemi. Pour un trajet d'un bout à l'autre, `chemin_complet()`.
- Test : `test_carte_nord.gd`. Il ouvre aussi les trois autres cartes, pour prouver qu'elles ne changent pas.

### Jeanzantest : chevalier, elfe et magicien ([#239](https://github.com/Chakapif/mon-jeu/issues/239))

Toute la carte d'essai (vague 10, sorcier, îles, Cethiel), plus quatre systèmes : `styles`, `ameliorations`, `assauts` (les vagues du château) et `touche_5_etourdi`. Ses réglages sont dans `scripts/bdd/data/jeanzantest/`, appliqués par-dessus ceux de l'essai (`"reglages": "essai+jeanzantest"` dans `cartes.gd`). Chiffres provisoires dans `styles.json`, `ameliorations.json` et `capacites.json`.

- Ce qu'elle garde à elle, éteint ou remis à ses valeurs dans `jeanzantest/` : butin sans niveau, quatre emplacements d'équipement, sac rangé tout seul, mort qui laisse l'or, les potions et les quêtes, potions à nombre fixe, sans attente pour celle de vie, tireurs à 12 m, pas d'entraide, pas d'arbalétriers dans les vagues, vagues sans hausse de force (celle du niveau du héros suffit), ni règle des dégâts ni vie en secondes, coups des gardiens d'avant (`gardiens_degats_part` dans `styles.json`), liste de Gaspard à elle, coffres sans objet forcé, tremplin du donjon à 12 m, plusieurs fenêtres ouvertes à la fois, foule qui bloque le héros, attaque 1 sur sa seule cible, vol plané sans piqué, pas de longue-vue, textes « F : ... », ni pioche ni qualités d'outils ni construction, Gaspard seul marchand avec sa boutique d'avant, sans « Tout vendre », pas de chiffres de dégâts à l'écran (sauf sur le mannequin), ni dégâts de chute, ni retour automatique sous la carte, ni gros rochers (`gros_rochers`), ni objets à lancer ni potions en plus, ni maître d'armes, ni caractéristiques sur les objets, ni murs qui se cassent, tours du dôme fermées, îles fermées dont la foudre ne tue pas (`iles_fermees_tuent`), Maëlle reste à sa place. Les corps de boss ne laissent qu'épée et hache comme armes ; les gardiens, le butin d'un ennemi ordinaire (`gardien.gd`). Un nouveau réglage de l'essai s'y applique tant qu'elle ne dit pas autre chose.
- Elle a le pointeur de souris dessiné (`curseur`, issue #241 : épée sur un ennemi, main sur ce qui se fouille, gantelet ailleurs, `test_curseur.gd`), l'ambiance spatiale, le dôme et ses quatre tours, le canon, le clic droit bref qui ouvre comme `F`, le donjon et la tour ouverts, et le coffre personnel : ce qu'on y range survit à la mort, qui prend le reste de l'équipement (`test_coffre_jeanzantest.gd`).
- `styles.gd` : la tenue du torse fait le style, l'arme fait les coups. Tout se déduit de ce qu'on porte ; `valeur()` donne un chiffre avec tenue et cartes, `barre()` les six touches, `recharge()` l'attente d'un sort.
- Toujours six sorts au niveau 10, avec toute arme et toute tenue (`sorts` dans `styles.json`, vérifié sur les 420 mélanges par `test_six_sorts.gd`). L'arme donne ceux des niveaux 1, 2 et 10, coup ultime compris (touches 1, 2, 6), la tenue ceux des niveaux 4, 6 et 8 (touches 3, 4, 5). Un bâton avec une cape d'elfe finit donc par la pluie de météores.
- Sans tenue, il reste les trois sorts de l'arme. Les mains vides comptent comme une arme de mêlée.

| Niveau | Touche | Chevalier | Elfe | Magicien |
|---|---|---|---|---|
| 1 | 1 | Coup simple | Tir puissant (arc), Tir lourd (arbalète, `tir_rapide`) | Boule de feu |
| 2 | 2 | Coup brutal | Tir multiple | Baiser de dragon |
| 4 | 3 | Charge | Bond de géant | Téléportation |
| 6 | 4 | Lancer de hache | Coup de dague | Tourbillon |
| 8 | 5 | Lever de bouclier, ou Parade sans bouclier | Esquive | Bouclier magique |
| 10 | 6 | Géant | Pluie de flèches | Pluie de météores |

- Aucun appui perdu (`URGENTS`, `combat_joueur.gd`) : charge, bond, esquive, téléportation, bulle, tourbillon et Baiser de dragon coupent une préparation, passent pendant la fin d'un geste, et attendent qu'un coup déjà payé ait porté. Le bouclier se lève tout de suite, et le coup payé porte quand même.
- Étourdi, seule la touche 5 part (esquive, lever de bouclier, parade ou bouclier magique), si elle est prête et payée, et elle relève aussitôt : système `touche_5_etourdi`, allumé ici seulement. Tapées moins de 0,8 s après le coup de patte de Cethiel, l'esquive et la bulle finissent avant le feu : il faut sortir de la zone rouge. La parade, plus courte, demande d'attendre plus longtemps. Le lever de bouclier couvre tout (`test_bulle.gd`).
- L'arbalète est lente et lourde : 150 de base toutes les 2 s. L'arc est l'arme rapide.
- Un sort appris s'annonce une seule fois, sauf le coup de base d'une arme : bandeau de 5 s et case qui brille (`annonce_sort.gd`). Les sorts déjà annoncés sont dans la partie enregistrée (`sorts_vus`).
- Tir multiple : une flèche sur la cible et sur chaque ennemi à 15 m d'elle, 30 au plus. Bond de géant : 10 m de haut, descente lente, attaques permises. Coup de dague : plus fort avec la meilleure dague portée ou rangée dans le sac. Esquive : 3 s intouchable, à travers la foule.
- Baiser de dragon (`baiser_dragon`, à l'essai, remplace la foudre ici seulement) : un souffle de feu en éventail (teinte : `couleur` dans `capacites.json`), 17 m, 30° de chaque côté et au moins 1,5 m de chaque côté juste devant lui, là où regarde la caméra. 300 dégâts au niveau 10 à chacun, sonné 2 s, 6 s de recharge, 25 de mana. Il part sans cible, en courant et en l'air. Ni à travers un mur, ni à 4 m de dénivelé. Dragons et gardiens : blessés, jamais sonnés. Tests : `test_magicien.gd`.
- Boule de feu : ici, bouger ou sauter ne l'annule plus (`annulee_en_bougeant` dans `jeanzantest/capacites.json`) et il ne ralentit pas. Seul un étourdissement l'annule, ou un sort urgent. Le haut du corps prépare, les jambes courent (`prepare_en_bougeant()`). Si sa cible est derrière lui, il regarde où il court et ne se tourne qu'en lançant.
- Pluie de météores (`ultimes.gd`) : un cercle de 7 m de rayon, à 12 m devant le héros. Un mur plus proche l'arrête à son pied : le dessin et les météores restent du côté du héros, et ceux que le mur cache ne prennent rien. Compte comme un mur ce qui dépasse 3 m de haut et 1,8 m de large. Rien ne l'arrête en vol de combat. Tests : `test_meteores_mur.gd`.
- Tourbillon (`tourbillon.gd`) : attire et sonne les squelettes à 10 m, reste où il s'est ouvert, sans effet sur les dragons et les gardiens.
- Cape d'elfe et robe de magicien : leur couleur compte (`tenues_en_couleur`, `test_tenues_en_couleur.gd`). De 15 à 25 % de vitesse pour la cape, de mana et de préparation en moins pour la robe, comme l'anneau et le livre. Le double saut est le même en blanc. Avec toute arme, les trois sorts de la robe (téléportation, tourbillon, bouclier magique) ont 0, 4, 8, 11 ou 15 % d'attente en moins selon sa couleur (`attente_de_ses_sorts`, `Styles.part_du_sort()`), multipliés par ceux de l'anneau. Seule la boule de feu a une préparation.
- Flèche dorée : avec la cape et un arc ou une arbalète, une flèche sur cinq en blanc, sur trois en orange, fait le double de dégâts (`fleche_doree`). Le tir multiple et la pluie de flèches ne comptent pas.
- Rythme : deux fois plus de squelettes par niveau qu'avant, 90 pour le niveau 10.
- Pas plus de `sons_par_image` sons situés à la fois (`reglages.json`, 6 ici, sans limite ailleurs) : trente coups portés ensemble en demandaient 90 et figeaient l'image.
- Bonus de set (`set_complet()` : la tenue et une arme du même style). Le chevalier fait +50 % aux dragons et aux gardiens (`contre`), et survit à une attaque mortelle de dragon (`encaisse`, `encaisse.gd`) : elle prend la moitié de sa vie maximale, puis les suivantes ne touchent plus pendant 1,5 s. Le mur de feu tue toujours. À moitié de sa vie ou moins, il meurt. À l'écran : bord rouge, héros qui clignote en doré, texte qui dit de se soigner, sous les barres de boss.
- Lever de bouclier (touche 5) : chevalier seulement, avec un vrai bouclier, à partir du niveau 8 ; 4 s levé, 40 s entre deux levées (`blocage` dans `jeanzantest/capacites.json`, la recharge part quand il se baisse).
- Parade (touche 5) : la cuirasse sans vrai bouclier, avec toutes les armes. 2 s au lieu de 4, même niveau, même coût, et une seule recharge pour les deux (`sans_bouclier` dans `styles.json`, `Styles.meme_recharge()`). Le mur de feu la traverse, comme le bouclier levé.
- Jauge du coup ultime : elle suit l'arme, comme lui, avec toute tenue. Épée, hache et dague la remplissent dans la foule et par le coup simple, arc, arbalète et bâton par les dégâts, en part de la vie de l'ennemi. La vie de Cethiel n'est comptée qu'en partie (`vie_comptee_max`) : seul contre lui, 31 s pour le chevalier, environ 1 minute pour l'elfe et le magicien. Une meilleure arme les rapproche sans les faire passer devant : 50 s au moins en violet, 40 s en orange (`secondes_min`). Même règle pour tout dragon aussi énorme, aucune pour les autres ennemis. Changer de tenue la vide et arrête le coup ultime. Changer d'arme aussi, seulement si le coup ultime n'est plus le même.
- Armure (`armure` dans `styles.json`) : l'équipement complet arrête 45, 50, 55, 60 ou 65 % des coups selon la couleur. La cuirasse en apporte 60 %, le casque et le bouclier 20 % chacun, et les parts s'ajoutent. Avec les cartes, 75 % au plus. Les points d'armure de `objets.json` ne servent plus ici.
- Contre les dragons, set complet : chevalier × 1,5 (gardiens aussi), magicien × 1,25, elfe × 1,1 (`contre`). Le facteur est lu au départ du coup (`Styles.contre()`) et compté une seule fois en touchant, explosions comprises (`force_contre()`).
- Main gauche (emplacement interne `bouclier`) : un bouclier, le livre du magicien (plus d'expérience) ou l'anneau elfique (coup ultime et recharge de toutes les touches en moins de temps, tir automatique de l'arc compris : `Styles.recharge()`). Un seul à la fois. De commun à légendaire : 15, 17, 19, 22 ou 25 %, et 5 points de plus avec la robe pour le livre, avec la cape pour l'anneau. Le taux suit la tenue du moment (`accessoires` dans `styles.json`). Mettre ou ôter l'anneau, ou changer la couleur de la robe, en pleine recharge ne compte que pour le temps où c'est porté (`etirer_les_recharges()`, `etirer_chaque_recharge()`, `test_recharges.gd`).
- Gaspard (`jeanzantest/marchand.json`) : 2 ou 3 objets verts différents à 1 or chacun (`equipements`), des potions, sa hache, et une tenue à partir du niveau 10, d'un autre style que celle portée. Son équipement se partage en trois parts égales, chevalier, elfe et magicien (`stock`, `test_butin_trois_parts.gd`). Ni légendaire, ni blanc, ni bleu, ni violet. Ce qu'il donne pour un objet vendu ne change pas. Sous le sac, un bouton vend d'un clic tout l'équipement blanc (système `vendre_les_blancs`, `test_vendre_les_blancs.gd`) : jamais ce qui est porté, ni les couleurs, potions, outils et ressources, ni la dague dont se sert le coup de dague de l'elfe (`Styles.dague_du_sac()`).
- Messages de butin plus petits : écriture de 16 au lieu de 24, 3 lignes au plus au lieu de 6, toujours 3 s (`messages_butin_*` dans `jeanzantest/reglages.json`).
- Un objet blanc trouvé sur un corps ou dans un coffre se change en pièces, au prix de vente de Gaspard, si le héros porte le même objet dans une meilleure couleur (système `blancs_en_or`, `Butin.ne_vaut_que_l_or()`). Un objet différent se garde toujours : un chapeau vert ne mange plus une couronne blanche, ni un arc vert une arbalète blanche. Jamais un cadeau, un achat ou un objet repris au coffre ou au sol (`test_blancs_en_or.gd`).
- Couronne et chapeau : 5, 6, 8, 11 ou 15 % selon la couleur (`coiffes` dans `styles.json`). Avec n'importe quelle tenue, la couronne fait courir plus vite, le chapeau donne du critique (une chance de faire le double de dégâts). Avec la leur, autant de dégâts en plus : à l'arc avec la cape, magiques avec la robe (`Styles.avec_sa_tenue()`, la seule condition). Aucune coiffe ne doit être inutile, même avec une épée.
- Critique : le tirage est celui de `coup_donne.gd`, une fois par ennemi touché, sans allumer les six caractéristiques (`Personnage.definir_critique()`). La flèche dorée fait déjà le double et n'est jamais critique (`critiquable` dans `projectile.gd`). Un critique écrit son chiffre en doré au-dessus de l'ennemi, les autres coups n'écrivent rien (`test_coiffes.gd`).
- Toutes les coiffes se voient avec toutes les tenues ; le chapeau est agrandi sur une autre tête que celle du magicien.
- `pouvoirs.gd`, `ultimes.gd`, `hache_volante.gd` : les sorts de chaque classe, la jauge et les coups ultimes. Posés sous `CombatJoueur` seulement si `styles` est allumé.
- La charge fait 14 m en 0,5 s, montées comprises, et passe devant un coup en cours ; `elan_charge.gd` en donne l'allure (corps penché, poussière, image qui s'ouvre).
- La bulle du magicien (touche 5) rend invincible à tout pendant 3 s, attaques imparables comprises, et laisse traverser le mur de feu ; elle clignote pendant la dernière seconde. Protection en un seul endroit : `protege` dans `personnage.gd`.
- Sauter évite les zones au sol des dragons : au-dessus de 2,5 m (un double saut), ni le piqué du dragon vert, ni ses flaques, ni les météorites de Cethiel ne touchent (`hauteur_des_zones_m` dans `styles.json`). La foudre et les autres attaques, si.
- Le mur de feu du dragon vert brûle, monte et bloque jusqu'à 2 m, au lieu de 8 (`mur_de_feu_hauteur_m` dans `jeanzantest/reglages.json`). Sur du plat, un saut simple ne passe pas ; un double saut parti de 5 à 7,5 m avant le feu, ou le bond de l'elfe, passe. En descente, un saut simple parti de plus haut que le feu peut passer ; en forte montée, même un double saut peut brûler. Tests : `test_sauter_les_zones.gd`, `test_bande_de_feu.gd`.
- Squelettes plus nombreux : groupes de 3 à 5, 165 au lieu de 80 (`renforts_ennemis.json`, écrit par `outils/renforcer_les_groupes.gd`). Plus durs : vie et dégâts suivent le niveau du héros, jamais son arme, et sont fixés à l'apparition (`ennemis` dans `styles.json`). Beaucoup plus costauds depuis le 28/12 : deux fois plus de vie à partir du niveau 22 (879 à la vague 5), et des coups 1,5 fois plus forts dès le niveau 1. Entre les deux, leur vie monte petit à petit : 105 au niveau 1, soit six coups de dague rouillée. En vague, la force des coups vient de `danger` (`assauts.json`), pas de `styles.json` : changer les deux ensemble. La Brute, neuf fois la vie d'un squelette, suit. Cethiel, le dragon vert et les gardiens n'en dépendent pas.
- Foule fluide : l'écart entre ennemis se calcule par cases (`voisinage.gd`), jamais en comparant chacun à tous. Le corps d'un squelette est dessiné en un seul maillage, ses gestes ne calculent que les os visibles (`corps_reuni.gd`) ; les morceaux d'origine restent, cachés, pour voler à sa mort. La zone rouge d'une pluie glisse avec le héros et n'est redessinée que vingt fois par seconde (`ultimes.gd`). Ne pas ajouter de boucle « tous contre tous » dans `ennemi.gd`.
- Trois à quatre fois plus de squelettes par vague depuis le 28/12 : 36 à la vague 1, un cinquième de plus à chaque vague, 155 à la 9 (`vagues` dans `assauts.json`). 72 au plus en même temps (`maximum_vivants`) : au-delà, le jeu passe sous 90 images par seconde. Les autres attendent qu'il y ait de la place, par groupes entiers. Expérience et or d'une vague inchangés : chacun en donne moins (`part_de_recompense`). Moins de tenues dans les premières vagues, choix gardé le 28/12 : 0,46 en moyenne à la vague 1 au lieu de 0,96, 1,44 au lieu de 1,92 à la 5, autant qu'avant à la 9. Toujours huit attaquants à la fois, une Brute aux vagues 3, 7 et 8, deux à la 9.
- Trois chemins à la fois depuis le 29/12 : à chaque départ, un petit groupe par le nord, un par le sud, un par l'ouest, 8 squelettes au plus par groupe (`groupes` dans `assauts.json`). La table `vagues` ne donne que les nombres par sorte et `duree_s`, du premier groupe à la porte jusqu'au dernier : `composition()` (`assaut.gd`) fait les groupes et partage chaque sorte entre les trois chemins. Les groupes d'un même départ arrivent l'un après l'autre, chacun part un peu plus loin (`recul_m`). La route fait 9 m de large, avec 2,5 m entre voisins (`marche`), sauf à la porte. Ils voient le héros à 22 m, sinon ceux des deux autres chemins passeraient sans s'arrêter. Une phrase de Luthien ne cite ni nombre ni route : `{nombre}` et `{route}`.
- Vagues plus dures depuis le 29/12 : les coups font 1,5 fois plus mal jusqu'à la vague 5, puis de moins en moins : 1,43, 1,35, 1,28 et 1,2 fois à la 9 (`danger`, `secondes`), 18 % de la vie au plus pour un coup ordinaire (`coup_max`). Le coup de la Brute suivi d'un coup ordinaire ne tue donc pas un héros à pleine vie. Le château tient 45 s contre 18 squelettes ou plus dans la cour, plus longtemps contre moins (`chateau`).
- La Brute lève sa hache 1,5 s au-dessus d'une zone rouge, puis enlève 80 % de la vie maximale à qui y est encore, sans compter l'armure (`speciaux`, `coup` dans `assauts.json` ; `coup_de_brute.gd`, `test_brute.gd`). Bouclier, parade, bulle, esquive et double saut l'évitent ; la charge et le Géant l'affaiblissent. Les coups reçus ne l'arrêtent pas. Une seule Brute à la fois lève sa hache. Elle n'attend pas son tour derrière les huit attaquants, et personne d'autre ne touche quand elle retombe.
- `ameliorations.gd`, `ecran_choix.gd` : une carte tous les `niveaux_par_choix` niveaux. Une carte d'un autre style dort, elle n'est pas perdue.
- Une carte de niveau n'interrompt jamais le combat : `compteur_cartes.gd` dit combien attendent, `R` ou un clic en ouvre une, `Échap` la garde pour plus tard avec les mêmes trois propositions. Celle offerte par Luthien (`offrir_choix()`) s'ouvre tout de suite (`test_compteur_cartes.gd`).
- `tenues.gd`, `recompense_quete.gd` : trouver sa tenue, récompense de Luthien.
- Les vagues du château (`assauts`, `vagues_chateau.gd`, chiffres dans `assauts.json`) remplacent ici `vagues.gd` et la quête des dix squelettes. Luthien (Maëlle ailleurs) lance chaque vague quand on l'accepte, jusqu'à la dixième, le combat de Cethiel. La foule marche vers la porte ; dans la cour, elle abîme le château. Château tombé ou héros mort : écran de fin, puis on repart à la vague 1. Quitter en pleine vague la reprend telle quelle. Où en est la partie : `assaut.gd` ; la force des coups : `danger_des_vagues.gd` (`test_vagues_chateau.gd`, `test_assaut.gd`, `test_quitter_la_vague.gd`).
- `styles`, `ameliorations`, `blancs_en_or`, `vendre_les_blancs`, `assauts` et `touche_5_etourdi` n'existent que sur Jeanzantest (`systemes_reserves.json`) : ailleurs, ni F1 ni `/systeme` ne les montrent.
- `apparence_heros.gd` : le héros prend l'allure de sa tenue ; le squelette et les animations restent ceux de `Knight.glb`.
- Seul l'arc tire sans appuyer (`armes_automatiques`). La vie du dragon ne suit plus l'arme : bien s'équiper raccourcit le combat.
- Butin des squelettes et des gardiens des îles en trois parts égales, chevalier, elfe et magicien, quel que soit l'ennemi (`armures` de `jeanzantest/butin.json`, `test_butin_trois_parts.gd`). Avant, il laissait surtout son épée ou sa hache. Les tenues et les coffres aussi : une tenue trouvée peut être celle qu'on porte, et en vague elle suit `part_de_recompense`. La première, au niveau 4, reste sûre et d'un autre style ; Luthien et Gaspard n'ont pas changé.
- Potions : un squelette sur quinze (`categories` de `jeanzantest/butin.json`) ; les coffres, 30 %.
- Potion de mana (`rend_les_sorts` dans `jeanzantest/objets.json`) : tous les sorts reviennent d'un coup, sauf la touche 5 (`survie`) et le coup ultime, et elle rend 600 de mana. Elle se boit même le mana plein, et se refuse si rien n'est à recharger ; le coup de base seul ne compte pas. 20 s entre deux (`attente_s`), gardées à la mort et dans la partie enregistrée. Ni l'anneau ni la tenue n'y changent rien, et la potion de vie ne les partage pas (`test_recharges.gd`).
- Info-bulle d'un sort : une phrase (`explication` dans `capacites.json`), les dégâts, le coût et la recharge du moment. Fond presque opaque pour toutes celles du jeu (`theme_des_infobulles()`, `grille_sac.gd`). Seulement avec les styles.
- La jauge du coup ultime se cache quand un panneau du groupe `panneaux` est ouvert (journal, sac, profil, boutique, coffre).
- Dégâts par seconde mesurés sur un mannequin (niveau 10, armes communes, sans carte ni coup ultime) : épée 287, arc 200, arbalète 239, bâton 228. Arc et arbalète : sans le tir multiple ni la dague.
- Chaque combat contre Cethiel laisse une ligne `[partie]` : gagné ou perdu, style, arme, niveau, durée, part du temps à portée d'épée, cartes, et l'attaque qui a tué (`evenement_manche.gd`).
- Le butin de Cethiel et du dragon vert : un objet chacun, en trois parts égales, chevalier, elfe et magicien, orange une fois sur dix, sinon trois bleus pour un violet (`boss` et `raretes_boss` de `jeanzantest/butin.json`, `Butin.du_boss()`, `test_butin_boss.gd`). Les deux sont vides sur les autres cartes, où chaque boss garde les siens.
- Pour essayer, dans le terminal : `/style guerrier`, `/style elfe legendaire`, `/style mage`, `/niveau 8`, `/ulti` (à partir du niveau 10), `/vague 10`.

### Monde commun (`scenes/main.tscn`, script `main.gd`)

Lumière et ciel, `SpawnPoint` (0, 1, 0), `Player`, le terrain, le château, les décors et forêts, `Hud`, `Minimap`, `Carte`, `Dialogue`, `Pnjs` (Maëlle), `Ennemis` (les quatre squelettes de la porte) et `BulleEnnemis`.

`main.gd` relie l'interface au joueur et lance l'écran « Chargement… » (`prechauffage.gd`), qui fait un tour de caméra pour éviter un gel en jeu.

Sorti de la carte (`hors_carte.gd`, système `hors_carte`, allumé sur toutes les cartes) : sous -30 m, le héros revient au départ sans rien perdre, un ennemi à son poste. Seule la hauteur compte : tout nouveau lieu sous le terrain doit rester au-dessus de `hors_carte_y`. Une carte qui préfère le dernier sol touché met `hors_carte_dernier_sol` à 1 dans ses réglages.

### Joueur

`player.gd` (saut 7,5, gravité 18 ; vitesses par carte : joueur 5 m/s et squelettes 3,5 m/s sur la carte de jeu, 10 et 7 sur la carte d'essai ; 2,5 m/s avec Maj, recul à 65 %). Le héros a un **cap** (`cap`, `devant()`, `tourner()`), indépendant de la caméra. Seul le nœud `Knight` tourne : il suit le cap, sauf pendant une attaque, où il regarde l'ennemi. `camera_rig.gd` : caméra et souris comme dans WoW, zoom de 2 à 8 m, retour derrière le héros quand il se déplace. L'appui est lu dans `_unhandled_input` (un clic sur l'interface ne tourne pas la caméra), le mouvement et le relâchement dans `_input`, pour que la souris ne reste jamais capturée. Sous `souris_seuil_rotation_px` pixels (`reglages.json`), c'est un clic : le curseur ne bouge pas. Au-delà, la vue tourne et le curseur revient à l'endroit de l'appui. L'interpolation physique est activée : un nœud déplacé hors de la physique doit la couper, et toute téléportation appelle `reset_physics_interpolation()`. Carte d'essai (système `deplacements_fins`, [détail](./scripts/README_donnees.md)) : `bassin_course.gd`, un `SkeletonModifier3D`, tourne les jambes vers la marche après l'arbre d'animation ; `get_bone_global_pose()` donne la pose d'avant cette correction, un `BoneAttachment3D` la pose affichée.

Les calques de collision sont nommés dans `scripts/calques.gd` : décor, personnages, arbres, zones de clic. La caméra ne bute que sur le décor ; les tirs, les vues et les corps butent aussi sur les arbres. `fondu_arbres.gd` efface ce qui, d'un arbre, cache le joueur.

Sous `Player` : vie et mana, `Regeneration` (après 5 s sans perte, +5 par seconde ; sur la carte d'essai, barre de mana pleine en 20 s, et en 100 s pendant le combat ; vitesses dans `reglages.json`), `RetourAuSpawn` (à 0 PV, retour au départ sans rien perdre), `CombatJoueur`, `Progression`, `Ciblage`.

La classe est « MJ », une classe de test : 100 PV (1000 sur la carte d'essai), 1000 de mana, six capacités. La seule ressource est la mana.

Vol de combat (`scenes/tremplin_combat.tscn`, pour la carte d'essai) : 10 s de vol libre (Espace monte, X descend), attaques permises sauf le dash. La descente qui suit se pilote avec les mêmes touches, attaques comprises ; sans touche, le joueur revient à 15 m de la cible de `VolPlane.definir_point_de_chute` (reprise après 1 s sans touche) ; près du sol, il est écarté de l'eau et des îles, bords compris ; retenu plus de 5 s en l'air (`retenu_max_s`), il est ramené au sol. Un message le dit sur la carte de jeu seulement (`retenu_message_s` dans `reglages.json`). Le dragon volant reste blessable jusqu'à l'atterrissage. Réglages : `scripts/bdd/data/vol.json`.

### Ennemis

- Décrits dans `scripts/bdd/data/pnjs.json` (famille `squelette`, sept variantes, dont trois tireurs).
- Éléphant de guerre (`elephant.gd`, système `elephants_guerre`, carte d'essai) : lent à tourner, il annonce un couloir rouge, charge en ligne droite, bouscule le héros et les ennemis, puis reste sonné. Deux archers dans sa nacelle (`archer_porte.gd`, `equipage` de sa fiche) tirent pendant qu'il marche ; s'il meurt, ils tombent avec lui et continuent à pied. Un seul, derrière le château ; postes dans `elephants_guerre.json`. Carte d'essai, système `elephant_sauvage` : corps de bête de guerre (0 A.D., CC-BY-SA), sonné 6 s contre un mur, sans étoiles (`elephant_sauvage_vue.gd`, clé `sauvage` de sa fiche).
- Gobelin voleur (`voleur.gd`, `gobelin_voleur.gd`, système `gobelin_voleur`, carte d'essai) : dans une vague sur quatre, il prend l'objet le plus cher du sac (ni verrouillé, ni porté, ni de quête) et fuit de terrier en terrier. Tué, il le rend ; échappé, Gaspard le revend à moitié prix. L'objet volé n'est noté qu'à une place, `Joueur.larcin` (`larcin.gd`), écrite dans la sauvegarde. `/voleur`.
- Murs qui se cassent (`mur_cassable.gd`, système `murs_cassables`, carte d'essai) : un pan droit prend trois coups, puis une brèche s'ouvre et les ennemis y passent. Un seul mur d'essai, à part ; ceux du château tiennent. Refait au chargement de la carte, rien dans la sauvegarde. `/mur`, `/mur reparer`.
- Château qui se casse et se répare (`chateau_cassable.gd`, système `chateau_cassable`, réservé à la carte d'essai, éteint pour l'instant) : les sept pans droits, trois portes (`porte_du_chateau.gd` : la grande à l'entrée, une plus petite dans le mur nord et une dans le mur sud ; clic droit : ouvrir, fermer), la cloche de la cour. Réparer : clic droit hors combat, 5 pierres par coup reçu (15 pour une brèche), 5 bûches pour la grande porte, 3 pour une petite. Dégâts dans la partie. `/porte`, `/porte reparer`.
- 80 au total (165 sur Jeanzantest) : 4 à la porte du château (`main.tscn`) et 76 dans `postes_ennemis.json`, calculés par `outils/placer_ennemis.gd` (réglages : `placement_ennemis.json`).
- Ils n'existent dans la scène que près du joueur (`bulle_ennemis.gd`, rayons dans `bulle_monde.gd`).
- Ils contournent les obstacles (`navigation_ennemis.gd`, carte calculée à chaque lancement ; l'eau n'en est pas un), rentrent à leur poste s'ils s'en éloignent trop, et réapparaissent après leur mort.
- Sur la carte d'essai (système `chemins_ennemis`, `route_ennemi.gd`) : route refaite seulement si le joueur a bougé, devancée quand il court, et abandonnée quand aucune ne mène à lui (tour, toit, rocher haut). `outils/balayer_chemins.gd` dit où ils se coincent : à relancer après un changement de décor.

### Sons

L'autoload `Sons` (`sons.gd`, évènements écoutés par `sons_jeu.gd`) lit `scripts/bdd/data/sons.json` : changer un son, c'est changer une ligne. F9 coupe le son ; les réglages vont dans `user://reglages.cfg`.

### Données et interface

Suivi des quêtes (système `suivi_quetes`, carte d'essai) : à gauche, sous la mana, trois au plus, avec le compte de chaque objectif (`suivi_quetes.gd`).

Barre d'objets (système `barre_objets`, carte d'essai) : au-dessus des sorts, 6 cases remplies en glissant depuis le sac, `Alt` + `1` à `6`. Son contenu est dans `joueur.gd` (sauvegardé) ; l'usage passe par `butin_joueur.utiliser`, et par `lancer_objets.utiliser` pour ce qui se lance.

Objets à lancer (système `objets_a_lancer`, carte d'essai) : un objet se lance s'il a un champ `lancer` dans `objets.json` (effet, rayon, durées) ; un objet de plus est une ligne, sans code, tant que son effet existe. `lancer_objets.gd` décide, `objet_lance.gd` calcule la cloche (la même pour l'aperçu et pour le vol), `effet_objet.gd` agit par `explosion.gd` et `controles_ennemi.gd`, `effets_objets.gd` montre.

Chiffres de dégâts (système `chiffres_degats`, toutes les cartes, `chiffres_degats.gd`, `chiffres_degats.json`) : les dégâts vraiment faits s'écrivent au-dessus de l'ennemi, sur l'écran et non dans le monde, donc à la même taille de loin. Trois sortes (coup automatique, sort, coup qui tue ou très gros), un mot quand rien ne passe, des coups rapprochés additionnés. Le coup qui tue écrit la vie qui restait ; sur la carte d'essai, toute sa force (système `coup_mortel_entier`, réservé à elle). Une réserve de 48 chiffres : un coup ne crée aucun nœud. Taille : `chiffres_degats.json`, ou `F1` sur la carte d'essai.

Barres de boss (`barre_boss.gd`) : à plusieurs, elles se rangent l'une sous l'autre. Un texte du haut de l'écran reste dessous s'il est dans le groupe `sous_les_barres_boss`.

Pendant la recharge d’une capacité, un voile sombre se retire en tournant sur sa case, avec le temps restant par-dessus ; le coût reste affiché.

Barre de sorts : sur la carte d'essai (système `deplacer_sorts`), un sort se glisse d'une case à l'autre et les deux s'échangent ; la touche reste à la case. L'ordre est dans `carnet_sorts.gd`, donc dans la partie sauvegardée.

Arbre de talents (système `arbre_talents`, réservé à la carte d'essai par `systemes_reserves.json`) : bouton « Talents » en bas à droite ou touche N. Un point par niveau, trois branches réveillées par la tenue portée au torse (cuirasse, cape, robe) et une partie commune. Tout est dans `data/talents.json` ; les règles dans `talents.gd`, l'écran dans `panneau_talents.gd`. Une capacité se lit par `Joueur.capacite(id)`, jamais directement dans le catalogue : sinon les talents sont oubliés. `"pret": false` : montré « Bientôt », sans effet. Une partie d'avant l'arbre perd les sorts qui s'y apprennent : une ligne à l'ouverture dit combien de points placer (`annonce_talents.gd`), et la case de chaque sort perdu dit comment le reprendre (`case_talent.gd`).

Sorts de l'arbre (carte d'essai, `sorts_talents.gd`, posé sous `CombatJoueur`) : charge, téléportation, bouclier magique, roulade arrière, soin. Trois talents changent la façon de s'en servir (`permet` dans `talents.json`) : Pas de côté, Fonceur, Souplesse. Ce qu'on voit est dans `signes_talents.gd`. La course, l'arrivée et la protection sont partagées avec `pouvoirs.gd` (Jeanzantest) : `course_de_charge.gd`, `arrivee_teleportation.gd`, `protection_totale.gd`. La charge et la téléportation s'arrêtent au bord d'un vide. Pendant le combat final, le bouclier magique n'arrête qu'un coup, ni la fin du temps ni une chute (`Punitions.CHUTES`). Un coup évité de justesse se reconnaît à un seul endroit : `coup_evite.gd`.

Maître d'armes (système `maitre_d_armes`, carte d'essai, `scenes/maitre_d_armes.tscn`) : trois arbres enregistrés (`arbres_enregistres` dans `data/talents.json`), un seul utilisé à la fois. Chaque point mis s'enregistre tout seul. Les arbres sont dans le `compte` de la sauvegarde : ils survivent à la mort, et les points se remettent à chaque niveau. Mettre un point est libre partout ; en reprendre un ou changer d'arbre se fait gratuitement chez Roland. Système éteint : tout se reprend partout, rien ne s'enregistre.

Voir [`scripts/README_donnees.md`](./scripts/README_donnees.md) (modèle, quêtes, sauvegarde) et [`scripts/bdd/README.md`](./scripts/bdd/README.md) (catalogue JSON, ajouter un monstre). Contenu de jeu : `classes`, `capacites`, `talents`, `niveaux`, `pnjs`, `quetes`, `ciblage`, `sons`, `objets`, `raretes`, `butin`, `marchand`, `reputation`. Les tables `objets_essai`, `sorts`, `dialogues` et `pnjs_essai` sont des données d'essai générées.

Ces données sont celles de la carte de jeu ; `data/essai/` ne contient que ce qui diffère sur la carte d'essai ([règle des deux cartes](./scenes/essais/LISEZMOI.md)).

Les autres fichiers de `data/` règlent chacun un seul système (`vagues`, `vol`, `canon`, `ambiance`…) ; `systemes.json` dit lesquels sont allumés. Une faute dans une table n'écarte que son entrée et s'affiche en jeu (règles dans `scripts/bdd/schemas/`).

### Sauvegarde, butin, marchand

- `sauvegarde.gd` écrit tout seul un fichier par carte : `user://sauvegarde_jeu.json` (jeu), `user://sauvegarde.json` (essai, la partie d'avant les deux cartes) et `user://sauvegarde_jeanzantest.json` ; coupée en `--headless` et avec `--scenario=`.
- Sac et coffre personnel : deux `Inventaire`, montrés par `grille_sac.gd` (glisser-déposer de Godot). Le coffre (`coffre_personnel.gd`, `fenetre_coffre.gd`) vit dans la partie `compte` de la sauvegarde : il survit à une partie effacée ([détail](./scripts/README_donnees.md)).
- Objets jetés : `Sauvegarde.au_sol`, dans la partie, écrite avec le sac. `objets_au_sol.gd` hérite de `butin_joueur.gd` pour le ramassage.
- Butin : `butin.gd`, `butin_joueur.gd`, réglages `butin.json` et `raretes.json`. Un objet se note `epee`, `epee:rare` ou `epee:rare:25` (niveau 25), `epee:rare:25:force` avec les caractéristiques. Pour donner un équipement au joueur : `Butin.creer_objet(joueur, id, rarete)`. Tout ce qui s'équipe : `Catalogue.lister_equipements()`, ou la liste `equipements` dans les données ; une pièce ajoutée à `objets.json` y entre toute seule.
- Un numéro par objet (carte d'essai, `numeros_d_objets`) : `exemplaires.gd` suit chaque objet qui ne s'empile pas, dans un registre à côté de la sauvegarde. Il lit les quantités, ne les change jamais. Tout nouveau mouvement d'objet appelle `Debug.noter_objet` ([détail](./scripts/README_donnees.md)).
- Cadeaux de départ (arc, arbalète, hache de bûcheron, pioche : `fournis` dans `butin.json`) : donnés une fois par partie, notés dans `Joueur.cadeaux`. Gaspard a toujours une hache et une pioche (`toujours` dans `marchand.json`).
- Marchand : `marchand.gd`, `fenetre_marchand.gd` (`boutique_onglets.gd` en hérite sur la carte d'essai), réglages `marchand.json` et `reputation.json`.
- Conception (provisoire) : [`docs/conception/2026-12-26-butin-marchands.md`](./docs/conception/2026-12-26-butin-marchands.md).

### Terrain et carte

Grille de 201 × 201 sommets tous les 2,5 m, eau à −0,6 m, lac autour de (100, −105). La source est `outils/terrain_source.csv` + `outils/terrain_modifications.json` : voir [`outils/README_terrain.md`](./outils/README_terrain.md), qui explique aussi la carte du monde.

### scenes/chateau.tscn (15 StaticBody3D)

**Enceinte 1.7a (12 StaticBody3D) — positions à ne pas toucher :**
| Nœud | Position | Rot Y |
|---|---|---|
| Corner_NW | (60, 0, -30) | 180° |
| Corner_NE | (120, 0, -30) | 90° |
| Corner_SW | (60, 0, 30) | −90° |
| Corner_SE | (120, 0, 30) | 0° |
| Mur_Nord_1 | (80, 0, -30) | 0° |
| Mur_Nord_2 | (100, 0, -30) | 0° |
| Mur_Sud_1 | (80, 0, 30) | 0° |
| Mur_Sud_2 | (100, 0, 30) | 0° |
| Mur_Est_1 | (120, 0, -10) | 90° |
| Mur_Est_2 | (120, 0, 10) | 90° |
| Mur_Ouest | (60, 0, 10) | 90° |
| Porte_Ouest | (60, 0, -10) | 90° |

Les collisions suivent le mur visible à hauteur d'homme (#86, accord de `Chakapif`) : formes simples de Godot (boîtes et cylindres), pas la taille totale du modèle, qui déborde en haut. Courtines : 1,88 m d'épaisseur (z ±0,94), contreforts 3,25 m de côté. Ouverture de la porte : **3,0 m** (z ∈ [−11,5, −8,5]). Cour intérieure : x ∈ [60,94, 119,06], z ∈ [−29,06, 29,06], hors contreforts.

**Objets 1.7b (3 StaticBody3D) — positions à ne pas toucher :**
| Nœud | Position | Mesh offset Y | Collisions |
|---|---|---|---|
| Donjon (castle) | (105, 0, 0) | 0.25685 | socle 13,14 m, corps 12,2 m, 4 tourelles, perron, entrée, parties hautes en surplomb ; percé et tourné au chargement sur la carte d'essai |
| Tour_Guet (watchtower) | (70, 0, 16) | 0.25685 | 2 cylindres (rayons 4,3 et 4,77, centre à z −4,03), porche, entrée ; percée au chargement sur la carte d'essai |
| Puits (well) | (70, 0, -20) | 0.01796 | 2 cylindres (rayons 2,22 et 3,03), 2 montants |

### Décors et forêts
- `decors.tscn` : 6 décors autour du spawn (2 arbres à l'échelle ×2, 2 rochers et 2 buissons).
- `decors_forest.tscn` : 50 arbres (`Tree_01`…`Tree_50`) avec collision, couronne d'environ 8 à 29 m, échelle ×2.
- `forest_far.tscn` : 6 `MultiMeshInstance3D` × 75 = **450 arbres** avec 450 `StaticBody3D` (`TreeFar_001`…`450`), couronne 30 à 80 m, échelles 2,00 à 2,74. Les maillages sont copiés dans la scène. **L'ordre du fichier fait la correspondance** arbre ↔ collision (piège 17).
- Zones interdites : aucun houppier dans x ∈ [51, 129] et z ∈ [−39, 39], couloir spawn → porte dégagé. 6 arbres ont été repoussés pour ça (`762d2ca`).
- `decors_collines.tscn` : 200 rochers et buissons en MultiMesh, **sans collision**. Un rocher reste volontairement à moitié dans l'eau (`f37b041`).

---

### Rien d'invisible ne bloque (réglage `obstacles_visibles`, carte d'essai)
`obstacles_visibles.gd` règle au chargement : collision des troncs au rayon affiché, objets de moins de 0,6 m franchissables, héros qui glisse au lieu de se figer (`floor_block_on_wall`). Les scènes du décor ne changent pas. Contrôle : `test_obstacles.gd`.

## Modèles KayKit : ce qu'il faut savoir

- `Knight.glb` n'a aucune animation : elles sont copiées depuis d'autres `.glb` (voir [`assets/README_assets.md`](./assets/README_assets.md)). Personnages et squelettes partagent le squelette `Rig_Medium`.
- Les packs Adventurers et Medieval n'ont pas la même échelle : d'où le château agrandi dix fois.
- Deux packs servent peu : `character-animations` (131 animations, quelques-unes jouées sur la carte d'essai) et `medieval-hexagon` (161 modèles de village, à agrandir dix fois aussi ; les tours du dôme en viennent). Voir [`assets/README_assets.md`](./assets/README_assets.md).

### Forest Nature Pack (`res://assets/kaykit/forest/Assets/gltf/`)
- Arbres : `Tree_1_A_Color1`, `Tree_2_A_Color1`, `Tree_3_A_Color1`, `Tree_4_A_Color1`, `Tree_Bare_1_A_Color1`, `Tree_Bare_2_A_Color1`
- Rochers : `Rock_1_A_Color1` (0.58 m), `Rock_2_A_Color1` (0.216 m), `Rock_3_A_Color1`
- Buissons : `Bush_1_A_Color1` (0.27 m), `Bush_2_A_Color1`, `Bush_3_A_Color1` (1.03 m), `Bush_4_A_Color1`
- Herbe : `Grass_1_A_Color1`, `Grass_2_A_Color1`
- Format `.gltf` (avec `.bin` et textures séparés)

### Medieval Builder Pack (`res://assets/kaykit/medieval/`)
- **`.gltf.glb`** = extension réelle `.glb`, Godot importe comme scène
- `Models/objects/gltf/` (30 objets) : `wall_straight`, `wall_corner`, `wall_gate`, `wall_gate_closed`, `watchtower`, `castle`, `well`, `house`, `mill`, `market`, `barracks`, `bridge`, `bridge_roofed`, `lumbermill`, `mine`, `watermill`, `archeryrange`, `farm_plot`, `forest`, `mountain`, `wall_hexCornerA/B`
- `Models/tiles/square/gltf/` (68 tuiles 2×2×1 m) : `square_forest`, `square_rock`, `square_sand`, `square_water`, `*_roadA–E`, `*_waterInnerCorner`, `*_waterOuterCorner`, `*_waterStraight`, variantes `_detail`, `_empty`, `_noSides`
- **Mesures natives (échelle 1) connues** : `wall_straight` 2×1.15×0.53 m (base Y=0), `wall_corner` 1.38×1.15×1.38 m, `wall_gate` 2×1.15×0.53 m, `castle` 1.81×2.53×1.85 m (base Y=−0.026), `watchtower` 0.97×1.98×1.71 m (base Y=−0.026), `well` 1.02×0.74×1.02 m (base Y=−0.002)
- **Bande beige de `roadB` ≈ 0.35 m** sur 2 m de large → sentier trop fin pour un usage "chemin"
- **Ne pas utiliser** : `tiles/hex`. Les copies `fbx`, `obj` et `dae` ont été retirées (même modèle en glTF) ; trois pièces qui n'existent qu'en `obj` sont dans `Models/objects/pieces/`

## Pièges connus

1. **Touches** : passer par les actions de la table d'entrées (`Input.is_action_pressed`), définies en codes physiques. Jamais `is_key_pressed`. J, M et 1 à 6 sont lues par leur code physique dans `scripts/hud.gd`.
2. **KayKit orienté +Z** : `atan2(direction.x, direction.z)` OK. Si marche à reculons → `decalage_orientation = PI`.
3. **Animations séparées** : pas dans `Knight.glb` ; chargées depuis d'autres `.glb` et redirigées vers son `Skeleton3D`. Depuis les squelettes, retirer les pistes des os absents.
   Où est une main ou la tête du héros **que l'on voit** : `HerosVisible.pose(squelette, os)`, pas `get_bone_global_pose` ; une arme s'accroche toujours à `handslot.r` du chevalier.
4. **SpringArm3D** : le joueur doit rester exclu (`add_excluded_object`, déjà fait).
5. **`Player` ne tourne jamais** : seul `Knight.rotation.y`. W suit `cap` dans `player.gd`, pas la caméra : un test qui tourne `CameraPivot` à la main doit appeler `aligner_le_heros()` avant d'avancer.
6. **`.gltf.glb`** : extension réelle `.glb`, Godot importe comme scène.
7. **Saut** : `player.gd` ne remet pas `velocity.y = 0` dans l'image où le saut démarre. Garder cet ordre.
8. **Scènes `.tscn`** : Godot ne les recharge pas tout seul. Fermer Godot avant de les modifier à l'extérieur, sinon un Ctrl+S écrase le changement.
9. **Échelle KayKit** : Adventurers et Medieval à échelles natives incompatibles (chevalier 2.54 m vs mur 1.15 m) → château scalé ×10.
10. **Tuiles Medieval = 2×2 m, pas 4×4** : bande beige 0.35 m → pas un chemin.
11. **Forêt jusqu'à 28,9 m du spawn** : château à 90 m (emprise x 56 → 124). **Ne pas déplacer le château sans vérifier.**
12. **Le terrain fait 500 × 500 m**, avec des murs invisibles à ±245 m.
13. **Ne pas ressortir les anciens générateurs `_tmp_terrain_*` de l'historique** : ils écraseraient le terrain actuel. Utiliser `outils/`.
14. **`Transform3D` dans les `.tscn` se sérialise PAR LIGNES**, pas par colonnes : `(x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z, o.x, o.y, o.z)`. Écrire une matrice par colonnes donne une caméra qui regarde le ciel. Le `buffer` d'un MultiMesh suit la même logique : 12 floats par instance = 3 lignes de 4, donc `origine.y` est à l'indice **7**, pas 10.
15. **Une contrainte de placement doit porter sur le HOUPPIER, pas sur le centre.** Les zones interdites de 1.8a n'ont été testées que sur les centres ; après ×1.2 puis ×2, 7 houppiers étaient entrés dans la zone du château. Rayon de houppier = demi-emprise horizontale de l'AABB du modèle × échelle (1,33 à 5,11 m aujourd'hui).
16. **Le maillage d'un arbre descend SOUS son origine** (AABB `pos.y` = −0,26 à −0,37 à l'échelle 1, donc −0,52 à −1,01 m à l'échelle ×2). C'est pour ça que l'enfoncement de 0,25 m suffit sur les pentes : le tronc est enterré de 0,77 à 1,26 m alors que le dénivelé sur l'empreinte du tronc atteint au plus 0,61 m. **Ne pas « corriger » un faux problème de flottement sans mesurer l'AABB.**
17. **`forest_far.tscn` : MultiMesh et StaticBody3D doivent rester en phase.** La correspondance est l'ordre du fichier (instance *k* ↔ `TreeFar_{k+1:03d}`). Toute modification de position doit toucher les deux, sinon la collision ne sera plus là où l'arbre se voit.
18. **Ne pas supprimer les `.gdignore`** qui restent, surtout celui de `banque/` : ils évitent des imports inutiles.
19. **Worktree neuf** : lancer `godot --headless --import --path .` avant toute mesure, sinon des scènes manquent au chargement.
20. **Génération du terrain stable** : deux lancements de `generer_terrain.gd` donnent des fichiers identiques. Un `git diff` après génération signale un vrai changement.
21. **Pente maximale 45°** : au-delà le joueur ne peut plus marcher. La rivière est déjà près de cette limite au coin nord.

## Décisions à ne pas défaire

- Modèles tout faits, aucun modèle 3D généré ; icônes toutes faites. KayKit sur la carte de jeu ; la carte d'essai prend aussi d'autres modèles libres (Quaternius, dragons), chacun noté dans [`assets/CREDITS.md`](./assets/CREDITS.md).
- Une seule ressource, la mana, jusqu'aux vraies classes (issue #7).
- Niveau maximum 60.
- Données en dictionnaires chargés depuis du JSON (`scripts/bdd/`).
- Houppiers des arbres lointains qui se traversent : assumé.

## Fichiers à ne pas modifier sans demande

- Les 15 `StaticBody3D` de `scenes/chateau.tscn`
- `scenes/decors.tscn` et `scenes/decors_forest.tscn` (positions validées)
- `scenes/terrain.tscn` et les `terrain_*.res` (passer par `outils/`)
- `scenes/forest_far.tscn` : jamais une position sans le `TreeFar_*` correspondant
- Les `.gdignore` et les modèles KayKit

## Outils de debug

Inactifs sans `--debug` : journal de partie, journal de combat (`combat_<date>.jsonl` : chaque coup, chaque point de vie, chaque sort lancé, prêt ou refusé), une fiche par ennemi avec toute son histoire (`mobs_<date>.jsonl`, `debug_historique.gd`), pilotage du jeu et banc d'essai. `outils/lire_partie.py` les résume. Voir [`scripts/README_debug.md`](./scripts/README_debug.md).

Un nouvel essai laisse une trace dans le journal, et sa fiche dit laquelle (champ `trace`).

Toujours écrites au journal normal de Godot, les lignes `[partie]` : les étapes du dragon, et chaque objet gagné ou perdu avec d'où il vient (`journal_objets.gd`).

## Tenir ce fichier à jour

Un changement de structure, de position, d'échelle ou de décision se reporte ici. Relire le `.tscn` ou le `.gd` avant d'écrire un chiffre. Une information ne vit qu'à un endroit : ailleurs, mettre un lien.
