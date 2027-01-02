# L'assistant agit dans la partie ouverte

L’assistant envoie une action à la partie ouverte. Le serveur Python ne modifie pas directement le JSON du personnage. **Une action peut être enregistrée sur disque par le jeu.** Avant de l’utiliser, identifier la carte et le [fichier de partie actif](../../scripts/README_donnees.md#fichiers-et-reprise).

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

La toute première fois, l'installation prend une minute, et Claude Code peut se lasser avant la fin : elle
finit quand même, et `/mcp` reconnecte. Pour la faire d'avance :

```
outils/porte_mcp/lancer.sh --preparer
```

Si ça ne marche pas : `~/.venvs/porte-mcp.log` dit ce qui a manqué. Pour revenir sur un refus :
`claude mcp reset-project-choices`. Le dossier `messages/` du jeu est trouvé tout seul, sous Linux comme sous
Windows vu de WSL ; sinon, la variable `MON_JEU_MESSAGES`, ou `--dossier <chemin>` à la suite de `lancer.sh`.

Sans Claude Code, `.mcp.json` ne sert à rien et ne gêne rien : ni Godot ni le jeu ne le lisent.

## Ce qui protège la partie

- Fermée par défaut : il faut `--terminal`, une carte au système `actions_essai` (la carte
  d'essai) et un jeu lancé depuis ses sources. Jamais sur la carte de jeu ni dans une
  version publiée.
- Rien n'écoute sur le réseau. Chaque demande porte un secret tiré à chaque lancement : une
  vieille demande ne peut pas agir sur une autre partie. Il est écrit dans le dossier du
  joueur : il ne protège pas d'un programme qui lit déjà ses fichiers.
- Une liste d'actions, des paramètres vérifiés, jamais de code à exécuter. Ni la porte ni le
  serveur ne lancent de programme ; ils n'écrivent que dans le dossier `messages/` du jeu et à
  côté de sa sauvegarde. Les trois tests le vérifient. `lancer.sh`, lui, ne fait qu'installer
  la bibliothèque et démarrer le serveur.
- [La porte](../../scripts/porte_mcp.gd#L97) valide les paramètres puis demande une copie avant la première action qui modifie une partie dont la sauvegarde est active. Si cette copie échoue, l’action est refusée. Pour une partie sans sauvegarde active, cette protection ne s’applique pas. Après une modification réussie, le jeu demande une sauvegarde.
- [Sauvegarde.copier_la_partie](../../scripts/sauvegarde.gd#L807) écrit la partie puis conserve jusqu’à dix copies voisines du type `sauvegarde.json.avant-assistant-<heure>`. Les actions suivantes de la même instance de la porte ne créent pas chacune un point de retour. Pour restaurer, fermer le jeu, conserver l’état actuel à part et remettre la copie choisie sous le nom du fichier actif. Une copie prise en plein combat final garde la marque de sortie à risque.
- `poser` ne prend qu'un nom de la liste fermée `maquette.json`, un point et un angle bornés. Ce qui
  est posé s'écrit à part de la partie.
- Une capture ne montre pas le chat, et aucune action ne lit ses onglets privés.
- Chaque action s'affiche dans l'onglet 1 du chat, et dans le [journal de partie](../../scripts/README_debug.md#quand-le-journal-est-actif) lorsqu’il est actif.
  Celles de la liste « à tester » y sont notées sans leurs paramètres : la liste lit ce
  journal, une ligne demandée ici se cocherait toute seule.

## Tester

```
~/.venvs/porte-mcp/bin/python outils/porte_mcp/test_serveur.py          # avec un faux jeu
GODOT=<godot> ~/.venvs/porte-mcp/bin/python outils/porte_mcp/test_bout_en_bout.py  # avec le vrai, sans fenêtre
godot --headless --path . -s res://scripts/test_porte_mcp.gd            # le côté du jeu
```
