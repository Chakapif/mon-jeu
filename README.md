# Skydown

**Statut : pré-alpha, un prototype. Pas le jeu final.**

**Jouer sans Godot** : les versions à télécharger sont sur la [page des releases](https://github.com/Chakapif/mon-jeu/releases), pour Windows et Linux. **En parler, signaler une panne** : notre [Discord](https://discord.gg/wgwTphCmxU).

Un monde 3D explorable, au style sombre, qu'on parcourt seul en vue à la troisième personne. Écrit en GDScript avec Godot 4.8.

Ce dépôt sert à tester des idées (déplacement, combat, quêtes, décor) et à trancher des questions de game design. La V1 sera réécrite de zéro en C++ avec Unreal Engine. On préfère donc ce qui permet de décider vite, sans architecture élaborée, mais ce qui existe doit marcher et pouvoir être vérifié. Les décisions de game design passent par les [issues](https://github.com/Chakapif/mon-jeu/issues), pas par le code.

## Lancer le jeu depuis les sources

Ouvrir le dossier du projet dans Godot 4.8, puis appuyer sur F5. L'écran d'accueil propose deux cartes :

- **Carte de jeu** : celle du game designer. Rien n'y entre sans son accord.
- **Carte d'essai** : le même monde, avec en plus les idées qu'on essaie ([ce qu'on y essaie](./CARTE_D_ESSAI.md), [ajouter un essai](./scenes/essais/LISEZMOI.md)).

Chaque carte a sa propre partie. `-- --carte=jeu` ou `-- --carte=essai` sautent l'écran d'accueil.

La partie est **sauvegardée toute seule** : chaque minute, à la mort, à chaque niveau, après un butin, un achat ou une quête, et en quittant. Pour jouer sans lire ni écrire la sauvegarde, lancer avec `-- --nouvelle-partie`.

## Ce qu'on peut faire

- Explorer un terrain de 500 × 500 m avec un lac, une rivière, des forêts et un château. Tombé hors de la carte, on revient au départ sans rien perdre.
- Accepter la quête de **Maëlle**, à quelques pas du départ (un « ! » au-dessus de sa tête) : abattre trois squelettes, contre un niveau. Elle peut être refaite, et chaque quête rendue fait monter la réputation (de 0 à 10).
- Combattre **80 squelettes** répartis sur la carte : au corps à corps, arbalétriers, mages de feu et de foudre. Leurs tirs s'esquivent en bougeant. Les dégâts s'écrivent au-dessus d'eux.
- Utiliser six capacités : coup rapide, coup puissant, dash, lancer de poignards, boule de feu, foudre.
- Monter de niveau (60 au maximum). Sur la carte de jeu, les niveaux ne donnent pas encore de bonus.
- Fouiller les corps : armes, boucliers, armures, potions et pièces, de commun à épique. L'arme et le bouclier équipés se voient sur le chevalier.
- Acheter et vendre chez **Gaspard**, dans la cour du château, près de la porte ouest.
- Se repérer avec la minimap (en haut à droite) et la grande carte.
- Entendre la musique (exploration, puis combat), la forêt, l'eau et les bruitages.

### En plus, sur la carte d'essai

La liste complète est dans [`CARTE_D_ESSAI.md`](./CARTE_D_ESSAI.md), et en jeu avec `F2`. La liste « À tester » de la version s'ouvre toute seule sur la carte d'essai ([s'en servir, y ajouter ses lignes](./scripts/README_debug.md#la-liste-à-tester)). Pour choisir ce qui ira sur la carte de jeu : [#130](https://github.com/Chakapif/mon-jeu/issues/130).

- **Le décor** : un ciel de l'espace, un dôme violet porté par quatre tours, des îles volantes et leurs cascades. On entre dans le donjon, dans la tour de guet et dans les quatre tours du dôme, jusqu'en haut.
- **Voler** : des tremplins, un canon au sommet de la tour de guet, et un vol plané où l'on pique pour prendre de la vitesse. Quand la foudre ferme l'escalier des îles, s'y poser en volant tue.
- **Le héros** : un rôdeur encapuchonné, dont les jambes suivent la marche dans tous les sens. Dos à un mur, la caméra passe au-dessus de lui. Il gagne un point de talent tous les trois niveaux (`N`), chacun est un choix, et c'est là que s'apprennent les poignards, la foudre, le soin, la charge, la roulade, la téléportation et le bouclier magique.
- **Les ennemis** : des gardiens sur les îles, un dragon dans le ciel, le boss Cethiel au bord du lac, un éléphant de guerre qui charge derrière le château, et des vagues de squelettes de plus en plus fortes (`/vague`). À la manche 10 (`/vague 10`), un sorcier ouvre un évènement au bord du lac.
- **Le combat** : arc et arbalète, bouclier à lever, sorts à incanter, arme qui frappe seule, bombes et fioles à lancer. Les coups forts repoussent ou étourdissent, et un squelette à la hache annonce son gros coup par un cercle jaune. Des météorites tombent de temps en temps : une zone rouge prévient. La vie perdue reste grise un instant sur la barre du héros. Chaque niveau rend plus fort.
- **L'équipement** : seize emplacements, un butin à ton niveau, jusqu'au légendaire. À la mort, tout est perdu, sauf la maison et ce qui est dans le coffre personnel du donjon.
- **Les marchands** : trois, dans la cour du château (armes, armures, potions et outils). La marchande d'armes a aussi une épée à deux mains, un marteau et une lance, qui se jouent chacun autrement. Quatre potions donnent un effet pendant 20 secondes : vitesse, résistance, force, régénération. La boutique a deux onglets, un bouton « Tout vendre » et un cadenas pour protéger un objet de la vente.
- **Bois, pierre et maison** : couper les arbres, miner de gros rochers qui servent aussi d'abris, avec des outils de cinq qualités, puis bâtir une maison (`H`).
- **Et aussi** : des coffres à ouvrir, des chutes qui blessent un peu, une longue-vue pour voler partout et envoyer une remarque, et, avec `--terminal`, un assistant qui peut agir dans la partie ouverte ([mode d'emploi](./outils/porte_mcp/LISEZMOI.md)).

Limites connues : Cethiel n'atteint pas un joueur perché sur l'escalier ou les îles ; la durée de 2 minutes contre lui est un calcul, pas une mesure.

La suite est dans la [feuille de route](./ROADMAP.md), et les envies pas encore décidées dans les [idées](./IDEES.md).

## Commandes

Les touches de déplacement suivent leur place sur un clavier QWERTY ou QWERTZ.

| Touche ou souris | Effet |
|---|---|
| W / S | avancer dans la direction du héros / reculer sans se retourner, un peu moins vite |
| Q / E | pas de côté à gauche / à droite |
| A / D | tourner le héros, la caméra suit ; avec le clic droit maintenu : pas de côté, sauf sur la carte d'essai, où ils tournent toujours |
| Maj maintenue | marcher |
| Espace | sauter |
| X | descendre (pendant le vol de combat ; Espace monte), et en planeur sur la carte d'essai |
| Regarder vers le bas / vers le haut, en planeur et en vol de combat | piquer et prendre de la vitesse / remonter en la dépensant ; W va plus vite, S freine et redresse (carte d'essai) |
| Espace deux fois, brièvement, en planeur | fermer la voile (carte d'essai ; une fois ailleurs) |
| Molette | zoomer |
| Alt + 1 à 6 | utiliser un objet de la barre d'objets, remplie en glissant depuis le sac (carte d'essai) |
| Alt + 1 à 6 maintenu, sur une bombe ou une fiole | viser à la souris, lancer au relâchement (carte d'essai) |
| V, ou un clic sur la longue-vue dans le profil | la prendre en main, l'arme au dos ; de nouveau : la ranger ; une attaque la range (carte d'essai) |
| (longue-vue en main) | `Espace` : s'envoler et monter, `Maj` : descendre et se poser, `1` / `2` : vol moins vite / plus vite, maintenir clic gauche : tourner la vue, et le vol avec ; maintenir clic droit : viser ; en visée, la molette zoome et le clic gauche envoie une remarque avec sa capture (carte d'essai) |
| (longue-vue simple en main) | la même chose, sans voler, et le zoom s'arrête à vingt fois plus près et vingt fois plus loin ; dans le sac de chaque joueur dès le départ ; la divine, qui fait voler, est au maître du jeu |
| Glisser un sort sur une autre case | les échanger ; la touche reste à la case (carte d'essai) |
| Clic gauche maintenu | tourner la caméra autour du héros, sans changer sa route |
| Clic gauche bref sur un squelette, ou dans le vide | le prendre pour cible sans l'attaquer, ou lâcher la cible (carte d'essai) |
| Clic droit maintenu | tourner la caméra et le héros ensemble |
| Les deux boutons maintenus | avancer |
| Clic droit bref sur un squelette | le prendre pour cible (anneau rouge) ; sur la carte d'essai, lancer aussi l'attaque automatique |
| Tab / Maj+Tab | cibler l'ennemi suivant / précédent, à l'écran et à 30 m au plus (carte d'essai seulement) |
| Clic droit bref sur Maëlle | lui parler (à moins de 4 m) |
| Clic droit bref sur un corps ou un coffre à butin (tout près) | le fouiller, l'ouvrir |
| Clic droit bref sur ton coffre, une porte, le canon ou un objet au sol | l'ouvrir ; ouvrir ou refermer ; entrer ; le ramasser (carte d'essai) |
| Clic droit bref sur un marchand | commercer |
| Clic droit bref sur un arbre ou un gros rocher (tout près) | le couper ou le miner, l'outil vient seul en main (carte d'essai) |
| H | construire : `1` à `4` choisissent la pièce, clic gauche bref pour la poser, clic droit bref pour la reprendre, `R` pour la tourner, `H` pour finir (carte d'essai) |
| F | comme le clic droit, sans viser : fouille tout ce qui est à portée, ouvre ce qui est devant toi |
| Clic droit dans le sac | équiper ou boire ; chez un marchand : vendre, ou protéger de la vente (le cadenas : carte d'essai) |
| Glisser un objet dans le sac | le changer de case, l'échanger ou compléter une pile (carte d'essai) |
| Glisser un objet hors du sac, dans le décor | le jeter au sol ; clic droit dessus pour le reprendre (carte d'essai) |
| (arc ou arbalète en main) | l'arme tire seule et `1` donne le tir puissant, à 40 m (carte d'essai) |
| Clic droit bref dans le vide | lâcher la cible |
| 1 à 6, ou clic sur la case | lancer une capacité |
| (attaque lancée au clic droit, ou par un coup, un tir ou des poignards) | l'arme frappe seule la cible à portée toutes les 1 s, ou tire toutes les 2 s (carte d'essai) |
| R, ou clic sur « +1 carte » | ouvrir une amélioration qui attend ; Échap la garde pour plus tard (Jeanzantest) |
| B / C / J / M | sac / profil / journal de quête / carte |
| N | l'arbre de talents, aussi au bouton « Talents » (carte d'essai) ; on le change quand on veut, hors combat |
| Échap | fermer le panneau ouvert ; sinon lâcher la cible ; sinon ouvrir le menu (reprendre, changer de carte, quitter ; sur la carte d'essai, Options : style de l'interface et qualité de l'image) |
| Entrée | ouvrir le terminal, le jeu se met en pause : `/aide`, `/vague 5`, `/vague stop`, `/geste regard`, `/kill`, `/immortel`, `/heros niveau=12`, `/objets_plafonner 60`, `/print` ou `/p` (`Tab` complète) ; la molette remonte dans les messages. « + » ajoute un onglet, double-clic pour le renommer ; l'onglet 1 est celui de l'assistant (carte d'essai ; partout avec `-- --terminal`) |
| F3 | capture d'écran, puis un commentaire facultatif : Entrée l'envoie, Échap envoie la capture seule (là où il y a le terminal) |
| F9 | couper ou remettre le son |
| F1 | interrupteurs et outils d'essai, aussi avec `/systeme` (carte d'essai) |
| F2 | passer de la liste « À tester » à la liste complète des essais, puis tout cacher (carte d'essai) |

La caméra et la souris marchent comme dans WoW : le clic gauche n'attaque pas.

Sur la carte d'essai : le coup puissant passe sur `1` (le coup rapide disparaît), et ne part pas sans cible ; pour tester plus vite, il touche aussi les ennemis à 5 m d'elle ; `2` lève le bouclier (2 s sans dégâts, sauf le mur de feu ; 5 s de recharge). La boule de feu (40 m, 135 dégâts à la cible et à chaque ennemi à 5 m) demande 1,5 s d'incantation, la foudre (40 m, 225 dégâts sur un seul) 2 s ; un déplacement, un saut ou une esquive l'annule, sans rien coûter. Les poignards portent à 20 m, comme la visée sans cible. Recharges : `1` 2 s, `3` 2 s, `4` 1 s, `5` et `6` 3 s. Avec une cible, poignards et boule de feu la suivent et la foudre tombe sur elle. Un mur ou un arbre arrête le tir. Si la cible est trop loin ou cachée, rien ne part et la mana est gardée. Tous les dégâts suivent une seule règle ([détail](./scripts/README_donnees.md)) ; Entrée puis `/degats` les affiche.

## Pour contribuer

- [`MON_JEU_CONTEXT.md`](./MON_JEU_CONTEXT.md) : comment le projet est fait, et les pièges à connaître.
- [`ROADMAP.md`](./ROADMAP.md) : ce qui est fait, en cours, prévu.
- [`docs/PRE_ALPHA_FINIE.md`](./docs/PRE_ALPHA_FINIE.md) : les cinq points qui diront que la pré-alpha est finie.
- [`TODO.md`](./TODO.md) : ce qui reste à essayer et les tâches techniques.
- [`outils/README_verification.md`](./outils/README_verification.md) : vérifier le projet avec `outils/verifier.sh`.
- [`outils/LISEZMOI.md`](./outils/LISEZMOI.md) : les outils de développement, un par un.
- [`outils/films/LISEZMOI.md`](./outils/films/LISEZMOI.md) : filmer le jeu en une commande, avec Godot seul.
- [`outils/galerie/LISEZMOI.md`](./outils/galerie/LISEZMOI.md) : choisir les modèles, les lieux et les images dans une page web locale ; les choix déjà faits sont dans [`CHOIX.md`](./outils/galerie/CHOIX.md).

## Licences et crédits

**Merci** à tous ceux dont le travail est dans ce jeu : [`REMERCIEMENTS.md`](./REMERCIEMENTS.md).

Le code est sous licence **AGPLv3** ([`LICENSE`](./LICENSE)) : on peut le copier, le modifier et le redistribuer ; une version modifiée proposée à travers un réseau (un serveur de jeu, par exemple) doit publier son code source.

La licence du code ne couvre pas les fichiers de [`assets/`](./assets/), qui gardent chacun la leur :

| Contenu | Licence | Obligation |
|---|---|---|
| modèles et animations KayKit (Kay Lousberg), modèles Quaternius (sauf le sorcier), dragon Cethiel (Drummyfish), matières Poly Haven, sons, musiques, images d'interface, particules | CC0 | aucune |
| dragon volant (na3ee1), sorcier (Quaternius), éléphant de guerre et tête du Kraken (Poly by Google), ailes et tête du Griffon (Sherkiz) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) | **citer les auteurs** |
| images du ciel (NASA) | libre d'usage | **citer la NASA** |
| effets visuels | MIT | garder le fichier de licence |
| polices Alegreya et Cinzel | SIL OFL 1.1 | garder le fichier de licence |
| icônes de [game-icons.net](https://game-icons.net) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) | **citer les auteurs** |

Icônes de **Lorc, Delapouite, Faithtoken, Willdabeast, Carl Olsen, Skoll, Lucas et Irongamer** ([détail](./assets/icones/CREDITS.md)). Les autres auteurs sont dans [`assets/CREDITS.md`](./assets/CREDITS.md), les sources dans [`assets/README_assets.md`](./assets/README_assets.md).
