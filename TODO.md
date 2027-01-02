# À faire

Relevé technique du 2 janvier 2027 sur `main` à `57c05b01f`. La [feuille de route](ROADMAP.md) fixe les objectifs. Les décisions de conception restent dans les [issues](https://github.com/Chakapif/mon-jeu/issues). Les priorités suivantes sont proposées d’après les risques pour la partie, le chargement et la maintenance. Une case ouverte indique ce qu’il reste à établir.

## Priorités techniques

### 1. Démarrage et conservation des parties

- [ ] **Grand Siège, appel sur un objet absent.** Un journal du lancement direct de [grand_siege.tscn](scenes/mondes/grand_siege.tscn) sans fenêtre sur 300 images signale `Nonexistent function 'suivre' in base 'Nil'` dans [acte1b.gd, ligne 80](scripts/histoire_acte1b/acte1b.gd#L80). [La racine du siège](scripts/grand_siege/carte.gd) appelle le parent. [main.gd](scripts/main.gd#L173) installe le module si `histoire` est actif. Hors de l’essai, le module demande sa suppression différée avant de désactiver la physique. Une image de physique avant cette suppression pourrait atteindre `phare.suivre()` sans phare initialisé. C’est une piste. Distinguer le lancement direct, l’ouverture autonome depuis l’accueil et la [visite depuis l’essai](docs/architecture.md#quatre-transitions-à-distinguer). À la clôture, préciser les trajets concernés, l’absence d’appel invalide et la conservation du fichier d’origine au retour de visite.
- [ ] **Ancienne partie de version c.** Le signalement 038185 concerne un niveau 60 et 20 talents sur l’essai. La vie maximale passe de 7 200 à 8 280 à la réouverture. [test_talents_rouverts.gd](scripts/test_talents_rouverts.gd) sérialise en mémoire des personnages actuels de niveaux 8 et 40. Il ne couvre pas cette ancienne sauvegarde. Sur une copie privée, comparer vie de base, bonus d’équipement, effet du bisou et talents avant et après [relecture](scripts/README_donnees.md). L’écart avant multiplicateur de 1,2 correspondrait à 900 points. Garder cette hypothèse séparée de la valeur observée.

### 2. Temps de chargement et fluidité

- [ ] **Apparition du navire sur l’essai.** [Cinq blocages de 624 à 1 542 ms](docs/performances.md#apparition-du-navire) coïncident avec la demande du modèle et de ses fichiers, à chaque passage. Comparer la première arrivée et les suivantes, en séparant la lecture du modèle de la création du pont. Si la lecture domine, évaluer sa préparation dès l’annonce. Vérifier que l’attente ne se déplace pas simplement au début de l’annonce.
- [ ] **Retour du siège.** Jusqu’à 18 s de gel signalées sur la version e du 31 décembre. Séparer chargement, reconstruction du catalogue, navigation, installation du décor et première image qui accepte les commandes. Comparer à froid puis à chaud sur le même matériel. L’objectif de [pré-alpha](docs/PRE_ALPHA_FINIE.md) limite une interruption à 5 s.
- [ ] **Catalogue.** Les journaux donnent 434 ms et 292 ms pour un seuil interne de 250 ms. Compter les relectures et leur durée sur un seul aller-retour avant de désigner la cause du gel. Voir le [détail des mesures](docs/performances.md) et les [seuils de stockage](scripts/bdd/ECHELLE.md).
- [ ] **Qualité au premier lancement.** Le [classement par défaut](docs/rendu.md#rendu-résolution-et-qualité) place dans `forte` une carte graphique ancienne dont il ne connaît pas le nom. Confirmer les réglages réellement choisis au premier lancement de l’export sur une carte à faible mémoire vidéo. Conserver les préférences des profils existants.
- [ ] **Jeanzantest.** Isoler l’alerte de fermeture sur huit instances encore enregistrées. Comparer la mémoire et le nombre d’objets après chaque cycle accueil → partie → accueil. Vérifier si les valeurs se stabilisent une fois les caches remplis. Une alerte de sortie isolée ne démontre pas une fuite.
- [ ] **Coût de fond de la carte d’essai.** La carte graphique y prend [26 ms hors du Nord, contre 16 sur Jeanzantest](docs/performances.md#deux-régimes-sur-la-carte-dessai) avec moins de pixels. Dans une même vue, éteindre un par un les systèmes que seul l’essai allume, et noter ce que chacun coûte.
- [ ] **Pays du Nord.** Un pas de physique y coûte 8 ms au lieu de 4, avec autant d’ennemis. Mesurer sans les collisions détaillées des lieux, puis avec des formes simples.
- [ ] **Carte d’essai.** Distinguer le temps de collecte de la géométrie, celui de calcul des chemins et le coût d’affichage. Pour les ralentissements en foule, conserver la même vue et la même densité avant de comparer les images lentes et la fréquence moyenne.

### 3. Doublons et maintenance

- [ ] Supprimer à terme les doubles déclarations JSON de `commande` et `muraille` en conservant la valeur effective. Les [deux paires ont actuellement des valeurs identiques](docs/doublons.md).
- [ ] Comparer les trois versions de `_fermer_les_autres()` à la coordination déjà assurée par `main.gd`. Documenter les exceptions de chaque fenêtre avant toute mise en commun.
- [ ] Examiner en premier les cinq modèles du village. Avant de réunir deux chemins, relever les scènes et fichiers JSON qui les nomment, les réglages d’import, les textures, les crédits et les dépendances du paquet. Le [relevé des copies](docs/doublons.md) donne une limite théorique sur disque, sans gain de performances démontré.

## Fiches de suivi conservées

Les résultats d’origine de ces fiches concernent leurs anciens chantiers. Pour reprendre une vérification, noter le commit de `main`, la carte, le type de lancement et le résultat. Une fusion ne suffit pas à valider une impression visuelle.

- Reprise et réinitialisation · [Cethiel au réveil](TODO/cethiel-au-reveil.md) · [Redémarrage de Jeanzantest](TODO/restart-a-verifier.md)
- Progression et affichage · [Étapes 7 et 8](TODO/etape-8-a-verifier.md) · [Cartes à couleurs](TODO/cartes-couleurs-a-verifier.md) · [Lueur de la dague](TODO/lueur-dague-a-verifier.md)
- Créatures et collisions · [Sortie de terre](TODO/ennemis-sortent-de-terre-a-verifier.md)

## Petits défauts connus

Autres signalements du 31 décembre sur la version e, carte d’essai sauf mention. Leur présence dans la révision actuelle reste à confirmer. Les deux signalements sur les sauvegardes et les changements de carte apparaissent dans les priorités ci-dessus.

- [ ] Quête 5 : le navire fantôme glisse sur l'herbe, à l'ouest des arbres ; il lui manque une mer
- [ ] Une vague ou les dragons peuvent arriver au milieu d'une scène de l'histoire (quêtes 4, 6, 7 et 13)
- [ ] Quête 13 : le combat contre Cethiel peut durer dix minutes, cinq sont voulues
- [ ] Quête 8 : dans la cour de Garm, le repère montre encore les ruines au lieu de Garm
- [ ] Église noire : la pluie tombe dans la nef, à travers le toit
- [ ] Début de l'histoire : deux titres s'écrivent l'un sur l'autre
- [ ] La longue-vue en main range l'arme : on ne peut plus attaquer, et rien ne le dit (V la range)
- [ ] Métiers : cinq os tombent par terre comme une image plate
- [ ] Fin de la quête 1 : un clic droit sur Maëlle pendant qu'elle marche n'a rien fait, une fois
- [ ] Portes du château : deux ferrures toutes noires, sans matière
- [ ] Combat final : l'orbe du Sorcier est coupé à plat par le sol
- [ ] Muraille : un ou deux pans écroulés à faire, avec une vraie pièce cassée
- [ ] Îles volantes : les gardiens tombent trop vite au bâton et trop lentement à l'épée au niveau 1 ; monter les six îles prend un peu trop longtemps
- [ ] Roi du tumulus : son coup « fendre » enlève 42 % de la vie au lieu de 45
- [ ] Dragons : pendant leur duel, Vorndrak est parfois caché par le décor
- [ ] Arène de la galerie : un poste d'ennemis est trop près de la gare
- [ ] Combat final, le Griffon : un joueur maladroit gagne trop souvent
- [ ] Château : un ennemi se coince devant le donjon
- [ ] Le héros bute encore sur 24 petits obstacles en courant, dont trois rochers vers (17 ; -116) et (11 ; -132), et cinq rebords vers (-100 ; -104)
- [ ] Chez Gaspard : dix-neuf articles, il faut faire défiler la fenêtre
- [ ] Nécromancien : rester dans sa zone coûte moins de vie que prévu
- [ ] Coffre personnel : le couvercle s'ouvre moins que prévu
- [ ] Nourriture : ses cinq images sont des dessins simples, à remplacer
- [ ] Garm : une erreur au journal quand sa cour disparaît (`scripts/barre_boss.gd`)
- [ ] Phare : la carcasse de bateau à son pied est un modèle très lourd, à alléger si la côte ralentit
- [ ] Minimap : la flèche montre toujours le haut (à vérifier avec un héros qui tourne)
- [ ] Options, « Rendu de nos cartes » : jamais regardé en image
- [ ] Coups dorés : un talent qui arrête le coup pourrait laisser le héros étourdi quand même (lu dans le code, pas essayé)

## À essayer en jouant

Observations visuelles, sonores et de prise en main à reprendre selon la version. Les cases déjà cochées conservent leur statut historique.

- [ ] Combat : gestes, lisibilité des coups, difficulté, esquive des tirs
- [ ] Cible au clic droit : facile à prendre sur un squelette qui bouge ?
- [ ] Grand siège (menu, « Le grand siège ») : la nuit se lit-elle sans texte, le repli se comprend-il, trop dur ou pas assez ? (#521)
- [ ] Arc et arbalète (`1` et tir automatique, 40 m), carte d'essai : tenue des armes, visée, portée (issue #157)
- [ ] Carte d'essai : « Tout vendre » et le cadenas : le menu du clic droit ralentit-il la vente d'un seul objet ? (#12)
- [ ] Boutique à deux onglets (carte d'essai) : lisibilité, bord vert et prix en rouge assez visibles ? (#10)
- [ ] Carte d'essai : l'argent de Maëlle à la place d'un objet : la bonne somme ? (#10)
- [ ] La gare et le train, sur les deux cartes : la porte sud, le chauffeur, l'allure du tunnel, l'arrivée sur le quai ; les squelettes qui passent par la porte gênent-ils ? (#257)
- [ ] Butin, sac et marchand : lisibilité, prix, gains
- [ ] Vitesse doublée, sur la carte d'essai : trop rapide ? (issue #2)
- [ ] Carte d'essai : cibler avec Tab (et Maj+Tab), facile à prendre en main ?
- [ ] Carte d'essai : remontée de la mana, trop ou pas assez ? (#7)
- [ ] Carte d'essai : hache et récolte de bois, chute de l'arbre, fumée et sons
- [ ] Carte d'essai : coup de hache de côté et pas de placement du bûcheron, hache de combat le tranchant en bas, squelette arbalétrier qui tient son arme pointée devant lui
- [ ] Carte d'essai : miner un gros rocher (geste de la pioche, fente, poussière, sons), et s'en servir d'abri contre les arbalétriers : assez de rochers, bien placés ?
- [ ] Carte d'essai : pioches et haches de bûcheron de cinq qualités (F1 en donne) : couleurs faciles à distinguer, vitesse agréable ?
- [ ] Carte d'essai : le lit (clic droit) : geste, durée du repos, refus après un combat, retour au lit après une mort
- [ ] Carte d'essai : dépecer et choisir ce qu'on garde, puis forger à l'enclume en choisissant la qualité : choix clairs ? prix des recettes ? F1 donne les matières et les rangs
- [ ] Métiers : un tas d'os et un couteau à dépecer réalistes (la dague sert de couteau)
- [ ] Carte d'essai : construire une maison (`H`, matériaux dans F1) : aperçu, bandeau, forme du toit, murs aux coins, porte ; la caméra à l'intérieur est-elle gênante ?
- [ ] Carte d'essai : la ferme de rondins que l'on construit : belle de près, de loin et dedans ?
- [ ] Carte d'essai : la maison attaquée (fermer la porte devant un squelette) : dégâts lisibles, durée de la porte et du mur, morceaux de tronc
- [ ] Carte d'essai : le lit et le coffre de la maison (`H`, puis `5` et `6`) : place, taille, retour au lit après une mort
- [ ] Carte d'essai : l'armoire, le brasero et le lustre de la maison (`H`, puis `7` à `9`) : place, lumière, feu
- [ ] Carte d'essai : arbalète et arc tenus bas sans combat, en joue avec un tir, baissés 3 s après
- [ ] Carte d'essai : déplacements fins (jambes en diagonale, de côté et à reculons, arrêt net, descentes) : aussi précis que dans WoW ? (#283)
- [ ] Carte d'essai : vagues (`Entrée`, puis `/vague`), difficulté et fluidité ; la hausse se sent-elle d'une vague à l'autre, et `/vague 999` ou `/vague 1000` ?
- [ ] Carte d'essai : coups au corps à corps, portées, incantations et recharges : agréable à jouer ?
- [ ] Carte d'essai : mort du héros et squelettes qui volent en morceaux
- [ ] Carte d'essai : Cethiel (griffes, étourdissement) ; il contourne le lac et l'escalier des îles : naturel à l'écran ?
- [ ] Carte d'essai : corps des boss (Cethiel, dragon volant, gardiens) : le signe du butin se repère-t-il de loin ?
- [ ] Carte d'essai : squelettes qui passent la porte du château, coupent la route quand on court, et rentrent quand on est perché : naturel ? (#10)
- [ ] Profil (`C`) : la qualité et les effets de chaque objet, la ligne du total (dégâts, armure) : lisible ? Pareil pour la qualité dans le sac
- [ ] Carte d'essai : abords du château dégagés, assez de place ?
- [ ] Dragon volant : battements d'ailes sans pause
- [ ] Carte d'essai : effets de Cethiel et de Vorndrak : voit-on assez tôt où ça tombe, même dans l'herbe et à l'ombre ? Le jeu reste-t-il fluide au premier souffle et au mur de feu ?
- [ ] Carte d'essai : vol de Vorndrak : assez naturel dans les virages ?
- [ ] Caméra, arbres qui s'effacent et marche avec Maj, sur les deux cartes
- [ ] Souris, sur les deux cartes : fouiller ou cibler ne déplace plus le curseur ; après une rotation, il revient où il était (aussi en plein écran, avec Alt+Tab ou une fenêtre ouverte pendant l'appui)
- [ ] Squelettes en groupe : allure quand ils se traversent (#146)
- [ ] Sons : niveau de la musique face aux bruitages, rythme des pas, points de boucle
- [ ] Interface : place, taille et couleurs des barres, boutons, panneaux et cartes
- [ ] Squelettes : plus de demi-tour en pente ni de blocage contre un tronc (issue #70)
- [ ] Fluidité : nombre d'images par seconde sur la machine de jeu

### Arrivés ensuite

- [ ] Carte d'essai : ton fantôme, là où tu es mort (ou `/fantome`) : reconnaît-on son équipement ? trop dur, trop facile ? voit-on bien quand il lève et baisse son bouclier ? (#7)
- [ ] Carte d'essai : le loup (`/loup`, ou à sauver au sud du chemin du château) : aide-t-il assez, ou trop ? gêne-t-il la vue ou le passage ?
- [ ] Carte d'essai : éléphant de guerre, derrière le château : la charge s'esquive-t-elle bien ? assez de temps pour le frapper quand il est sonné ? deux archers sur son dos : trop de tirs à la fois ? doivent-ils mourir avec lui ?
- [ ] Carte d'essai : l'éléphant en bête de guerre (`elephant_sauvage`) : 6 s sonné contre un mur, est-ce le bon temps ? sa tête reste-t-elle hors de la pierre ? (#352)
- [ ] Carte d'essai : les feux d'alarme (`/lieu feux`) : comprend-on seul pourquoi la chaîne s'arrête, et qu'il faut y porter la torche ? voit-on les feux répondre au loin ?
- [ ] Carte d'essai : le tumulus (`/lieu tumulus`) : comprend-on seul que le roi va où est sa couronne ? voit-on assez dans le noir pour s'écarter ? la lancer sert-elle à quelque chose ?
- [ ] Carte d'essai : mur d'essai près de l'éléphant (ou `/mur`) : la brèche se voit-elle venir, trois coups est-ce le bon nombre ?
- [ ] Carte d'essai : gobelin voleur (`/voleur`, ou une vague sur quatre) : a-t-on le temps de le voir venir ? le rattrape-t-on, sans que ce soit trop facile ? les terriers se remarquent-ils ? (#453)
- [ ] Carte d'essai : les squelettes restent à 25 m au moins de l'escalier des îles : la montée est-elle tranquille ?
- [ ] Carte d'essai : nécromancien (`/necromancien`, ou vagues 6, 10, 14) : comprend-on qu'il faut le tuer en premier ? arrive-t-on à couper son sort ? le crâne vert s'esquive-t-il ? (#454)
- [ ] Carte d'essai : barrière de foudre au pied de l'escalier des îles : fermée, elle tient bien ? Les murs invisibles sur les rampes surprennent-ils ? Se poser sur l'escalier en volant ramène devant elle : assez doux (8 m/s) ?
- [ ] Carte d'essai : se poser en volant sur les îles fermées par la foudre tue, sans explication : l'éclair se voit-il bien ? (#123)
- [ ] Carte d'essai : tremplin du sommet éteint tant que Cethiel est en vie : se voit-il éteint, et la phrase se lit-elle à temps ?
- [ ] Carte d'essai : deux barres de boss l'une sous l'autre, avec une annonce de vague : lisible ?
- [ ] Carte d'essai : `1` touche aussi les ennemis à 5 m de la cible (outil de test) : les essais vont-ils plus vite ? (#213)
- [ ] Carte d'essai : `2` lève le bouclier : durée, coût et recharge agréables ?
- [ ] Carte d'essai : glisser les sorts d'une case à l'autre : le geste est-il agréable, sans lancer par erreur ?
- [ ] Carte d'essai : arbre de talents (N) à vingt points : chaque choix change-t-il vraiment la façon de jouer ? commencer sans poignards ni foudre, est-ce gênant ? (#239)
- [ ] Carte d'essai : charge, téléportation, bouclier magique, roulade, soin : les distances, les attentes et les effets conviennent-ils ? Pas de côté, Fonceur et Souplesse se comprennent-ils ? (#239)
- [ ] Carte d'essai : Roland, le maître d'armes : sa place dans la cour, son allure, les trois arbres, l'arbre qui revient après une mort (#239)
- [ ] Carte d'essai : diriger la descente après le vol de combat, jusqu'au sol. Insister pour se poser sur une île ramène au sol après 5 s : bon délai ? (#123)
- [ ] Carte d'essai : 1000 PV et mana, dégâts par niveau, arme qui frappe seule : le rythme des combats
- [ ] Carte d'essai : une seule règle de dégâts (`/degats`) : la foudre et la boule de feu donnent-elles envie de s'arrêter pour incanter ? Les squelettes tiennent 2 à 5 s : bien, trop long ?
- [ ] Carte d'essai : squelettes réglés pour un équipement vert, boss pour un bleu ; leurs coups font près de deux fois plus mal qu'avant. Relire le journal après une partie en montant de niveau : durée et vie perdue de la vague 1 à la 9 (cible : 70 % de la vie à la 9, encerclé)
- [ ] Carte d'essai : clic gauche pour choisir, clic droit pour attaquer, tir automatique toutes les 2 s : naturel ? (#157, #213)
- [ ] Carte d'essai : mort : chute, écran noir, partie neuve et carte rechargée : assez court ?
- [ ] Carte d'essai : gardiens des îles : environ 10 s par combat, attaques assez claires ? marche, coups et chute à voir ; plus aucun monstre une fois le dragon volant vaincu ?
- [ ] Carte d'essai : les six gardiens réalistes des îles (Tisseuse, Fléau, Cerf écorché, Brute enchaînée, Passeur d'âmes, Ossuaire) : voit-on venir chaque attaque ? une créature à changer ? quelle créature sur quelle île (#657) ?
- [ ] Carte d'essai : le retour du sorcier (`Entrée`, puis `/lieu sorcier signe`) : la foudre donne-t-elle envie d'aller voir ? le portail reste-t-il assez longtemps ? l'arène vide plaît-elle ?
- [ ] Carte d'essai : le cercle des orages (`Entrée`, puis `/lieu orages`) : comprend-on seul que la foudre suit les lances ? le nuage se voit-il de loin sans gêner ? porter, planter, lancer : assez simple ? le revers d'or se pare-t-il bien ?
- [ ] Carte d'essai : Garm (`Entrée`, puis `/garm`) : comprend-on qu'il faut faire tourner la chaîne autour des pierres ? la chaîne se lit-elle ? la morsure d'or se pare-t-elle bien ? combat trop court, trop long ?
- [ ] Carte d'essai : infernal (`Entrée`, puis `/infernal`) : voit-on venir son coup ? trop fort, trop long à tuer (environ 16 s de coups) ? sa chaleur gêne-t-elle à l'épée ?
- [ ] Carte d'essai : météorites (`Entrée`, puis `/meteorite`) : 2,5 s suffisent pour sortir de la zone ? un quart de la vie et 5 m de recul, assez ? une toutes les 90 s, trop souvent ?
- [ ] Carte d'essai : pousser un rocher du haut d'une colline (`Entrée`, puis `/rocher`) : la course du rocher donne envie de recommencer ? il écrase trop, ou pas assez ?
- [ ] Carte d'essai : plonger depuis le vol plané (`Entrée`, puis `/plongeon`, puis touche 1) : le rebond est faisable ? on enchaîne combien de plongeons ? trop fort contre un groupe ?
- [ ] Carte d'essai : squelettes qui tirent à 20 m : esquivables ? assez d'arbalétriers dans les vagues ?
- [ ] Carte d'essai : ennemis qui s'entraident à 8 m : trop, pas assez ? le « ! » rouge se voit-il ?
- [ ] Carte d'essai : Cethiel et Vorndrak à deux (`/dragons`, `/dragons 2`, `/dragons 3`) : les attaques se lisent-elles, la place manque-t-elle, le tour est-il trop long ?
- [ ] Carte d'essai : l'œuf de dragon (`/oeuf`, à chaque fois l'étape suivante) : une minute de feu puis trois pour grandir, trop long ? en vol, la vitesse et la caméra vont ? son souffle est-il assez fort, ou trop ?
- [ ] Carte d'essai : Cethiel : météorites, souffle, charge et durée réelle du combat
- [ ] Carte d'essai : dragon vert au contact : l'épée le touche-t-elle bien ?
- [ ] Carte d'essai : ranger le sac et le coffre personnel à la souris : taille des cases, modèle du coffre, lisibilité (#7)
- [ ] Carte d'essai : jeter un objet hors du sac : le geste, la chute, l'objet au sol, la question avant un légendaire (#12)
- [ ] Carte d'essai : barre d'objets, rachat chez le marchand
- [ ] Carte d'essai : les trois marchands : places, étals, personnages, qui vend quoi (#10)
- [ ] Carte d'essai : marchands : rareté à chaque palier, prix des légendaires (#10)
- [ ] Carte d'essai : coffres : 70 % d'équipement, trop ? (#9)
- [ ] Carte d'essai : objets à lancer : le fil et le rond, le geste, les cinq effets et leurs sons ; 5 s entre deux et une trouvaille sur cinq (une sur dix dans les coffres), est-ce bien ? (#285)
- [ ] Carte d'essai : étourdi sans étoiles : voit-on assez qu'il faut frapper, et quand il va se reprendre ? La vue du héros se brouille-t-elle trop ? (#291)
- [ ] Carte d'essai : coups qui repoussent et étourdissent : force des reculs, étoiles, sons (#291)
- [ ] Carte d'essai : gros coup du squelette à la hache : sol qui se fend et lumière or pâle assez lisibles, 0,9 s pour réagir ? (#130)
- [ ] Carte d'essai : couronne sous l'ennemi choisi : on la voit assez, sans la prendre pour une attaque ? (#130)
- [ ] Carte d'essai : dash toutes les 2 s : trop souvent ? (#291)
- [ ] Carte d'essai : potions rouge et bleue, 10 s entre deux : voile lisible sur la petite case ? (#12)
- [ ] Carte d'essai : les quatre potions à effet, 20 s chacune, une seule à la fois : effet assez sensible, icônes assez visibles en combat ? (#10)
- [ ] Carte d'essai : seize emplacements (`C`) : profil lisible ? Casque et cape ne se voient que sur le chevalier (`F1`), le rôdeur garde sa capuche (#9)
- [ ] Carte d'essai : butin à ton niveau : chaque trouvaille est meilleure tant que c'est possible, est-ce trop ? Quand tout est légendaire, assez d'or et de potions ? Assez de légendaires dans les coffres (5 %) ? (#9)
- [ ] Carte d'essai : le héros rôdeur : taille, armes en main, course, saut, vol, mort ; images par seconde comparées au chevalier avec `F1`
- [ ] Carte d'essai : plus rien d'invisible ne bloque : troncs, petits objets, pentes
- [ ] Carte d'essai : `F1` : interrupteurs, outils d'essai et mannequins
- [ ] Carte d'essai : combats dynamiques : coups assez vifs, arrêt et secousse ni trop forts ni trop faibles, dash qui coupe tout ? (#130)
- [ ] Carte d'essai : squelettes plus vifs : bond assez lisible, second coup et esquive ni trop souvent ni trop rares ? (#130)
- [ ] Carte d'essai : effets des coups du héros (lame, flèche, carreau, dash, parade, impact) : assez beaux, assez sobres ? (#130)
- [ ] Carte d'essai : animations et sensation d'impact : à juger à l'écran
- [ ] Carte d'essai : boule de feu et foudre (`5` et `6`) : beauté, couleurs des mages ennemis, images par seconde avec plusieurs explosions (F1 : « beaux_sorts »)
- [ ] Carte d'essai, à essayer : `/geste courant` (passer d'un courant à l'autre, la vitesse, voir la corne rouge à temps)
- [ ] Carte d'essai, à essayer : `/geste lave` (fermer une boucle au clavier, le temps avant que les pierres fondent)
- [ ] Carte d'essai : vent en vol : à écouter
- [ ] Toutes les cartes : chiffres de dégâts : bonne taille, lisibles de loin et dans une mêlée ? Le coup qui tue écrit toute sa force sur la carte d'essai, la vie qui restait ailleurs (`F1` pour la taille, #316)
- [ ] Carte d'essai : pointeur de la souris : assez visible, bonne taille ? (#241)
- [ ] Carte d'essai : `F3` en plein combat, et le chat à onglets : place, taille, lisibilité
- [ ] Carte d'essai : longue-vue en main : vol (vitesse, traversée du décor, retombée), touches affichées, vue tournée par la souris seule, clic droit maintenu pour viser (tout le jeu en pause), point rouge, zoom gardé, remarque envoyée (#243)
- [ ] Carte d'essai : `/immortel` : le signe à droite de la barre de vie est-il assez visible, sans gêner ?
- [ ] Sorti de la carte (toutes les cartes) : si ça arrive, le retour au départ est-il clair ? Noter où (journal : « hors de la carte »)
- [ ] Carte d'essai : dégâts de chute, 1 point de vie par mètre : se sent-il assez ? Fermer sa voile trop haut doit-il blesser ?
- [ ] Carte d'essai : suivi des objectifs de quête, à gauche : lisible, bien placé ?
- [ ] Carte de jeu et carte d'essai : dégâts reçus en gris sur la barre de vie : assez longtemps, nombre lisible en plein combat ? (#316)
- [ ] Carte d'essai : Maëlle qui rejoint le joueur, et l'objet légendaire au choix (#62) : trop généreux ? Les trois colonnes sont-elles lisibles ?
- [ ] Carte d'essai : donjon ouvert : caméra dans l'escalier, lumière des torches, vue du toit, envol (#245)
- [ ] Carte d'essai : ambiance spatiale : ciel, ombres, sol et dôme : est-ce beau, et voit-on bien les ennemis ? (issue #252)
- [ ] Carte d'essai : les ennemis entrent dans les tours et le donjon : à plusieurs dans l'escalier, assez dur ? la porte forcée en 2 s, bon délai ? leur geste contre la porte se voit-il bien ? (#252)
- [ ] Carte d'essai : tour de guet ouverte : caméra dans le colimaçon, porte au clic droit, vue du sommet (#245)
- [ ] Carte d'essai : tours du dôme ouvertes : porte orange, grande salle, caméra dans l'escalier, cristal aminci vu de loin et d'en haut (#252)
- [ ] Carte d'essai : tours du dôme en vieille pierre : belles de loin et de près, cristal sombre assez visible, intérieur assez éclairé ? (#447)
- [ ] Carte d'essai : un coffre en haut de chaque tour du dôme : toujours un équipement, un légendaire sur dix, plein à nouveau après 30 s comme les autres : bien ? (#9)
- [ ] Carte d'essai : entouré par une vague, sortir du groupe en marchant : assez libre ? Voit-on encore bien les gestes des squelettes quand on se tient au milieu d'eux ? (#146)
- [ ] Carte d'essai : un géant au hasard dès la vague 3 (`/geant`, puis `/vague 5`) : assez souvent ? trop dur avec les squelettes ? l'éléphant arrive-t-il d'assez loin ? (#352)
- [x] Carte d'essai : vagues avec moins d'ennemis, plus solides : allumées (#169)
- [ ] Carte d'essai : canon : visée à la souris, courbe et anneau, fumée et son du tir, portée (#123)
- [ ] Carte d'essai : le canon de fonte et de bois : allure, feu et fumée du tir, fluidité au moment du tir
- [ ] Carte d'essai : piquer et remonter en vol plané : sensations, jauge, vue élargie, vent (#123)
- [ ] Carte d’essai · `boss_final` est actif par défaut. Voir les [observations encore attendues](BOSS_FINAL.md#à-regarder-en-essayant).

## Carte de jeu (Chakapif)

Décisions dans la [feuille de route](./ROADMAP.md).

- [ ] Courbe d'expérience (`scripts/bdd/data/niveaux.json`, #47)
- [ ] Récompenses, textes et destinations de Maëlle (#62)
- [ ] Prix et proportions du butin (#9, #10)
- [ ] Règles définitives du combat (#90)
- [ ] Clarifier le périmètre des décisions #90, #47 et #62. La [base](scripts/bdd/data/reglages.json) fixe `niveaux_par_choix` à 10 avec `ameliorations` désactivé. [Jeanzantest](scripts/bdd/data/jeanzantest/reglages.json) l’active avec un intervalle de 1.
- [ ] Allumer les mécanismes sur la carte de jeu (#130)

## Carte d'essai et mécaniques communes (`@jalcim`)

- [ ] Collisions du château, en place : 0,50 m de vide au maximum devant les murs, à valider par `Chakapif` (#86)
- [ ] Caractéristiques déjà [activées sur la carte d’essai](scripts/bdd/data/essai/systemes.json). Retrouver la validation des valeurs provisoires avant de clore le suivi.
- [ ] Carte d'essai : esquive parfaite : 0,3 s, est-ce bien « au dernier moment » ? Voit-on que le sort est immédiat ? Le journal garde chaque essai (#130)
- [ ] Carte d'essai : mise à mort : ennemi à bout assez visible, geste assez fort, 20 % et 35 % de vie bien choisis ? (#130)
- [ ] Carte d'essai : tourbillon, coup brutal, tir en éventail, flèche explosive : trouve-t-on le bon moment pour chacun ? La mèche de 3 s est-elle trop longue ? (#239)
- [ ] Carte d'essai : la haute lande froide (arbres, rochers) : assez sombre et réaliste ? voit-on un arbre changer en s'approchant ?
- [ ] Carte d'essai : le sol gris et l'herbe sèche : voit-on bien les annonces d'attaque dans l'herbe ? la plaine est-elle trop vide ?

### Plus tard

- [ ] Dragon volant : un trajet moins régulier que le cercle parfait actuel (`scripts/dragon.gd`)

## Jeu

- [ ] Le [menu de pause](scripts/menu_pause.gd) ouvre les [crédits](scripts/livraison/credits.gd). Confirmer la présence des auteurs des [icônes](assets/icones/CREDITS.md) dans le paquet distribué, où la source Markdown est convertie en texte.
- [ ] Vraies classes, à la place de la classe de test « MJ » (issue #7)
- [ ] Brancher les clips utiles de `kaykit/character-animations` (voir [`assets/README_assets.md`](./assets/README_assets.md))

## Limites connues

- Joueur perché sur l'escalier ou les îles : aucune attaque de Cethiel ne l'atteint, il attend au sol (#131).

## Technique

- [ ] [verifier_monde.gd](outils/verifier_monde.gd#L370) annonce une bande de 4 m. La marge calculée retire le rayon de l’objet à la distance à l’axe et le contrôle accepte un résultat positif ou nul. Clarifier la largeur exigée, puis aligner le libellé et le seuil.
- [ ] [verifier_terrain.gd](outils/verifier_terrain.gd#L78) utilise les couleurs pour construire le maillage mais compare les positions des sommets. Une différence de couleur seule peut donc passer inaperçue.
- [ ] Données : revoir le stockage si un des seuils de [`scripts/bdd/ECHELLE.md`](./scripts/bdd/ECHELLE.md) est franchi
