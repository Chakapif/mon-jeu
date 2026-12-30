# Les mines, le démon : à vérifier avant la fusion

Pour le voir tout de suite : `/demon` au terminal, sur la carte des mines.

Contrôle léger : `test_mines_demon` (sa venue, ses quatre attaques dedans et dehors, la colonne, le saut, la deuxième phase, la manche arrêtée, sa mort et la manche 11).

## À regarder en jouant

- [ ] Sa vie : 74 000 au niveau 1, celle de Cethiel à la vague 10. Combien de temps dure le combat avec chaque classe, au niveau où l'on arrive à la manche 10 ? Un seul nombre à changer : `vie`, dans `assauts_demon.json`.
- [ ] Ses coups : poings 35 % de la vie, coulée 40 %, cercle 30 %, braise 25 %. Aucun ne tue d'un coup, ni l'armure ni la classe n'y changent rien.
- [ ] Le cercle de feu se saute avec un simple saut, dans les trois classes.
- [ ] L'elfe et le magicien : de loin, est-ce trop facile de tourner autour des colonnes ?
- [ ] Le noir : on voit encore les colonnes et le sol quand toutes les torches sont éteintes.
- [ ] Les gobelins qui s'enfuient : dès que `faire_fuir()` existe dans `vagues_chateau.gd`, le noir se fait quand il en reste 12 (`fuite_des`). Sans elle, il attend le dernier.

## À lancer avant la fusion

- [ ] La dixième manche jouée en entier, sans `/demon`, jusqu'au démon, puis la onzième.
- [ ] Quitter pendant le combat, rouvrir : la manche 10 reprend sans gobelin et le démon revient.
- [ ] Mourir contre lui : l'écran de fin, puis la partie neuve, sans démon ni torche éteinte.
- [ ] Le mener dans le tombeau : le tombeau s'abîme, et sa chute finit la partie.
- [ ] `test_infernal` et `test_vagues_chateau` : rien n'a changé pour la créature de feu et pour Jeanzantest.
- [ ] Fluidité à la deuxième phase : trois coulées, le cercle et les braises ensemble.

## Plus tard

- Le vrai corps du démon, avec ses ailes et son fouet, et ses sons.
- Une musique à lui.
