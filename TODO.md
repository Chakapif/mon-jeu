# À faire

Les questions de game design sont dans les [issues](https://github.com/Chakapif/mon-jeu/issues), les grands chantiers dans la [feuille de route](./ROADMAP.md). Ici, les tâches qui restent.

## À essayer en jouant

Testé sans fenêtre ; à juger à l'œil, à l'oreille et à la main.

- [ ] Combat : gestes, lisibilité des coups, difficulté, esquive des tirs
- [ ] Cible au clic droit : facile à prendre sur un squelette qui bouge ?
- [ ] Butin, sac et marchand : lisibilité, prix, gains
- [ ] Vitesse doublée : trop rapide ? (issue #2)
- [ ] Sons : niveau de la musique face aux bruitages, rythme des pas, points de boucle
- [ ] Interface : place, taille et couleurs des barres, boutons, panneaux et cartes
- [ ] Squelettes : plus de demi-tour en pente ni de blocage contre un tronc (issue #70)
- [ ] Fluidité : nombre d'images par seconde sur la machine de jeu
- [ ] Gorge de la rivière adoucie (issue #34)

## Jeu

- [ ] Écran de crédits : les auteurs des icônes doivent être cités dans le jeu distribué
- [ ] Donner un effet aux niveaux (`scripts/bdd/data/niveaux.json`, issue #47)
- [ ] Confirmer les valeurs des capacités (`scripts/bdd/data/capacites.json`, issue #8)
- [ ] Vraies classes, à la place de la classe de test « MJ » (issue #7)
- [ ] Brancher les clips utiles de `kaykit/character-animations` (voir [`assets/README_assets.md`](./assets/README_assets.md))

## Technique

- [ ] `verifier_monde.gd` annonce une bande de 4 m autour du couloir du château, mais vérifie seulement que rien ne coupe l'axe
- [ ] `verifier_terrain.gd` ne compare pas les couleurs
- [ ] Données : revoir le stockage si un des seuils de [`scripts/bdd/ECHELLE.md`](./scripts/bdd/ECHELLE.md) est franchi
