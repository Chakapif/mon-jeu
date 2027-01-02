# /restart sur Jeanzantest

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

`/restart` ouvre une partie neuve sans fermer le jeu, après une confirmation dans les 10 secondes.
Déjà passés : `test_restart`, `test_reglages_cartes`, `test_partie_neuve`, `test_compteur_cartes`, les 1124 scripts et les trois cartes.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `vagues_chateau`, `ecran_bilan`, `cethiel_au_reveil`, `quitter_la_vague`, `choix_recompense`, `terminal`, `chat_lisible`, `jeanzantest`.

## Tests à écrire

- [ ] Le chat ouvert devant les cartes : un clic sur une carte ne la prend pas.

## À corriger plus tard

- [ ] `/fin` tapée devant l'écran des cartes : l'écran de fin se ferme en enlevant la pause (`scripts/ecran_bilan.gd`, `_fermer()`), et le jeu repart derrière les cartes encore ouvertes.

## À regarder en jeu

- [ ] Taper `/restart` deux fois : la carte se recharge sans écran noir ni « Tu es mort ». L'attente se voit-elle trop ?
- [ ] Devant l'écran des cartes, `Entrée` ouvre maintenant le chat par-dessus : tout se lit-il bien ?
- [ ] Pendant la scène du sorcier et pendant un coup de foule au ralenti : son et vitesse redeviennent normaux.

## À savoir

- Jeanzantest n'a pas d'écran de talents (`arbre_talents` est éteint ici) : seul l'écran des cartes est concerné.
- Le record de la partie abandonnée compte, comme à la mort.
- Les îles déjà sorties de l'eau y restent, comme après une mort.
