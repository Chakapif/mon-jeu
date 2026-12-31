# L'assistant agit dans la partie ouverte

Le jeu tourne, l'assistant lit ou change la partie : « ramène mes objets au niveau 60 »,
sans fermer le jeu ni toucher au fichier de sauvegarde.

```
assistant  <- MCP (stdio) ->  serveur.py  <- messages/porte*.json(l) ->  scripts/porte_mcp.gd
```

- `serveur.py` : le serveur MCP, avec la bibliothèque officielle. Il ne connaît aucune
  action : il traduit en outils celles que le jeu annonce.
- `passage.py` et `scripts/passage_fichiers.gd` : ce qui relie les deux. Des fichiers, lus
  dix fois par seconde : le jeu tourne sous Windows, l'assistant sous WSL, et un port
  demanderait d'ouvrir le pare-feu.
- `lancer.sh` : démarre le serveur, et installe ce qui lui manque la première fois.
- `scripts/commandes_terminal.gd` : la liste fermée des actions, la même que celle du chat
  (`/kill`, `/systeme`...). Une action de plus s'ajoute là, nulle part ailleurs.

## Brancher l'assistant

Rien à installer à la main. Le fichier `.mcp.json`, à la racine du dépôt, dit à Claude Code de lancer
`lancer.sh`, qui prépare l'environnement Python s'il manque (`~/.venvs/porte-mcp`, versions fixées par
`requirements.txt`), puis démarre `serveur.py`.

**Avant d'accepter** : cela installe une trentaine de bibliothèques Python dans `~/.venvs/porte-mcp` et nulle part
ailleurs ; ensuite l'assistant peut lire et changer la partie ouverte sur la carte d'essai (objets, vie, niveau, lieu,
systèmes allumés), après l'avoir copiée. On peut refuser sans rien perdre : le jeu, Godot et le dépôt marchent pareil.

1. Ouvrir Claude Code dans le dossier du dépôt (Linux, macOS ou WSL, avec git et Python 3.10 au moins). Il demande
   une fois si le serveur « mon-jeu » peut servir : accepter.
2. Lancer le jeu avec `--terminal`, sur la carte d'essai. Les outils apparaissent d'eux-mêmes.
   Sur Jeanzantest, il faut une option de plus : voir plus bas.

La toute première fois, l'installation prend une minute, et Claude Code peut se lasser avant la fin : elle
finit quand même, et `/mcp` reconnecte. Pour la faire d'avance :

```
outils/porte_mcp/lancer.sh --preparer
```

Si ça ne marche pas : `~/.venvs/porte-mcp.log` dit ce qui a manqué. Pour revenir sur un refus :
`claude mcp reset-project-choices`. Le dossier `messages/` du jeu est trouvé tout seul, sous Linux comme sous
Windows vu de WSL ; sinon, la variable `MON_JEU_MESSAGES`, ou `--dossier <chemin>` à la suite de `lancer.sh`.

Sans Claude Code, `.mcp.json` ne sert à rien et ne gêne rien : ni Godot ni le jeu ne le lisent.

## Sur Jeanzantest, dans les essais seulement

```
<godot> --path <dossier du jeu> -- --carte=jeanzantest --terminal --porte-d-essai
```

Sans `--porte-d-essai`, une partie de Jeanzantest n'a ni porte, ni fichier, ni action, même avec `--terminal`.
Un jeu exporté ne l'écoute pas.

| Pour | Action | Paramètres |
|---|---|---|
| lire l'état | `etat` | aucun ; `assaut` dit la vague, le château, le coin ouvert, et si la partie est un essai |
| niveau, vie, pièces | `heros` | `{"niveau": 10, "vie": 500, "pieces": 12345}`, un seul suffit ; les pièces en cuivre |
| donner un objet | `objet_donner` | `{"objet": "arc", "rarete": "legendaire"}` ; pas de `niveau` sur cette carte |
| toute une classe, d'une couleur | `style` | `{"mots": "elfe violet"}` : guerrier, elfe ou mage, du blanc à l'orange |
| lancer une vague | `vague` | `{"mots": "5"}` |
| l'arrêter, et fermer le coin ouvert | `vague` | `{"mots": "stop"}` |
| ouvrir une épreuve | `epreuve` | `{"mots": "1"}`, de 1 à 4 |

- Ce sont les commandes du chat, et les autres y sont aussi (`carte`, `ulti`, `kill`...).
- Une action refusée dit pourquoi, et rien n'a changé. Tant que le héros est mort, tout est refusé, sauf lire.
- Dès qu'une action a changé la partie, elle ne compte plus pour le record. La partie suivante, si.

## Ce qui protège la partie

- Fermée par défaut : il faut `--terminal`, une carte au système `actions_essai` (la carte
  d'essai) et un jeu lancé depuis ses sources. Jeanzantest demande en plus `--porte-d-essai`.
  Jamais sur la carte de jeu ni dans une version publiée.
- Rien n'écoute sur le réseau. Chaque demande porte un secret tiré à chaque lancement : une
  vieille demande ne peut pas agir sur une autre partie. Il est écrit dans le dossier du
  joueur : il ne protège pas d'un programme qui lit déjà ses fichiers.
- Une liste d'actions, des paramètres vérifiés, jamais de code à exécuter. Ni la porte ni le
  serveur ne lancent de programme ; ils n'écrivent que dans le dossier `messages/` du jeu et à
  côté de sa sauvegarde. Les trois tests le vérifient. `lancer.sh`, lui, ne fait qu'installer
  la bibliothèque et démarrer le serveur.
- Avant le premier changement, la partie est écrite puis copiée à côté d'elle-même
  (`sauvegarde.json.avant-assistant-<heure>`, les 10 dernières). Sans copie, rien ne change.
  Une partie commencée après une mort a la sienne.
  Pour revenir en arrière : fermer le jeu, puis remettre la copie à la place.
  Prise en plein combat final, la copie compte comme une mort quand on la relit, comme si on
  avait quitté le combat.
- `poser` ne prend qu'un nom de la liste fermée `maquette.json`, un point et un angle bornés. Ce qui
  est posé s'écrit à part de la partie.
- Une capture ne montre pas le chat, et aucune action ne lit ses onglets privés.
- Chaque action s'affiche dans l'onglet 1 du chat, et au journal de partie avec `--debug`.
  Celles de la liste « à tester » y sont notées sans leurs paramètres : la liste lit ce
  journal, une ligne demandée ici se cocherait toute seule.

## Tester

```
~/.venvs/porte-mcp/bin/python outils/porte_mcp/test_serveur.py          # avec un faux jeu
GODOT=<godot> ~/.venvs/porte-mcp/bin/python outils/porte_mcp/test_bout_en_bout.py  # avec le vrai, sans fenêtre
godot --headless --path . -s res://scripts/test_porte_mcp.gd            # le côté du jeu
godot --headless --path . -s res://scripts/test_porte_jeanzantest.gd -- --terminal --porte-d-essai  # sur Jeanzantest
```
