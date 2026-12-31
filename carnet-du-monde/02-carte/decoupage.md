# Le découpage du monde

Sept villes, une par région, et sept régions de même taille : cela est décidé. Le découpage ci-dessous est une proposition du 31/12/2026, pas encore choisie.

![Le monde vu du dessus : un disque de terre dans un carré de mer, un rond central et six parts](./decoupage.svg)

## Une terre ronde dans une mer carrée
- **Quoi** : le sol technique reste un carré de 8 192 m de côté, parce que Godot travaille par cases carrées. La terre est un disque de 3 800 m de rayon, posé au milieu. Tout autour, la mer.
- **Pourquoi** : la mer fait le tour sans coupure. On peut donc faire le tour du monde en bateau, et aucun mur invisible n'est nécessaire à terre.

| Quoi | Surface | Part du carré |
|---|---|---|
| Le carré entier | 67,1 km² | 100 % |
| La terre, avec les sept régions | 45,4 km² | 68 % |
| La mer | 21,7 km² | 32 % |

- **La largeur de la mer** : 300 m au plus étroit, au milieu de chaque côté. Près de 2 km dans les coins.
- **À vérifier** : 300 m, c'est peu pour cacher le bord de la carte. On le regardera pendant l'essai du sol vide.
- **État** : idée, proposée le 31/12/2026, pas choisie

## Sept régions égales
- **Quoi** : un rond central de 1 436 m de rayon, puis un anneau coupé en six parts de 60 degrés. Chaque région fait 6,5 km².
- **Les villes** : une au centre, six à 2,7 km du centre. Chacune est aussi à 2,7 km de ses voisines : quatre minutes et demie de course.
- **Les frontières** : jamais des lignes droites. Un fleuve, une crête, une forêt ou une falaise. Les traits du dessin ne sont que des repères, et la vraie côte aura des baies et des caps.
- **État** : idée, proposée le 31/12/2026, pas choisie

## Qui vit où
Le froid est au nord, le chaud au sud. On tourne dans le sens des aiguilles d'une montre, en partant du nord.

| Région | La ville | Les autres peuples | Ses voisines |
|---|---|---|---|
| Le centre | Arvance | les Tudvaen | toutes |
| 1. Nord | Hrafnar | les Bergbuar | Mornuit, Haeryong |
| 2. Nord-est | Haeryong | Anthuy | Hrafnar, Tsurugikawa |
| 3. Sud-est | Tsurugikawa | Nokor Roeus | Haeryong, Iarou |
| 4. Sud | Iarou | - | Tsurugikawa, Arzour |
| 5. Sud-ouest | Arzour | les Varechs | Iarou, Mornuit |
| 6. Nord-ouest | Mornuit | personne d'autre | Arzour, Hrafnar |
| Sous la mer, dans un coin | Kéris, cachée | - | la côte la plus proche |
| Sous deux chaînes de montagnes | des salles, pas une ville | les Harrimendi, un peuple de nains | Arzour, Iarou et le centre |
| Dans deux forêts | aucune | les Aulnes, des elfes | le centre et Tsurugikawa |
| Dans un marais, sous des ponts, dans les montagnes sauvages | aucune | les Trolls | le centre, les Hrafnar, Tsurugikawa |
| Sur les routes | aucune | Kokhtal, une caravane qui fait le tour | les six régions du tour, l'une après l'autre |

- **État** : idée, proposée le 31/12/2026, pas choisie

## Ce que la mer apporte
- **Quoi** : les six régions du tour ont toutes une côte, donc un port possible. Les fjords des Hrafnar, le port d'Arzour et le grand fleuve d'Iarou trouvent leur place.
- **Attention** : le centre n'a pas de mer. Le phare de la quête 4 est donc à plus de 6 minutes de course d'Arvance. Un [fleuve navigable](./chemins-et-voyages.md) aiderait.
- **Ce qui ferme le monde** : la haute mer. Il reste à trouver ce qui arrête un bateau au bord : question M22.
- **Lié à** : [la mer](../04-lieux/la-mer.md)
- **État** : idée, proposée le 31/12/2026, pas choisie

## L'ordre d'ouverture
- **Quoi** : le centre d'abord, fini au détail près. Ensuite une part après l'autre.
- **Attention** : tant qu'une part n'est pas prête, sa frontière reste fermée par la nature : un col enneigé, un pont coupé, une brume. Du côté de la mer aussi.
- **État** : idée, proposée le 31/12/2026, pas choisie

- **Lié à** : M1, M3, M4, M15, [les villes et les surfaces](./surfaces-et-villes.md), [les régions](./regions.md)
