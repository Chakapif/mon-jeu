# Les mines, le démon : à vérifier avant la fusion

Pour le voir tout de suite : `/demon` au terminal, sur la carte des mines.

Déjà essayé : `test_mines_demon`, sur cette branche seule, puis avec le lieu, le nain et les ennemis par-dessus.
La vraie dixième manche aussi : les derniers gobelins s'enfuient, il vient, la partie quittée et rouverte le ramène, et mourir contre lui redonne une partie neuve.

## À sentir en jouant

- [ ] Sa vie : 74 000 au niveau 1, celle de Cethiel à la vague 10. Combien de temps dure le combat avec chaque classe ? Un seul nombre à changer : `vie`, dans `assauts_demon.json`.
- [ ] Ses coups : épée 35 % de la vie, coulée 40 %, cercle 30 %, braise 25 %. L'armure n'y change rien, le bouclier et la bulle les arrêtent.
- [ ] Le cercle de feu se saute d'un simple saut, avec les trois classes.
- [ ] L'elfe et le magicien : de loin, est-ce trop facile de tourner autour des colonnes ?
- [ ] Le noir : on voit encore les colonnes et le sol quand toutes les torches sont éteintes.
- [ ] Le combat sur le pont, si l'on va à sa rencontre.

## À lancer avant la fusion

- [ ] `test_vagues_chateau` : rien n'a changé pour Jeanzantest. `test_infernal` est déjà vert ici.
- [ ] La chute du tombeau pendant le combat finit bien la partie.
- [ ] Fluidité, surtout en deuxième phase, avec la fenêtre en grand. Mesurée le 30/12 en 1920 par 1080, première phase, sans se battre : de 232 à 304 images par seconde. La deuxième phase reste à mesurer.

## Plus tard

- Ses propres sons.
- Son fouet : il reste enroulé à la hanche, aucune de ses quatre attaques n'est un coup de fouet.
- Une musique à lui.
- Ce qu'il fait aux manches 20, 30 et après : pour l'instant il ne revient pas.
