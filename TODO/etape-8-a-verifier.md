# Étapes 7 et 8 de Jeanzantest

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

Contrôle léger déjà fait : les 1004 scripts se chargent, les trois cartes s'ouvrent, `test_elephant_de_vague`, `test_partie_neuve` et `test_jeanzantest` passent.
Rien n'entre dans `main` avant la liste complète des tests.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`), les quatre groupes ci-dessous en premier.
- [ ] Nombres de dégâts, réunis à la main : `chiffres_degats`, `petits_nombres`, `signes_realistes`, `onglets_f1`, `choix_allumes`.
- [ ] Partie perdue et sauvegarde, réunies à la main : `coffre_jeanzantest`, `sans_hache`, `attentes_gardees`, `quitter_la_vague`, `ton_fantome`, `retour_sur`.
- [ ] Sorts et tirs : `sorts`, `elfe`, `boule_visee`, `magicien`, `pouvoirs`, `couleur_des_armes`, `coiffes`, `tenues_en_couleur`, `recharges`, `six_sorts`, `historique_mobs`.
- [ ] Vagues : `vagues_chateau`, `assaut`, `combat_du_lac`, `herse`, `gardiens_de_vague`, `tireurs_de_vague`, `esquive_des_tirs`, `danger`, `marche_foule`, `vagues`, `reglages_cartes`.

`sorts` a un contrôle qui dépend un peu du hasard (13 explosions entendues pour 14 demandées), rouge aussi sur `main` de temps en temps.

## Tests à écrire

- [ ] Partie neuve impossible à écrire sur le disque : le coffre, les talents et les dégâts du château doivent revenir.
- [ ] L'infobulle du coffre et la phrase de Luthien ne promettent plus de garder le coffre.
- [ ] `/vague` lancé pendant une autre vague ne la fait pas gagner.
- [ ] Le suivi « Gardiens et squelettes abattus » et la phrase après Cethiel.

## À regarder en jeu

- [ ] Vague 5 : les archers de l'éléphant tirent sans ligne jaune tant qu'ils sont dans la nacelle. Est-ce assez clair ?
- [ ] Vagues 11 et plus, avec la herse et les petits nombres : l'image reste-t-elle fluide ?
- [ ] Partie quittée après avoir tué un archer dans la nacelle : l'éléphant revient avec ses deux archers.
- [ ] Mort sur la carte d'essai : le fantôme, la copie avant la mort et le coffre gardé marchent comme avant.
- [ ] Panneau F1 sur les trois cartes : la taille des nombres de dégâts.

## Après la fusion

- [ ] Fermer #531 et #540, remplacées par celle-ci, et #537, corrigée ici.
- [ ] `main` aura avancé : relire `vagues_chateau.gd`, `elephant.gd`, `pouvoirs.gd` et `sauvegarde.gd` si elle les a touchés.
