# /restart sur Jeanzantest : à vérifier avant la fusion

`/restart` ouvre une partie neuve sans fermer le jeu, après une confirmation dans les 10 secondes.
Déjà passés : `test_restart`, `test_partie_neuve`, `test_compteur_cartes`, les 1124 scripts et les trois cartes.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `reglages_cartes` (la nouvelle commande y est ajoutée), `vagues_chateau`, `ecran_bilan`, `cethiel_au_reveil`, `quitter_la_vague`, `choix_recompense`, `terminal`, `chat_lisible`, `jeanzantest`.

## Tests à écrire

- [ ] `/restart` quand la partie neuve ne peut pas s'écrire sur le disque : la vague s'arrête, comme après une mort, mais le héros reste où il est.
- [ ] Pareil avec `tout_perdu_a_la_mort` éteint dans F1.
- [ ] Le chat ouvert devant les cartes : un clic sur une carte ne la prend pas.

## À regarder en jeu

- [ ] Taper `/restart` deux fois : la carte se recharge sans écran noir ni « Tu es mort ». L'attente se voit-elle trop ?
- [ ] Devant l'écran des cartes, `Entrée` ouvre maintenant le chat par-dessus : tout se lit-il bien ?
- [ ] Pendant la scène du sorcier et pendant un coup de foule au ralenti : son et vitesse redeviennent normaux.

## À savoir

- Jeanzantest n'a pas d'écran de talents (`arbre_talents` est éteint ici) : seul l'écran des cartes est concerné.
- Le record de la partie abandonnée compte, comme à la mort.
- Les îles déjà sorties de l'eau y restent, comme après une mort.
