# Cartes à couleurs

> Fiche du chantier d’origine. Les résultats et les mentions de fusion ci-dessous datent de sa rédaction. Pour le suivi actuel sur `main`, voir les [priorités techniques](../TODO.md#priorités-techniques).

Contrôle léger déjà fait : tous les scripts se chargent, les trois cartes s'ouvrent, et sur Jeanzantest trois cartes se choisissent l'une après l'autre, avec une relance.
`test_cartes_couleurs`, `test_premiere_amelioration` et `test_cartes_personnage` passent.

## Tests à passer

- [ ] `test_ecran_cartes` : adapté, jamais lancé sur cette base.
- [ ] `compteur_cartes`, `jeanzantest`, `sorts`, `six_sorts` : les chiffres attendus ont changé avec les cartes.
- [ ] Butin et coffres : `coffres`, `butin_niveau`, `butin_utile`, `blancs_en_or`, `marchand_essai`, `maelle_rejoint`.
- [ ] Sauvegarde et mort : `partie_neuve`, `coffre_jeanzantest`, `sauvegarde_auto`, `journal_complet`, `immortel`.
- [ ] Vagues : `marche_foule`, `danger`, `brute`, `vagues_chateau`, `sauter_les_zones`, `tenues_en_couleur`, `coiffes`.
- [ ] Puis la liste complète (`outils/verifier.sh`).

## À regarder en jeu

- [ ] L'écran de choix et les deux lignes de cartes en haut à gauche, en 1280 × 720 : rien ne déborde, le suivi de quête reste dessous.
- [ ] « Grande gueule » : la foule voit déjà le héros à 22 m depuis le 29/12, donc à 31 m en blanc et 48 m en orange. Est-ce trop ?
- [ ] « Seconde chance » contre la Brute, Cethiel et le dragon vert.
- [ ] « Épines » : chaque piqûre écrit maintenant son chiffre, comme les autres coups. Au milieu de la foule, est-ce trop de chiffres ?
- [ ] Une carte par niveau pendant une vague : le compteur se voit-il assez ?

## Équilibre, à mesurer

- [ ] Les chiffres des cartes ont été calculés le 28/12, avant les squelettes deux fois plus costauds et les coups 1,5 fois plus forts. Mesurer les vagues 3, 6 et 9 avec 6, 11 et 18 cartes.
- [ ] « Soif de sang » : trois à quatre fois plus de squelettes par vague qu'au moment du calcul.
- [ ] Vagues sans fin : après 46 à 74 choix, il reste moins de trois cartes à proposer.
