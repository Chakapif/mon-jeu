# À faire

État du 2 janvier 2027. La pré-alpha se ferme : plus rien ne s'y ajoute. Cette page garde ses limites connues, puis ce qui attend l'alpha. Une ligne finie s'enlève ; git garde les anciennes. Les choix de jeu restent dans les [issues](https://github.com/Chakapif/mon-jeu/issues), les objectifs dans la [feuille de route](ROADMAP.md).

## Limites connues de la pré-alpha

- **Changer de carte** peut arrêter l'image plusieurs secondes, jusqu'à 18 au retour du grand siège sur la version e du 31 décembre ([mesures](docs/performances.md)).
- **Navire fantôme** : il glisse sur l'herbe, à l'ouest des arbres ; il lui manque une mer. Son arrivée bloque l'image [de 624 à 1 542 ms, cinq fois](docs/performances.md#apparition-du-navire).
- **Cethiel** : le combat peut durer dix minutes, cinq sont voulues. Le héros perché sur l'escalier ou les îles, elle ne l'atteint pas et attend au sol (#131).
- **Vorndrak** est parfois caché par le décor pendant le duel des dragons.
- **Gardiens des îles** : au niveau 1, ils tombent trop vite au bâton et trop lentement à l'épée ; plus tard, trop vite. Monter les six îles est un peu long.
- **Combat final** : l'orbe du Sorcier est coupé à plat par le sol ; un joueur maladroit bat trop souvent le Griffon. Le reste à regarder est dans [BOSS_FINAL.md](BOSS_FINAL.md#à-regarder-en-essayant).
- **Château** : un ennemi peut se coincer devant le donjon, sans bloquer la vague : loin des yeux du héros, il est ramené (`vagues.gd`) ; deux ferrures de portes sont toutes noires.
- **Infernal**, dans une vague au château : si le héros reste dans la cour, il peut attendre dehors, et la vague ne finit pas tant qu'on ne sort pas le battre. Quand il ne reste que peu d'ennemis, la flèche le montre. Lu dans le code, pas rejoué.
- **Obstacles** : en courant droit, le héros bute sur une quarantaine d'endroits hors de la zone des combats (`test_obstacles.gd`) : surtout des tombes, l'épave, le train et des rebords de moins de 60 cm.
- **Objets** : une dizaine tombent par terre en image plate (os de métier, fer d'étoile, grands sacs) ; les cinq images de nourriture sont des dessins simples.
- **Maëlle**, fin de la quête 1 : un clic droit pendant qu'elle marche n'a rien fait, une fois. Elle vient jusqu'au héros, et répond une fois arrivée.
- **Carcasse du phare** : un modèle très lourd, vu de loin aussi.

## Priorités techniques

Pour l'alpha, les plus utiles d'abord.

- [ ] **Jamais vus dans une partie jouée**, à regarder avant de les reprendre : la gare et le train, les pioches et haches de qualité, le lit et le coffre de la maison, le plongeon, les objets à lancer, les potions rouge et bleue, les quatre potions à effet, la haute lande, l'herbe sèche.
- [ ] **Retour du siège.** Séparer chargement, catalogue, navigation, décor et première image qui accepte les commandes ; mesurer à froid puis à chaud sur la même machine. L'objectif est de [5 s au plus](docs/PRE_ALPHA_FINIE.md).
- [ ] **Ancienne partie de la version c.** Niveau 60, 20 talents : la vie maximale est passée de 7 200 à 8 280 à la réouverture. Comparer sur une copie vie de base, équipement, effets et talents avant et après [relecture](scripts/README_donnees.md). `test_talents_rouverts.gd` ne couvre pas ce cas.
- [ ] **Navire.** Comparer sa première arrivée et les suivantes ; préparer le modèle dès l'annonce si la lecture domine.
- [ ] **Carte d'essai.** Elle prend [26 ms de carte graphique hors du Nord, contre 16 sur Jeanzantest](docs/performances.md#deux-régimes-sur-la-carte-dessai) : éteindre un par un, dans la même vue, les systèmes que seul l'essai allume. Dans le pays du Nord, un pas de physique coûte 8 ms au lieu de 4 : essayer des collisions simples.
- [ ] **Catalogue.** 434 et 292 ms relevés pour un seuil de 250 : compter les relectures d'un aller-retour, puis voir les [seuils de stockage](scripts/bdd/ECHELLE.md).
- [ ] **Qualité au premier lancement.** Le [classement](docs/rendu.md#rendu-résolution-et-qualité) met dans `forte` une vieille carte graphique dont il ne connaît pas le nom. Regarder aussi en image le choix « Rendu de nos cartes » des options.
- [ ] **Jeanzantest.** Huit instances encore enregistrées à la fermeture : comparer la mémoire après chaque cycle accueil, partie, accueil.
- [ ] **Caméra qui saute.** Quand un étal ou un mur passe derrière le héros, la vue saute de 3 à 6 m en une image : dix fois en 32 s de combat, presque toujours près de l'étal des armures. Presque toujours, c'est le bras de la caméra qui change de longueur d'un coup. Dans `scripts/camera_rig.gd`, le retour n'est adouci que sous 1,8 m. À essayer : l'adoucir à toute longueur, et ne pas raccourcir le bras pour un étal qui s'efface déjà.
- [ ] **Texte coupé.** « Clic droit : réparer la porte… » (`Invite`, `scripts/a_reparer.gd`) sort du bord droit de l'écran quand la porte est au bord.
- [ ] **Doublons.** Les trois versions de `_fermer_les_autres()`, puis les cinq modèles du village ([relevé des copies](docs/doublons.md)).
- [ ] **Outils.** [verifier_monde.gd](outils/verifier_monde.gd#L370) annonce une bande libre de 4 m autour du couloir, mais vérifie seulement que rien n'en touche l'axe : aligner le libellé et le seuil. [verifier_terrain.gd](outils/verifier_terrain.gd#L78) ne compare pas les couleurs.

## Carte de jeu (Chakapif)

Décisions dans la [feuille de route](./ROADMAP.md).

- [ ] Courbe d'expérience (`scripts/bdd/data/niveaux.json`, #47)
- [ ] Récompenses, textes et destinations de Maëlle (#62)
- [ ] Prix et proportions du butin (#9, #10)
- [ ] Règles définitives du combat (#90)
- [ ] Clarifier le périmètre des décisions #90, #47 et #62. La [base](scripts/bdd/data/reglages.json) fixe `niveaux_par_choix` à 10 avec `ameliorations` désactivé. [Jeanzantest](scripts/bdd/data/jeanzantest/reglages.json) l’active avec un intervalle de 1.
- [ ] Allumer les mécanismes sur la carte de jeu (#130)
- [ ] Collisions du château, en place : 0,50 m de vide au maximum devant les murs, à valider par `Chakapif` (#86)

## Fiches gardées

Six fiches de chantiers finis, dont cinq sur Jeanzantest. Elles disent quoi regarder ; une impression à l'écran reste à donner par qui joue sur cette carte.

[Cethiel au réveil](TODO/cethiel-au-reveil.md) · [Redémarrage de Jeanzantest](TODO/restart-a-verifier.md) · [Étapes 7 et 8](TODO/etape-8-a-verifier.md) · [Cartes à couleurs](TODO/cartes-couleurs-a-verifier.md) · [Lueur de la dague](TODO/lueur-dague-a-verifier.md) · [Sortie de terre](TODO/ennemis-sortent-de-terre-a-verifier.md)
