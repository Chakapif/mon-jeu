# La créature de feu qui sort de terre

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

Contrôle léger déjà fait : tous les scripts se chargent, les trois cartes s'ouvrent, `test_sortie_de_terre` et `test_assaut` passent.

## Tests à passer

- [ ] Vagues, après l'arrivée de la créature aux vagues 8 et 9 : `vagues_chateau`, `elephant_de_vague`, `danger`, `herse`, `tireurs_de_vague`, `esquive_des_tirs`, `marche_foule`, `quitter_la_vague`, `gardiens_de_vague`.
- [ ] L'infernal ailleurs : `infernal`, `geants_chateau`, `geants_vague`, `reglages_cartes`.
- [ ] `geants_par_nom` : deux contrôles sur les archers de l'éléphant étaient déjà rouges avant ce travail (la partie gardée, et leur route vers le château).

## À regarder en jeu

- [ ] `/niveau 11` puis `/vague 8` : le sol rouge se voit-il assez tôt, de loin et au milieu de la foule ?
- [ ] Sa vie, provisoire : 3420 à la vague 8 au niveau 11, contre 4665 pour une Brute et 712 pour un guerrier.
- [ ] Son coup enlève 35 % de la vie, moins l'armure. Bouclier, parade et esquive ne l'arrêtent pas : il faut sortir du cercle rouge. S'il tombe en même temps que la hache d'une Brute (80 %), un héros sans armure meurt d'un coup. Rien ne les empêche encore de frapper ensemble.
- [ ] Entre la caméra et le héros, voit-on bien au travers de la créature ?
- [ ] Vague 9, avec l'éléphant et la créature en même temps : l'image reste-t-elle fluide ?
- [ ] Partie quittée quand le sol rougit : elle est là au retour, déjà debout.
