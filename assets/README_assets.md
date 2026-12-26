# Assets

Les modèles 3D sont KayKit (Kay Lousberg), en CC0. Chaque dossier de pack contient son
`License.txt`. Les icônes viennent d'ailleurs et demandent un crédit : voir plus bas.

| Dossier | Contenu |
|---|---|
| `kaykit/adventurers` | héros, animations de base `Rig_Medium` |
| `kaykit/character-animations` | 131 animations pour les personnages `Rig_Medium`, voir plus bas. Source : [itch.io](https://kaylousberg.itch.io/kaykit-character-animations), version Free 1.1 |
| `kaykit/forest` | végétation et rochers |
| `kaykit/medieval` | tuiles et bâtiments |
| `kaykit/medieval-hexagon` | 161 modèles : bâtiments de village en 4 couleurs, murs, nature, accessoires, voir plus bas. Source : [KayKit-Medieval-Hexagon-Pack-1.0](https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0), commit `84fa4e9` |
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

## Les animations de personnages (`kaykit/character-animations`)

Pack KayKit Character Animations 1.1, copié sans les FBX ni les animations `Rig_Large`
(aucun personnage du jeu n'utilise ce squelette).
Rien n'est encore branché dans le jeu.

| Fichier (`gltf/Rig_Medium/`) | Clips | Genre |
|---|---|---|
| `Rig_Medium_General.glb` | 14 | attente, coup reçu, mort, apparition, ramasser, lancer |
| `Rig_Medium_MovementBasic.glb` | 10 | marche, course, saut |
| `Rig_Medium_MovementAdvanced.glb` | 12 | esquives, pas de côté, marche arrière, accroupi, ramper |
| `Rig_Medium_CombatMelee.glb` | 21 | attaques à une main, à deux mains, à deux armes, à mains nues, blocage |
| `Rig_Medium_CombatRanged.glb` | 19 | arc, armes à distance, magie |
| `Rig_Medium_Special.glb` | 14 | squelettes : réveil, provocation, marche, mort |
| `Rig_Medium_Simulation.glb` | 13 | s'asseoir, s'allonger, saluer, applaudir |
| `Rig_Medium_Tools.glb` | 28 | pêche, pioche, marteau, scie, crochetage |

Chaque fichier contient en plus une `T-Pose`, qui sert de référence.

- Ces animations vont sur le chevalier sans correction : mêmes 23 os, même pose de repos.
  Il suffit de rediriger le chemin des pistes, comme dans `scripts/player.gd`.
- Il n'y a **aucun clip « Dash »**, seulement `Dodge_Forward`, `Dodge_Backward`, `Dodge_Left`
  et `Dodge_Right`.
- Les clips `Dodge_*` déplacent le modèle par l'os `root` (de 0,25 à 0,65 m). Si le héros
  court ou marche juste après, ce décalage reste : la course et la marche n'ont pas de
  piste `root`.
  Il faut donc retirer la piste de position de `root` au chargement.
- 73 de ces clips existaient déjà dans `skeletons` et `adventurers`, parfois sous un autre
  nom : `Melee_Block` s'appelle `Block` chez les squelettes, `Skeletons_Taunt` s'appelle `Taunt`.

## Le village (`kaykit/medieval-hexagon`)

Copie du glTF de `buildings` et `decoration`. Les tuiles hexagonales (jeu de plateau), les
FBX et les OBJ sont restés dehors. Rien n'est encore placé dans les scènes.

| Dossier (`Assets/gltf/`) | Modèles | Contenu |
|---|---|---|
| `buildings/blue`, `green`, `red`, `yellow` | 18 chacun | château, maisons, taverne, forge, église, marché, moulins, tours, puits |
| `buildings/neutral` | 21 | murs, clôtures, ponts, chantier, ruine |
| `decoration/nature` | 42 | arbres, rochers, collines, montagnes, nuages, plantes d'eau |
| `decoration/props` | 26 | tonneaux, caisses, drapeaux, tente, charrette, échelle |

- Les bâtiments sont tout petits : il faut les agrandir **10 fois**, comme le château actuel.
  Une porte de maison mesure alors 2,8 m, et le chevalier 2,54 m.
- Les accessoires de `props` seraient trop gros à cette échelle : un tonneau y ferait 2,1 m.
- Les modèles n'ont pas de collision : elle est à ajouter au placement.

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
