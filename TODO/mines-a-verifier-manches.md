# Les mines, le nain et les manches : à vérifier avant la fusion

## Choix à faire valider

- [ ] **La récompense n'est plus perdue quand ils entrent.** Sur Jeanzantest, un ennemi qui touche Luthien fait perdre la récompense de la vague. Ici, attendre que la foule s'entasse est le cœur du plaisir : seule la vie du tombeau paie l'attente. Le nain, lui, fait le mort.
- [ ] **Passé la porte, les gobelins ne regardent plus le héros** (sauf à 2,5 m, ou frappés) : ils vont au tombeau. Les archers le cherchent toujours. Est-ce assez dangereux d'attendre à côté ?
- [ ] **Le tombeau s'abîme dès qu'ils passent la porte**, comme le château de Jeanzantest : 45 secondes à dix-huit et plus. Idée pour laisser grossir la foule plus longtemps : ne compter que ceux qui tapent dessus.
- [ ] La manche 11 a maintenant 167 ennemis (157 avant), pour être plus grosse que la 10 (165).
- [ ] Le nom du nain, Brugnon le fossoyeur, et ses phrases (`scripts/bdd/data/mondes/mines/nain.json`).

## À regarder et à écouter en jeu

- [ ] **Les tambours.** Il n'y a pas de vrai tambour libre dans le dépôt : c'est une porte qui claque (Kenney, CC0), très ralentie. En choisir un vrai plus tard, puis changer « tambour » et « tambour_annonce » dans `scripts/bdd/data/sons.json`. Trop forts ? Trop répétés après deux minutes ?
- [ ] Les trois petits coups à la porte, au début : les entend-on depuis le tombeau ?
- [ ] La poussière qui tombe du noir au début d'une manche : gêne-t-elle la vue ?
- [ ] Le réveil : 5 secondes de noir en tout, à chaque nouvelle partie. Trop long après une mort ?
- [ ] La foule sur le tombeau : trois rangs serrés. Se voit-elle de loin, donne-t-elle envie de sauter dedans ?
- [ ] Le nain couché : lisible, ou on le croit vraiment mort ?

## Tests lourds à passer

- [ ] `mines` (`mines_manches` passe sur la réunion).
- [ ] Jeanzantest ne change pas : `vagues_chateau`, `assaut`, `ecran_bilan`, `jeanzantest`, `quitter_la_vague`, `partie_neuve`, `plaisirs`, `combat_du_lac`, `herse`, `brute`, `tireurs_de_vague`.
- [ ] Carte d'essai, écran de récompense de Maëlle : `quete_en_jeu`, `styles`.
- [ ] `sons` : trois évènements ajoutés dans `sons.json`.
- [x] Fluidité avec 72 gobelins autour du tombeau : mesurée le 30/12, voir « Fluidité » dans `mines-a-verifier.md`.
- [ ] Une partie quittée en pleine manche, puis rouverte : la foule reprend ses places, les tambours reprennent.
