# Le cri de la Brute : à écouter avant la fusion

Sur Jeanzantest, la Brute crie en levant sa hache, 1,5 s avant son gros coup.
Écouté une première fois le 30/12 : « trop faible » au milieu de la foule. Monté depuis, avec des mesures (`test_brute.gd`) :

| Au milieu de la mêlée | Avant | Après |
|---|---|---|
| Le cri | -19,7 dB | -15,8 dB |
| Les bruits de la mêlée pendant le cri | -21,9 dB | environ -29 dB |
| Crête du cri (0 dB : il sature) | -3,5 dB | -2,9 dB |

## À écouter en jeu, vague 3 pour une Brute, vague 6 pour deux

- [ ] En pleine foule, on l'entend tout de suite, sans qu'il fasse mal aux oreilles.
- [ ] On sait de quel côté elle est.
- [ ] On comprend que c'est elle : ni un squelette, ni le rugissement du Géant ou du dragon.
- [ ] Avec de petites enceintes : c'est un cri grave.
- [ ] Les coups s'entendent moins pendant qu'elle crie, une seconde environ, puis reviennent : est-ce gênant ?
- [ ] Il ne lasse pas, toutes les 3 s environ quand elle est au contact.

## À lancer au coucher

- [ ] La liste complète des tests.

## Réglages, dans `scripts/bdd/data/sons.json`, ligne `cri_de_brute`

`volume_db` : plus petit, il faiblit plus vite avec la distance.
`max_db` : sa force au plus, même tout près, avant d'être poussé.
`ton` : plus petit, plus grave et plus long.
`portee` : à combien de mètres on ne l'entend plus.

Dans « avertissements », en haut du même fichier :
`pousse_db` : de combien il est poussé. Il ne dépasse jamais `plafond_db`, donc il ne sature pas.
`baisse_taux` : plus grand, les autres bruits baissent plus pendant qu'il sonne. À 1, ils ne baissent pas.
