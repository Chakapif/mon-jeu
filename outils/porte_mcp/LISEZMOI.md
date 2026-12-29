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
- `scripts/commandes_terminal.gd` : la liste fermée des actions, la même que celle du chat
  (`/kill`, `/systeme`...). Une action de plus s'ajoute là, nulle part ailleurs.

## Installer

```
python3 -m venv ~/.venvs/porte-mcp          # ou virtualenv
~/.venvs/porte-mcp/bin/pip install -r outils/porte_mcp/requirements.txt
```

Puis le déclarer dans Claude Code, depuis le dossier du dépôt :

```
claude mcp add mon-jeu -- ~/.venvs/porte-mcp/bin/python "$PWD/outils/porte_mcp/serveur.py"
```

Lancer le jeu avec `--terminal`, sur la carte d'essai. Les outils apparaissent d'eux-mêmes ;
sinon, `/mcp` reconnecte. Le dossier `messages/` du jeu est trouvé tout seul, sous Linux
comme sous Windows vu de WSL ; sinon, `--dossier <chemin>` ou la variable `MON_JEU_MESSAGES`.

## Ce qui protège la partie

- Fermée par défaut : il faut `--terminal`, une carte au système `actions_essai` (la carte
  d'essai) et un jeu lancé depuis ses sources. Jamais sur la carte de jeu ni dans une
  version publiée.
- Rien n'écoute sur le réseau. Chaque demande porte un secret tiré à chaque lancement : une
  vieille demande ne peut pas agir sur une autre partie. Il est écrit dans le dossier du
  joueur : il ne protège pas d'un programme qui lit déjà ses fichiers.
- Une liste d'actions, des paramètres vérifiés, jamais de code à exécuter. Ni la porte ni le
  serveur ne lancent de programme ; ils n'écrivent que dans le dossier `messages/` du jeu et à
  côté de sa sauvegarde. Les trois tests le vérifient.
- Avant le premier changement, la partie est écrite puis copiée à côté d'elle-même
  (`sauvegarde.json.avant-assistant-<heure>`, les 10 dernières). Sans copie, rien ne change.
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
<venv>/bin/python outils/porte_mcp/test_serveur.py                      # avec un faux jeu
GODOT=<godot> <venv>/bin/python outils/porte_mcp/test_bout_en_bout.py   # avec le vrai, sans fenêtre
godot --headless --path . -s res://scripts/test_porte_mcp.gd            # le côté du jeu
```
