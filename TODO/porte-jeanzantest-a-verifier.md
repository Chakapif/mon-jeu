# L'assistant agit sur Jeanzantest dans les essais : à vérifier avant la fusion

Seulement quand le jeu est lancé avec `-- --carte=jeanzantest --terminal --porte-d-essai`.
Les actions et leurs paramètres sont dans `outils/porte_mcp/LISEZMOI.md`.
Les tests tournent sans image : personne n'a encore vu ces actions à l'écran.

## À regarder en jeu

- [ ] `style` en plein combat : les quatre pièces se voient sur le héros, et les six touches suivent.
- [ ] `heros` de 4 à 10 : les cartes à choisir s'annoncent comme en jouant.
- [ ] `heros` pour redescendre de niveau : les choix en attente repartent du nouveau niveau, les cartes déjà prises restent. Est-ce ce qu'on veut ?
- [ ] `vague` pendant qu'une autre est en route, puis `vague stop` : plus personne, et Luthien est revenue.
- [ ] `epreuve` pendant une vague, puis `vague stop` : le coin se ferme.
- [ ] Une action pendant l'écran des cartes, le jeu en pause : elle agit, et la vague attend la fin de la pause.
- [ ] Chaque action s'affiche dans l'onglet 1 du chat, sans gêner le combat.
- [ ] Mourir dans une partie touchée : l'écran de fin ne parle pas de record, et la partie suivante compte de nouveau.

## À lancer au coucher

- [ ] La liste complète des tests. `main.gd`, `commandes_terminal.gd` et `porte_mcp.gd` servent à toutes les cartes.
- [ ] Dedans, ceux qui passent par une commande changée : `test_epreuves`, `test_gardiens_des_coins`, `test_vagues_chateau`, `test_herse`, `test_cartes_couleurs`, `test_journal_objets`, `test_chat_lisible`, `test_commandes_groupees`.
- [ ] `outils/porte_mcp/test_serveur.py` et `outils/porte_mcp/test_bout_en_bout.py` : seules deux phrases ont changé de ce côté.

## Avant de l'utiliser avec elle

- [ ] Ajouter `--porte-d-essai` au lanceur de la version à essayer, une fois ce code dedans.
- [ ] Ce lanceur garde la partie à part : le serveur ne trouve pas son dossier tout seul. Le lui donner avec `MON_JEU_MESSAGES`, ou `--dossier`.

## À savoir

- `/restart` demandé par l'assistant finit une partie touchée : son record à elle ne compte pas non plus.
- La copie de sécurité n'est prise qu'une fois par lancement, avant la première action. Une partie recommencée après une mort n'a pas la sienne.
- La carte des mines, qui reprend les réglages de Jeanzantest, aura la même porte avec la même option.
