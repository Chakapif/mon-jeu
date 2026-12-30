# Le cri de la Brute : à écouter avant la fusion

Sur Jeanzantest, la Brute crie en levant sa hache, 1,5 s avant son gros coup.
Le son a été choisi et réglé avec des mesures : personne ne l'a encore écouté.

## À écouter en jeu, vague 3 pour une Brute, vague 6 pour deux

- [ ] En pleine foule, on l'entend tout de suite, sans qu'il fasse mal aux oreilles.
- [ ] On sait de quel côté elle est.
- [ ] On comprend que c'est elle : ni un squelette, ni le rugissement du Géant ou du dragon.
- [ ] Avec de petites enceintes : c'est un cri grave.
- [ ] Il ne lasse pas, toutes les 3 s environ quand elle est au contact.

## À lancer au coucher

- [ ] La liste complète des tests.

## Réglages, dans `scripts/bdd/data/sons.json`, ligne `cri_de_brute`

`max_db` : sa force au plus, même tout près. Au-delà de 2, il peut saturer.
`ton` : plus petit, plus grave et plus long.
`portee` : à combien de mètres on ne l'entend plus.
