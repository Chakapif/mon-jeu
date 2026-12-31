# La taille et le chargement

## 8 192 mètres de côté
- **Quoi** : la plus grande taille possible sans réglage spécial de Godot. Le centre du monde est au point zéro.
- **La limite** : au-delà, les positions deviennent moins précises et les choses peuvent trembler.
- **État** : décidée ; l'essai est en cours

## Une seule carte, sans attente
- **Quoi** : le décor commun se charge une fois, pendant l'accueil. Ensuite, le jeu ne lit que des listes de positions. Seuls les lieux uniques se chargent en plus, bien avant qu'on y arrive.
- **Ce que ça change pour le monde** : plus on va vite, plus il faut préparer loin devant. À cheval et en vol surtout.
- **État** : décidée (le résultat voulu)

## Les autres mondes et les voyages
- **Quoi** : le Néant, les portails, les pays lointains. On prépare l'arrivée avant de partir : un tunnel, une traversée, une incantation cachent ce temps.
- **État** : idée

## Où sont les fichiers
| Quoi | Dossier |
|---|---|
| Les scènes du grand monde | `scenes/grand_monde/` |
| Son code | `scripts/grand_monde/` |
| Ses données | `scripts/bdd/data/grand_monde/` |

`scripts/monde/` existe déjà et sert à autre chose.

## Le sol
- **Quoi** : une extension gratuite, Terrain3D (licence MIT), est à l'essai. Si elle ne va pas, une autre est prévue en secours.
- **État** : à l'essai, à part. Elle n'est pas dans le jeu.

## Un numéro fixe pour chaque chose
- **Quoi** : arbre, coffre, porte. Sans numéro fixe, déplacer un objet plus tard casse les parties enregistrées.
- **Ce que ça demande** : le décider avant de poser le premier arbre.
- **État** : idée
