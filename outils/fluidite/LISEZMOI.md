# Mesurer la fluidité du jeu

Tout se joue sans fenêtre, sur le serveur : scripts et physique seulement. La carte graphique se mesure sur un vrai poste
(`carte_graphique.gd`, et `outils/rendu/`). Une mesure compte si elle est faite trois fois, sur une machine au calme, avec un « témoin » stable.

| Question | Commande |
|---|---|
| Combien de cœurs prend une partie ? | `python3 -I outils/fluidite/coeurs.py siege` (ou `cour`, `lande`) |
| Combien dure une image ? | `godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/partie.gd -- siege 20` |
| Que coûtent les gestes, les os, les ennemis ? | la même, avec `sans` à la fin |
| Quels scripts coûtent le plus ? | `bash outils/fluidite/profil.sh siege 60 p1.txt`, trois fois, puis `python3 -I outils/fluidite/lire_profil.py p1.txt p2.txt p3.txt` |
| Que coûte un pas d'ennemi, et où ? | `godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/pas_au_sol.gd` |
| Où passe le temps de la carte graphique ? | sur un vrai poste, au calme : `godot --path . --gpu-profile --audio-driver Dummy -s res://outils/fluidite/carte_graphique.gd` |
| La façon de bouger a-t-elle changé ? | `allure.gd -- avant.json`, `allure.gd -- apres.json`, puis `comparer_allure.py avant.json apres.json` |
| Combien de matières se fabriquent encore en jeu ? | avec un écran virtuel : `godot --path . --resolution 320x180 --audio-driver Dummy -s res://outils/fluidite/arrets.gd` |
| Que coûte ce qui vit loin du héros ? | `loin.gd` (pas encore joué) |
| L'image a-t-elle changé entre deux versions ? | `vues.gd`, puis `serveur/planche.py` |
| Que voit-on pendant un chargement ou un changement de carte ? | `chargement.gd`, `passage_vue.gd` |

`serveur/` : les suites de commandes jouées sur le serveur de calcul, une par question.

**Pièges connus**
- Le profileur ralentit tout : il classe les scripts, il ne donne pas la durée d'une vraie image.
- Le moniteur de physique de Godot se trompe : on chronomètre chaque image.
- Essayer plusieurs réglages toujours dans le même ordre fausse la mesure : l'un peut laisser le personnage en l'air, et
  tous les suivants paraissent rapides. `pas_au_sol.gd` mélange l'ordre et repose le personnage à chaque fois.
