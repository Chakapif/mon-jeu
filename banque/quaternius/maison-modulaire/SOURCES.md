# quaternius/maison-modulaire

Des pièces qui s'emboîtent pour bâtir des maisons : murs, portes, fenêtres, sols, toits, escaliers.

- **Pack** : Medieval Village MegaKit, version gratuite « Standard » 1.0, de Quaternius
- **Licence** : CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/ (crédit non obligatoire). Le texte de l'auteur est dans `License_Standard.txt`.
- **Page de l'auteur** : https://quaternius.com/packs/medievalvillagemegakit.html
- **Téléchargé** sur la fiche de l'auteur du Godot Store, le 2026-12-27 : https://store.godotengine.org/asset/quaternius/medieval-village-megakit/
- **Empreinte (SHA-256) de l'archive** : `e60dea67c10f30dccccfbff92a7933f5ea5cfe99be0e2a0fa5118cceabeec5c4`

## Ce qu'il faut savoir avant de s'en servir

- **Grille** : 2 m de large, 3 m de haut par étage.
- **Taille** : la porte fait 2,13 m et le héros 2,54 m. Agrandir toutes les pièces 1,33 fois (4/3) : la porte passe à 2,84 m et l'étage à 4 m, comme les murs KayKit. Trois pièces font alors 8 m, soit deux murs KayKit.
- **Sens** : l'extérieur d'un mur est du côté +Z.
- **Toits** : le nom donne la taille de la maison, largeur puis longueur (`Roof_RoundTiles_4x6`). Le toit se pose à 3 m de haut, le pignon (`Roof_Front_Brick4`) au bout.
- **Portes** : l'axe est au bord de la porte, elle peut donc s'ouvrir en tournant.
- **Pas de mur plein en bois** : `Wall_Plaster_WoodGrid` est ajouré. Les murs en planches sont dans la version payante.
- **Fichiers** : ici un modèle est un `.gltf` et un `.bin`, et les images sont partagées. Pour s'en servir, copier dans `assets/` ces deux fichiers et les images qu'il cite, dans le même dossier.

## Ce qui a été changé

- Images réduites de 2048 à 1024 pixels, pour le poids.
- Images de relief (`*_Normal.png`) prises dans le dossier « Normals Godot-Unity » de l'archive. Celles du dossier glTF sont inversées pour Godot.
- 14 modèles laissés de côté, car ils ne servent pas à bâtir : lierre, chariot, caisse, briques seules, grilles en métal.
