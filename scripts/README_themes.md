# Thèmes de l'interface

Le bouton sous la minimap change de thème : clic gauche, suivant ; clic droit, précédent. Le
choix est gardé dans `user://reglages.cfg`, section `[interface]`.

## Ajouter un thème (sans code)

1. Faire une ressource `themes/<nom>.tres` (dans l'éditeur, ou en ajoutant une palette à
   `scripts/generer_themes.gd`).
2. Ajouter une entrée dans `scripts/bdd/data/themes.json` : `id`, `nom`, `theme`, `police`
   (facultative) et `curseurs` (`normal`, `main`, `epee`, `bulle`, chacun avec `image` et
   `point`, le pixel qui clique).
3. Lancer `scripts/test_themes.gd` : il vérifie le chargement, les contrastes (4,5 pour 1) et
   les débordements.

Le thème est posé sur la racine de chaque interface : un nouveau panneau en hérite sans rien
déclarer. Deux règles : les boutons restent foncés à texte clair (les icônes des cases sont
blanches), et un nœud nommé dans `variantes` (les barres de vie, de mana, d'expérience) perd
ses styles de scène au profit de ceux du thème.
