# Lueur de la dague : à vérifier avant la fusion

Contrôle léger déjà fait : tous les scripts se chargent, les trois cartes s'ouvrent, `test_lueur_dague`, `test_bulle` et `test_jeanzantest` passent.
Les tests tournent sans image : personne n'a encore vu la lueur à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] De jour et de nuit : elle se remarque sans éblouir. Force et couleur sont en haut de `scripts/lueur_dague.gd`.
- [ ] Pendant une vague, des squelettes sont presque toujours à moins de 15 m : est-ce qu'elle s'éteint assez souvent pour rester une surprise ? La distance est dans `scripts/bdd/data/styles.json`.
- [ ] La toute première fois qu'elle s'allume : pas d'à-coup dans l'image.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`), avec `sorts`, `pouvoirs` et `apparence_luthien` en premier.
