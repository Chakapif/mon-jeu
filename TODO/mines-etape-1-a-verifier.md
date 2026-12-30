# Les mines, étape 1, le danger et la foule : à vérifier avant la fusion

## Déjà contrôlé
- Sans fenêtre : `mines_ennemis`, `mines_manches`, `mines`, `elephant`, `elephant_de_vague`, `brute`, `assaut` et `donnees` passent.
- `test_coups_nommes` est rouge sur `effet_objet.gd`, ligne 106. Il l'était déjà avant, au commit 412a4ef65.

## À lancer au coucher
- [ ] La liste complète (`outils/verifier.sh`), et d'abord ce que les changements touchent.
- [ ] Les mines : `mines_lieu`, `mines_demon`, `mines_partie`.
- [ ] Jeanzantest : `elephant_sauvage`, `herse`, `marche_foule`, `tireurs_de_vague`, `vagues_chateau`.
- [ ] Les vraies images par seconde, avec une fenêtre, à la manche 5 et avec 72 gobelins qui poursuivent un héros qui court. Sans fenêtre, seul le calcul a été mesuré, pas le dessin.

## À regarder en jouant
- [ ] La manche 3 : le robot débutant la gagne 8 fois sur 18, contre 14 avant. C'est surtout le troll. Est-ce trop, ou le danger voulu ?
- [ ] La manche 1 avec le magicien : le robot y meurt 1 fois sur 8, jamais avec les deux autres styles.
- [ ] Les trois galeries ensemble : est-ce enfin une foule ? Sinon, serrer les rangs (`largeur` et `entre_voisins_m`, clé `marche`).
- [ ] Le gobelin pressé à 11 m/s, l'archer à 7 m/s et le pas du grand troll : leurs pieds glissent encore un peu.
- [ ] Les trois premiers gobelins, ceux qui frappent à la porte, courent aussi à 7 m/s une fois qu'ils ont vu le héros.
- [ ] Le journal, `logs/godot.log` : une ligne « coup reçu » par coup, une ligne « porte » quand elle cède.
