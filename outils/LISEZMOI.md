# Les outils de développement

Ils servent à fabriquer et à vérifier le jeu. Aucun n'est dans une version exportée. Chacun dit son usage complet en tête
de fichier, ou dans le `LISEZMOI.md` de son dossier.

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

Les simulations refont en court les règles du butin et des marchands : à reprendre si ces règles changent. Les autres
dossiers fabriquent un modèle ou un lieu précis.
