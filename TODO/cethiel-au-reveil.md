# Cethiel au réveil

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

Une partie neuve reprenait le combat contre Cethiel de la partie perdue, sur Jeanzantest.
Le test `test_cethiel_au_reveil` rejoue les trois chemins, et le combat quitté sans mourir.
Déjà passés : ce test, `evenement_manche`, `combat_du_lac`, les 1010 scripts et les trois cartes.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `quitter_la_vague`, `vagues_chateau`, `vagues_fortes`, `vie_de_cethiel`, `ecran_bilan`, `partie_neuve`, `jeanzantest`.

## À regarder en jeu

- [ ] Mourir contre Cethiel, fermer l'écran de bilan : la partie neuve est calme, sans dragon.
- [ ] Les îles déjà sorties de l'eau y sont encore dans la partie neuve. Est-ce bien voulu ?
