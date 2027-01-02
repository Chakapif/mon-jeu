# Rendu 3D du prototype

Sur `main` à `57c05b01f`, **Compatibility est le rendu de référence de la carte d’essai et le choix par défaut de l’export**. L’équipe a réglé la lumière et les matériaux avec les lanceurs et les captures en OpenGL. La [PR nº 1531](https://github.com/Chakapif/mon-jeu/pull/1531) explique la relance depuis l’accueil. La [PR nº 1699](https://github.com/Chakapif/mon-jeu/pull/1699) introduit le choix de départ dans l’export.

Ces choix visent à retrouver les mêmes conditions visuelles. Les [mesures Windows](performances.md#mesures-en-fenêtre-sous-windows) ont toutes été prises en Compatibility. Elles ne comparent pas les deux rendus et ne permettent pas d’attribuer le choix historique à une machine particulière.

## Quel rendu tourne réellement ?

| Départ | Comportement attendu |
|---|---|
| Éditeur avec F5 | Sur PC, Godot démarre normalement en Forward+ si la configuration le permet. Le réglage `.template` de [project.godot](../project.godot#L286) concerne l’export. |
| Accueil puis carte d’essai ou Grand Siège | Si le rendu diffère, [relance_rendu.gd](../scripts/relance_rendu.gd) peut proposer de relancer en `gl_compatibility`. [rendu.json](../scripts/bdd/data/rendu.json) couvre aussi les mondes déclarés sur le modèle de l’essai. |
| Accueil puis Jeanzantest ou carte de jeu | Ces cartes gardent le rendu du lancement. Après une relance pour l’essai, le jeu peut revenir au rendu d’origine. |
| [Lanceur Windows depuis WSL](../outils/jouer_windows.sh) | Il demande explicitement `gl_compatibility` par défaut. L’option `--rendu` accepte aussi `forward_plus` et `mobile`. |
| [Version joueurs](../outils/livraison/README.md) | Le réglage `renderer/rendering_method.template` demande directement Compatibility. Le choix automatique de la qualité intervient ensuite. |

Le choix de relance est conservé dans `user://rendu.cfg`. Il se règle dans **Échap → Options → Rendu de nos cartes**. Une méthode ou un pilote demandé explicitement au lancement empêche la première relance automatique. Il en va de même pour `--headless` et `MON_JEU_RELANCE=non`.

Pour identifier le rendu, lire la ligne de démarrage de Godot qui nomme le périphérique, puis les catégories `[image]` et `[rendu]` dans le [journal de partie](../scripts/README_debug.md). En cas de relance, retenir le processus qui a ouvert la carte. Sur un portable équipé de deux cartes graphiques, la puce qui pilote l’écran peut différer de celle que Godot emploie pour dessiner la scène.

## Rendu, résolution et qualité

- **Méthode de rendu.** Compatibility et Forward+ déterminent quelles fonctions graphiques sont disponibles. Passer de l’une à l’autre peut modifier les lumières et l’apparence des effets.
- **Qualité de l’image.** [reglages_image.gd](../scripts/reglages_image.gd) ajuste l’échelle de la vue 3D, sans réduire celle de l’interface. Les [réglages](../scripts/bdd/data/reglages_image.json) plafonnent la largeur à 1 480 pixels en qualité moyenne et 1 280 en qualité basse. La qualité haute conserve la largeur de la fenêtre. Les ombres et la synchronisation de l’écran ont leurs propres réglages.
- **Première ouverture.** [carte_graphique.gd](../scripts/carte_graphique.gd) consulte le nom de la carte et du fabricant, puis la RAM du système. Dans un export, il conserve une qualité déjà enregistrée dans `user://reglages.cfg`. Depuis les sources, il indique dans le journal la qualité qu’il aurait choisie.

**Cas d’un portable ancien.** Dans [carte_graphique.json](../scripts/bdd/data/carte_graphique.json), la dernière catégorie, `forte`, reçoit les noms qui n’ont correspondu à aucune des catégories précédentes. Une carte ancienne y arrive donc par défaut, même avec peu de mémoire. Le critère de mémoire porte sur la RAM du système, sans tenir compte de la mémoire vidéo. Le journal des sources annonce donc une qualité haute théorique, alors que l’essai observé utilise une qualité moyenne. Le classement automatique ne mesure pas les capacités de la carte.

## Contraintes visibles dans le code

| Contrainte | Réponse du projet | Conséquence pratique |
|---|---|---|
| En Compatibility, huit lumières omnidirectionnelles par surface avec le réglage par défaut de [Godot](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-rendering-limits-opengl-max-lights-per-object) | La [cour du château](../scripts/test_chateau_nord.gd#L280) prévoit huit lampes pour au moins 26 torches. Dans [l’église](../scripts/lieux/eglise/eglise.gd#L225), certaines flammes restent visibles sans éclairer. | La limite est réglable et s’applique à une surface. La scène entière peut comporter davantage de lampes. |
| Les ombres demandent du travail supplémentaire | [lumieres_a_ombre.gd](../scripts/lumieres_a_ombre.gd) sépare la distance des ombres de celle des lumières. | En cas de disparition à distance, regarder [les seuils et exceptions](../scripts/bdd/data/lumieres_a_ombre.json) avant de modifier les modèles. |
| La première utilisation d’un matériau peut bloquer le dessin | [prechauffage.gd](../scripts/prechauffage.gd) tourne la caméra derrière l’écran de chargement. [prechauffage_effets.gd](../scripts/prechauffage_effets.gd) prépare certains effets. | Ce qui n’a jamais été dessiné peut encore provoquer un arrêt. Forward+ dispose de mécanismes de [précompilation](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) différents. |
| Les projections au sol de type `Decal` ne sont pas disponibles en Compatibility | [effets_danger.gd](../scripts/effets_danger.gd) construit des zones qui épousent le relief. | Un changement de rendu ne convertit pas ces effets automatiquement. Leur lisibilité reste à juger sur un sol en pente. |

## Quand réexaminer Forward+ ?

Pour évaluer un concept, garder le rendu de référence tant que les gestes et les effets restent lisibles. Une comparaison ciblée devient utile si une limite précise empêche de juger une scène, par exemple des signaux lumineux concurrents sur le même sol. Le [comparatif de Godot](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html) décrit les possibilités de chaque méthode.

[preuve.sh](../outils/rendu/preuve.sh) prépare des captures comparables à cadrage, taille et heure du jeu constants. Pour comparer la fluidité, relever aussi le pilote, la résolution 3D réelle, les ombres et les [temps de la première apparition puis des suivantes](performances.md#comment-établir-une-régression). Un changement de rendu ne retire pas les appels synchrones de chargement du modèle du navire.
