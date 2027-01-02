# Les outils de développement

Ils servent à fabriquer et à vérifier le jeu. Aucun n'est dans une version exportée. Chacun dit son usage complet en tête
de fichier, ou dans le `LISEZMOI.md` de son dossier. Comment on travaille : [`REGLES_DE_TRAVAIL.md`](./REGLES_DE_TRAVAIL.md).
Tous les outils, un par ligne : [`TOUS_LES_OUTILS.md`](./TOUS_LES_OUTILS.md). Ce qu'il y a dans la banque : [`banque/LISTE.md`](./banque/LISTE.md).

| Outil | À quoi il sert |
|---|---|
| `verifier.sh` | vérifie tout le projet ([détail](./README_verification.md)) |
| `godot-tour` | lance plusieurs Godot chacun son tour, sans saturer la mémoire |
| `jouer_windows.sh` | depuis WSL, joue avec le Godot de Windows et sa carte graphique |
| `lire_partie.py` | raconte ce qui est arrivé dans une partie lancée avec `--debug` |
| `pilote_alpha.gd` | un joueur automatique joue l'histoire de la carte d'essai, d'une partie neuve à la fin, et en fait une table ([`pilote_alpha.json`](./pilote_alpha.json) : les étapes) |
| `verifier_traversee.py` | relit le journal d'une traversée du pilote de l'alpha : rouge si elle se dit « sans aide » et montre une commande ou une aide |
| [`porte_mcp/`](./porte_mcp/LISEZMOI.md) | branche l'assistant (Claude Code) sur la partie ouverte ; `.mcp.json` le lance tout seul |
| [`films/`](./films/LISEZMOI.md) | filme le jeu ; `montage.sh` colle plusieurs films, un titre avant chacun |
| `photo_modeles/photo_modeles.py` | photographie des modèles `.glb` dans la lumière du jeu, avec une silhouette de 1,80 m |
| [`matieres/`](./matieres/LISEZMOI.md) | mesure et corrige les matières trop sombres d'un modèle |
| `gestes/poser_gestes.py` | pose nos gestes sur un corps dont les os ont d'autres noms |
| `gestes/inventer.py`, `gestes/copier.py` | invente un geste ; recopie ceux d'une bête sur une autre (dans Blender) |
| [`sketchfab/`](./sketchfab/LISEZMOI.md) | cherche des modèles libres et contrôle leur licence |
| `equilibrage/simu_vagues.py` | ce que chaque vague prend à un joueur type, d'après les données du jeu |
| `equilibrage/simu_caracteristiques.py` | la même chose, avec un projet de caractéristiques |
| `poste/au-calme` | lance une commande en basse priorité, peu à la fois ; se met en silence pendant une partie |
| `poste/envoyer` | envoie une branche vers GitHub : une à la fois, après `depot/verifier_prive.py` |
| `poste/copie-legere` | une copie de travail git sans images ni modèles |
| `poste/noter` | une ligne par essai, décision ou travail, dans un historique qui reste sur le poste |
| `poste/degager-liaison` | répare WSL quand les programmes de Windows ne répondent plus |
| `depot/verifier_prive.py` | cherche clés, adresses et noms privés avant un enregistrement : ce dépôt est public |
| `depot/lister_outils.py` | réécrit le tableau de tous les outils d'après leurs en-têtes ; `--verifier` signale un en-tête manquant |
| `banque/lister.py` | réécrit la liste de la banque (nom, auteur, licence, lien) d'après ses `SOURCES.md` |
| `depot/controler_branche.py` | ce qu'une branche change, et ce qu'il faut regarder avant de la fusionner |
| `depot/perdu_entre.py` | ce qu'une version a perdu ou gagné par rapport à une autre : systèmes, commandes, valeurs |
| `depot/reunir` | réunit plusieurs branches en une nouvelle, sans toucher à la copie de travail |
| [`serveur/calcul`](./serveur/CALCUL.md) | joue tests, imports et photos sur un serveur, chacun à son tour |
| [`serveur/agents`](./serveur/CLAUDE_SUR_LE_SERVEUR.md) | fait travailler des agents Claude sur le serveur |
| `poste/regles` | montre à chacun, deux fois, les règles du moment qu'il n'a pas vues |

Chaque poste a ses propres dossiers et ses propres noms : copier [`reglages.exemple`](./reglages.exemple) dans
`~/.config/mon-jeu/outils.conf` et le changer là. Sans ce fichier, les outils prennent les valeurs de l'exemple.

Les simulations refont en court les règles du butin et des marchands : à reprendre si ces règles changent. Les autres
dossiers fabriquent un modèle ou un lieu précis.

## Les combats des quêtes : `pilote_combats/<quête>.gd`

Le pilote de l'alpha charge `pilote_combats/<identifiant de la quête>.gd` s'il existe (par exemple `04_le_phare.gd` : l'identifiant est le début de la clé d'étape, avant le `/`). C'est un `RefCounted`, créé une fois par quête, recréé après chaque mort. Le pilote l'appelle au début de chaque étape de cette quête :

- `func debut(pilote, etape: Dictionary) -> bool`. L'appel peut attendre (`await`). Vrai : le module prend l'étape. Faux : le pilote commun la joue.
- `func image(pilote, etape: Dictionary) -> bool`. Appelée à chaque image physique, sans `await`, tant qu'elle rend vrai, que l'étape n'a pas changé, que le héros vit, et au plus 900 s.
- `func fin(pilote, etape: Dictionary) -> void`. L'appel peut attendre. Les touches sont lâchées après.

`etape` est la fiche de l'étape (`id`, `type`, `cible`…) ; `pilote._histoire.deroulement.cle_de_l_etape()` donne la clé.

Ce qu'un module a le droit de faire : **lire** tout l'état du jeu, et **envoyer touches et souris** par le pilote :

- `pilote._touche(KEY_W, true)` tient une touche et `pilote._touche(KEY_W, false)` la lâche ;
- `await pilote._appuyer(KEY_1)` appuie une fois ;
- `await pilote._clic(point_ecran, MOUSE_BUTTON_RIGHT)` clique ;
- `pilote._orienter(vers)` tourne avec A et D (vrai quand c'est fait) ;
- `pilote._noter(texte)` écrit au journal.

Pour lire, il a `pilote._joueur`, `pilote._camera`, `pilote._ennemi_proche(m)`, `pilote._personnage()`, `pilote._prochain_pas(point)`, `pilote._temps`.

Interdit : aucune commande, aucune écriture d'un nœud du jeu (place, cap, vitesse, vie, objet, talent, étape), ni `_teleporter`, `_tricher`, `_soigner` ou `_tuer`. `verifier_traversee.py <journal> pilote_alpha.gd` rougit sur ces lignes. La mort n'est pas au module : le pilote compte, relève le héros et rejoue la quête.

