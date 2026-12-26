# Assets

Tout est KayKit (Kay Lousberg), en CC0. Chaque dossier de pack contient son `License.txt`.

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
