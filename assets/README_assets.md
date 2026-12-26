# Assets

Les modèles 3D sont KayKit (Kay Lousberg), en CC0. Chaque dossier de pack contient son
`License.txt`. Les icônes viennent d'ailleurs et demandent un crédit : voir plus bas.

| Dossier | Contenu |
|---|---|
| `kaykit/adventurers` | héros, animations de base `Rig_Medium` |
| `kaykit/forest` | végétation et rochers |
| `kaykit/medieval` | tuiles et bâtiments |
| `kaykit/skeletons` | 4 squelettes (95 animations chacun, dont les attaques), armes et boucliers |
| `kaykit/dungeon` | 203 modèles d'intérieur et de donjon |

Sources des deux derniers (copie du glTF seulement, sans FBX ni OBJ) :

- https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0 (commit `15b62b9`)
- https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0 (commit `b0ca9bd`)

## Utiliser les animations des squelettes sur le chevalier

Les 23 os de `Knight.glb` existent sous le même nom, avec la même pose de repos.
Les squelettes ont en plus 18 os de contrôle (IK) : il faut **retirer les pistes
dont l'os n'existe pas** chez la cible, en plus de rediriger le chemin comme le
fait `scripts/player.gd`.

```gdscript
for i in range(anim.get_track_count() - 1, -1, -1):
	if squelette.find_bone(anim.track_get_path(i).get_concatenated_subnames()) < 0:
		anim.remove_track(i)
```

## Pack optionnel à télécharger à la main : KayKit Character Animations

Plus récent, rangé par catégorie, prévu pour `Rig_Medium`. Le téléchargement
passe par le navigateur (itch.io), il n'est donc pas dans le dépôt.

1. Ouvrir https://kaylousberg.itch.io/kaykit-character-animations
2. « Download Now », puis « No thanks, just take me to the downloads »
3. Prendre le fichier **Free 1.1** (14 Mo)
4. Vérifier que son `License.txt` dit bien CC0
5. Copier `Animations/gltf/Rig_Medium/*.glb` dans
   `assets/kaykit/character-animations/gltf/Rig_Medium/`, avec le `License.txt`
   dans `assets/kaykit/character-animations/`

Les noms de clips y sont différents : `Melee_1H_Attack_Chop`,
`Melee_2H_Attack_Chop`, `Ranged_1H_Shoot`, `Dodge_Forward`, `Throw`.
Il n'y a pas de clip nommé « Dash ».

## Icônes (`assets/icones/`)

Source : [game-icons/icons](https://github.com/game-icons/icons), commit `82d9488`
(23 avril 2026). Licence **CC BY 3.0** (`icones/License.txt`) : les auteurs, listés dans
`icones/CREDITS.md`, doivent être cités dans le jeu distribué.

| Dossier | Contenu |
|---|---|
| `icones/interface` | boutons sac, journal, équipement |
| `icones/objets` | une icône par sorte d'objet |
| `icones/capacites` | les 4 capacités, pas encore branchées |

Ajouter une icône :

1. Choisir un dessin sur https://game-icons.net et cloner le dépôt source **hors du projet**.
2. Le copier sans son carré noir de fond (depuis la racine du projet) :

   ```bash
   sed 's|<path d="M0 0h512v512H0z"/>||' <depot>/<auteur>/<nom>.svg > assets/icones/objets/<objet>.svg
   ```

3. Importer (`godot --headless --path . --import`), puis mettre `svg/scale=0.25` et
   `mipmaps/generate=true` dans le `.svg.import` créé, et importer à nouveau.
4. Ajouter la ligne dans `icones/CREDITS.md`.
5. Pour un objet : `"icone": "res://assets/icones/objets/<objet>.svg"` dans
   `scripts/bdd/data/objets.json`.
6. Lancer `scripts/bdd/test_catalogue.gd` : il refuse une icône introuvable ou non créditée.

## Modèles ajoutés (chantier modèles, 2026-12-26)

Uniquement le glTF. Tout est CC0 ; chaque dossier a son `License.txt`.
Aucun n'est encore placé dans les scènes du jeu. `scripts/test_modeles.gd` les charge tous.

| Dossier | Contenu | Source |
|---|---|---|
| `kaykit/halloween` | 63 modèles : cimetière, tombes, arbres morts, clôtures | [KayKit-Halloween-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0), commit `6dc69bf` |
| `kaykit/restaurant` | 144 modèles : nourriture, cuisine | [KayKit-Restaurant-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0), commit `153c8a7` |
| `kaykit/furniture` | 53 modèles : meubles d'intérieur | [KayKit-Furniture-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0), commit `96d5930` |
| `quaternius/creatures` | 11 créatures animées : gobelin, loup, orcs, dragons, démon, yéti, champignon, fantôme, blob | Quaternius, via poly.pizza (pages listées dans son `License.txt`) |

Les créatures ne sont pas du KayKit : KayKit n'a pas d'équivalent gratuit. Elles ont leur
propre squelette (aucun os commun avec `Rig_Medium`) et leurs propres animations, et ne
peuvent donc pas jouer celles des héros. Elles sont grandes à côté du chevalier (2,54) :
gobelin 2,95 et loup 2,70, à réduire au placement.

### À télécharger à la main (itch.io, navigateur)

« Download Now », puis « No thanks, just take me to the downloads », prendre le fichier
**Free**, vérifier que son `License.txt` dit CC0, copier seulement le glTF et la licence.

| Page | Contenu | Dossier |
|---|---|---|
| https://kaylousberg.itch.io/kaykit-character-animations | animations de combat et de magie (voir plus haut) | `assets/kaykit/character-animations/` |
| https://kaylousberg.itch.io/fantasy-weapons-bits | 25+ armes et boucliers | `assets/kaykit/weapons/` |
| https://kaylousberg.itch.io/rpg-tools-bits | 45+ outils | `assets/kaykit/tools/` |
| https://kaylousberg.itch.io/resource-bits | 75+ ressources (minerais, bois) | `assets/kaykit/resources/` |

`Dash Front` : il n'existe que dans la version 1.2 de l'ancien pack
(https://kaylousberg.itch.io/kaykit-animations), prévu pour les anciens personnages sans
jambes, pas pour `Rig_Medium`.
