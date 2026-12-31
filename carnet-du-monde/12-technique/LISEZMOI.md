# Le budget du monde

Une page à lire avant d'inventer un lieu. Le détail et les sources sont dans [la recherche complète](./grand-monde-optimisations.md).

## Ce que le jeu peut montrer en même temps
Pour une carte de 2 Go en OpenGL 3.3, à 40 images par seconde.

| Quoi | Au plus | En simple |
|---|---|---|
| Appels de dessin | 620 | le nombre d'ordres « dessine ceci » par image |
| Triangles | 830 000 | la finesse de toutes les formes visibles |
| Mémoire de la carte graphique | 1 400 Mo | les images et les formes gardées sous la main |
| Objets de décor autour du héros | environ 44 000, jusqu'à 600 m | herbe, cailloux, buissons, arbres |

C'est un objectif calculé, pas encore mesuré. Aujourd'hui, les vues chargées dépassent déjà un peu ce budget.

## La règle pour toutes les idées du carnet
**Beaucoup de formes, mais des images partagées.**

- Dix formes d'arbre qui partagent les mêmes images coûtent presque comme une seule.
- Dix formes d'arbre avec chacune ses images coûtent dix fois plus de mémoire.
- Tourner, agrandir ou teinter un objet ne coûte presque rien, et casse la répétition.

Donc, pour chaque famille d'objets : une seule matière commune (un même bois, une même pierre, un même tissu), et autant de formes qu'on veut par-dessus.

## Pour les sols
Le budget prévoit huit matières de sol. Les sept régions ont pourtant une vingtaine de paysages. Ce qui se mélange partage donc ses images de sol d'une région à l'autre : une même herbe, une même roche, un même sable, teintés autrement. Le passage entre deux paysages devient doux, et ne coûte presque rien de plus.

## Ce que ça change quand on imagine un lieu
- **Un peuple = quelques matières à lui.** Trois ou quatre suffisent à le reconnaître. Treize peuples visibles au même endroit, non.
- **Deux grands lieux uniques à la fois**, pas plus : 120 Mo chacun. Deux villes ne se touchent pas.
- **Une ville prend la place d'une forêt.** Les deux aussi denses, côte à côte, c'est trop.
- **Des collines et des virages.** Ce qu'on ne voit pas ne coûte rien.
- **Fumée, brume et eau coûtent cher**, à chaque couche. Une grande chute d'eau est un événement, pas un décor posé partout.
- **Les petits objets disparaissent vite.** Une chope ne se voit pas à 50 m.
- **Les personnages comptent.** Le budget en prévoit une quinzaine autour du héros. Une foule de marché demandera une autre solution.

## Le reste du dossier
- [Taille et chargement](./taille-et-chargement.md)
- [La recherche complète](./grand-monde-optimisations.md)
- [Le modèle de fiche](./MODELE.md)
