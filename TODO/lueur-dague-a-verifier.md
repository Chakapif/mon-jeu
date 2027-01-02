# Lueur de la dague

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

L'étape 8 de Jeanzantest (`505c8fc7f`) est réunie dans la branche, sans conflit.
Les tests tournent sans image : personne n'a encore vu la lueur à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] De jour et de nuit : elle se remarque sans éblouir. Force et couleur sont en haut de `scripts/lueur_dague.gd`.
- [ ] Pendant une vague, des squelettes sont presque toujours à moins de 15 m : est-ce qu'elle s'éteint assez souvent pour rester une surprise ? La distance est dans `scripts/bdd/data/styles.json`.
- [ ] La toute première fois qu'elle s'allume : pas d'à-coup dans l'image.

## Tests passés le 30/12, sans fenêtre

- [x] La liste complète, 401 tests, avec `sorts`, `pouvoirs` et `apparence_luthien` en premier.
- [x] Tous les scripts se chargent, les quatre scènes démarrent, la géométrie du monde est bonne.
- [x] Aucun rouge ne vient de la lueur : ceux qui restent sont rouges aussi sur l'étape 8 sans elle.

`sorts` et `boss_final_feu` ont été rouges une fois, puis verts : ils dépendent un peu du hasard.

## Rouges de l'étape 8, verts sur `main` : corrigés dans la réunion de la nuit

- [x] `grand_siege`, `longue_vue_siege`, `missions` : `scripts/ennemi.gd` lit `marche.chasseur`, que `scripts/mission.gd` n'a pas. Un ennemi en mission ne frappe plus sa cible. `grand_siege_combat` a la même erreur.
- [x] `decouverte` : le test attend que la mort ne fasse tout perdre que sur la carte d'essai.
- [x] `vagues_chateau`, `quitter_la_vague`, `marche_foule`, `geants_chateau`, `geants_par_nom`, `signes_realistes`, `ton_fantome`.

## Déjà rouges sur `main`

- [ ] `bois`, `curseur`, `coup_donne`, `coups_essai` : `scripts/liste_a_tester.gd` écrit au journal alors que la carte est déjà quittée.
- [ ] `duel_dragons`, de temps en temps. Vu une fois ici : un rocher retiré reste dans la liste de `scripts/bucheron.gd`, le même code que sur `main`. Trop long d'un seul coup, il a été découpé et passe.
- [ ] `boss_final_terre`, `chateau_cassable`, `mur_en_u`, `voix_coupee`.
