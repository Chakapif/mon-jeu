# À faire

Les questions de game design sont dans les [issues](https://github.com/Chakapif/mon-jeu/issues), les grands chantiers dans la [feuille de route](./ROADMAP.md). Ici, les tâches qui restent.

## À essayer en jouant

Testé sans fenêtre ; à juger à l'œil, à l'oreille et à la main.

- [ ] Combat : gestes, lisibilité des coups, difficulté, esquive des tirs
- [ ] Cible au clic droit : facile à prendre sur un squelette qui bouge ?
- [ ] Butin, sac et marchand : lisibilité, prix, gains
- [ ] Vitesse doublée, sur la carte d'essai : trop rapide ? (issue #2)
- [ ] Sons : niveau de la musique face aux bruitages, rythme des pas, points de boucle
- [ ] Interface : place, taille et couleurs des barres, boutons, panneaux et cartes
- [ ] Squelettes : plus de demi-tour en pente ni de blocage contre un tronc (issue #70)
- [ ] Fluidité : nombre d'images par seconde sur la machine de jeu
- [ ] Gorge de la rivière adoucie (issue #34)

## Carte de jeu (Chakapif)

Décisions dans la [feuille de route](./ROADMAP.md).

- [ ] Courbe d'expérience (`scripts/bdd/data/niveaux.json`, #47)
- [ ] Récompenses, textes et destinations de Maëlle (#62)
- [ ] Prix et proportions du butin (#9, #10)
- [ ] Règles définitives du combat (#90)
- [ ] Allumer les mécanismes sur la carte de jeu (#130)

## Carte d'essai et mécaniques communes (`@jalcim`)

- [ ] Vitesse réglable par carte : 5 et 3,5 m/s sur la carte de jeu (#2)
- [ ] Collisions du château ajustées aux murs (#86)
- [ ] Tout perdre à la mort (#7)
- [ ] Choix d'une amélioration tous les 10 niveaux (#47)
- [ ] Coffres, arme légendaire, lingot et piles de potions (#9, #12)
- [ ] Épée automatique et souffle, après les règles définitives (#90)

## Jeu

- [ ] Écran de crédits : les auteurs des icônes doivent être cités dans le jeu distribué
- [ ] Vraies classes, à la place de la classe de test « MJ » (issue #7)
- [ ] Brancher les clips utiles de `kaykit/character-animations` (voir [`assets/README_assets.md`](./assets/README_assets.md))

## Technique

- [ ] `verifier_monde.gd` annonce une bande de 4 m autour du couloir du château, mais vérifie seulement que rien ne coupe l'axe
- [ ] `verifier_terrain.gd` ne compare pas les couleurs
- [ ] Données : revoir le stockage si un des seuils de [`scripts/bdd/ECHELLE.md`](./scripts/bdd/ECHELLE.md) est franchi
