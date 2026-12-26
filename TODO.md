# À faire

État au 26 décembre 2026. Les questions de game design restent dans les
[issues](https://github.com/Chakapif/mon-jeu/issues), ici ce sont les tâches.

## À vérifier en jouant

Tout a été testé sans fenêtre. Personne n'a encore regardé :

- [ ] le combat : geste d'attaque, lisibilité des coups, difficulté
- [ ] l'interface : place, taille et couleurs des barres, boutons et panneaux
- [ ] les ombres réduites (moins de cascades, portée 70 m) : coupure visible au loin ?
- [ ] les touches Q/E, A/D, et A/D avec le clic droit maintenu
- [ ] la gorge de la rivière adoucie (issue #34)

## Jeu

- [ ] Brancher les clips utiles du pack KayKit Character Animations (dans le dépôt,
      voir `assets/README_assets.md`). Il n'a pas de clip « Dash », seulement `Dodge_*`
- [ ] Sauvegarde : le code existe, le jeu ne l'utilise pas encore
- [ ] Remplir le sac, le journal et l'équipement : les panneaux s'ouvrent, vides
- [ ] Menu pause, et une touche pour « interagir » (E sert au pas chassé)
- [ ] Ennemis : abandon de la poursuite, retour au poste, coup dans le vide (issue #11)
- [ ] Équilibrage : le coup d'un squelette part au bout de 0,6 s et un coup reçu l'annule.
      En frappant toutes les 0,8 s, un ennemi seul n'arrive sans doute plus à toucher (issue #11)
- [ ] Vraies classes (guerrier, mage, elfe, orque), avec énergie et mana séparées.
      Pour l'instant : une seule barre appelée « mana », et la classe de test MJ (issue #7)
- [ ] Écran de crédits dans le jeu : les icônes sont sous licence CC BY, leurs auteurs doivent
      y être cités (`assets/icones/CREDITS.md`)
- [ ] Confirmer les valeurs provisoires des capacités (`scripts/bdd/data/capacites.json`, issue #8)
- [ ] Confirmer les valeurs provisoires des niveaux (`scripts/bdd/data/niveaux.json`, issue #47)

## Technique

- [ ] `verifier_monde.gd` annonce une bande de 4 m autour du couloir du château, mais
      vérifie seulement que rien ne coupe l'axe : choisir la bonne règle
- [ ] `verifier_terrain.gd` ne compare pas les couleurs, et ne voit pas une retouche
      à la main dans une zone déjà modifiée
- [ ] Mesurer les performances sur une machine avec carte graphique : les deux essais ont
      échoué, le gain des ombres réduites n'est pas prouvé (`scenes/bench.tscn`)
- [ ] Renommer les nœuds `Barbare*` de `main.tscn` : ce sont maintenant des squelettes
- [ ] Données : les dictionnaires JSON suffisent. À revoir si une table dépasse 10 000 entrées,
      un chargement 250 ms ou une sauvegarde 100 ms (`scripts/bdd/ECHELLE.md`)

## Branches à ne pas fusionner

`chantier-integration`, `integration-test` et `chantier-squelettes-wip` sont d'anciens essais de fusion, gardés pour
l'historique. Tout leur contenu utile est déjà dans `main`.
