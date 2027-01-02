# Les outils de développement

Ces scripts servent à fabriquer et à vérifier le jeu. La [copie d’export](livraison/README.md) écarte `outils/` avec une exception pour `terrain_modifications.json`, lu par le jeu. Les consignes d’utilisation figurent en tête de script ou dans le guide du dossier. Consulter les [règles de travail](REGLES_DE_TRAVAIL.md).
Tous les outils, un par ligne : [`TOUS_LES_OUTILS.md`](./TOUS_LES_OUTILS.md). Ce qu'il y a dans la banque : [`banque/LISTE.md`](./banque/LISTE.md).

## Diagnostic technique

Choisir l’instrument d’après la question. Les résultats à distinguer sont décrits dans [Performances et limites des mesures](../docs/performances.md).

| Besoin | Outil ou guide |
|---|---|
| Charger les scripts et repérer les appels incompatibles avec un export | [verifier_scripts.gd](verifier_scripts.gd) |
| Vérifier les scènes, tests et invariants du monde | [Procédure complète](README_verification.md) |
| Comparer les deux premières ouvertures | [mesure_premiere_partie.sh](rendu/mesure_premiere_partie.sh) |
| Isoler foule, décor, ombres ou premier affichage d’un lieu | [mesure_lenteur.gd](rendu/mesure_lenteur.gd), [mesure_ombres.gd](rendu/mesure_ombres.gd), [mesurer_arrivee.gd](mesurer_arrivee.gd) |
| Distinguer copie de source et ressource chargée | [Relevé des doublons](../docs/doublons.md) |
| Préparer un paquet joueurs | [Guide d’export](livraison/README.md) et [modèle de la notice](livraison/INSTALLATION.md) |

## Fabrication et exploitation

| Outil | À quoi il sert |
|---|---|
| `verifier.sh` | vérifie tout le projet ([détail](./README_verification.md)) |
| `godot-tour` | lance plusieurs Godot chacun son tour, sans saturer la mémoire |
| `jouer_windows.sh` | depuis WSL, joue avec le Godot de Windows et sa carte graphique |
| `lire_partie.py` | raconte ce qui est arrivé dans une partie lancée avec `--debug` |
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
| `remerciements/fabriquer.py` | réécrit `REMERCIEMENTS.md` d'après les crédits d'`assets/` et dit quel auteur n'a pas de lien ou de licence ; `--verifier` dit s'il n'est plus à jour |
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
