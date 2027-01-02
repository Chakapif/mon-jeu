# Commandes par défaut

Ces repères utilisent la position des touches sur un clavier QWERTY. Les actions disponibles dépendent de la carte et de l’équipement. Pour les affectations actuelles, consulter **Options → Touches** quand cette page est disponible. Les outils de développement sont retirés de la version joueurs. Voir [project.godot](../project.godot), [les contextes de saisie](../scripts/bdd/data/touches.json) et [les réglages de la version joueurs](../scripts/bdd/data/joueurs.json).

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
| V, ou un clic sur la longue-vue dans le profil | la prendre en main, l'arme au dos ; de nouveau : la ranger ; si une attaque ne part pas, la ranger avec V |
| (longue-vue en main) | `Espace` : s'envoler et monter, `Maj` : descendre et se poser, `1` / `2` : vol moins vite / plus vite, maintenir clic gauche : tourner la vue, et le vol avec ; maintenir clic droit : viser ; en visée, la molette zoome et le clic gauche envoie une remarque avec sa capture (carte d'essai) |
| (longue-vue simple en main) | la même chose, sans voler, et le zoom s'arrête à vingt fois plus près et vingt fois plus loin ; dans le sac de chaque joueur dès le départ ; la divine, qui fait voler, est au maître du jeu |
| Glisser un sort sur une autre case | les échanger ; la touche reste à la case (carte d'essai) |
| Clic gauche maintenu | tourner la caméra autour du héros, sans changer sa route |
| Clic gauche bref sur un squelette, ou dans le vide | le prendre pour cible sans l'attaquer, ou lâcher la cible (carte d'essai) |
| Clic droit maintenu | tourner la caméra et le héros ensemble |
| Les deux boutons maintenus | avancer |
| Clic droit bref sur un squelette | le prendre pour cible (anneau rouge) ; sur la carte d'essai, lancer aussi l'attaque automatique |
| Tab / Maj+Tab | cibler l'ennemi suivant / précédent, selon les règles de ciblage de la carte |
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
| Entrée (développement) | ouvrir le terminal, le jeu se met en pause : `/aide`, `/vague 5`, `/vague stop`, `/geste regard`, `/kill`, `/immortel`, `/heros niveau=12`, `/objets_plafonner 60`, `/print` ou `/p` (`Tab` complète) ; la molette remonte dans les messages. « + » ajoute un onglet, double-clic pour le renommer ; l'onglet 1 est celui de l'assistant (carte d'essai ; partout avec `-- --terminal`) |
| F3 | capture d'écran, puis un commentaire facultatif : Entrée l'envoie, Échap envoie la capture seule (là où il y a le terminal) |
| F9 | couper ou remettre le son |
| F1 (développement) | interrupteurs et outils d'essai, aussi avec `/systeme` (carte d'essai) |
| F2 (développement) | passer de la liste « À tester » à la liste complète des essais, puis tout cacher (carte d'essai) |

La caméra et la souris marchent comme dans WoW : le clic gauche n'attaque pas.
