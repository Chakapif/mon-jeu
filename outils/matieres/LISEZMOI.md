# Un modèle qui se voit dans le jeu et ne pèse pas

Un personnage superbe sur l'image de Blender peut sortir presque noir dans le jeu. Ces trois outils mesurent et
corrigent les matières d'un `.glb`. Ils n'écrasent jamais l'original. Il faut Python 3, numpy et Pillow.

| Outil | Ce qu'il fait |
|---|---|
| `matieres.py mesurer modele.glb …` | dit la lumière renvoyée par chaque matière : « bon », « TROP SOMBRE », « TROP CLAIR » |
| `matieres.py relever entree.glb sortie.glb` | relève les zones trop sombres |
| `metal_vrai.py entree.glb sortie.glb` | rend leur métal aux armures qui sortent en plastique noir |
| `sommets_en_image.py entree.glb sortie.glb` | range les couleurs par sommet dans une petite image |

Avec des images de 4096, compte 400 Mo de mémoire par modèle.

## 1. Mesurer

```
python3 -I outils/matieres/matieres.py mesurer modele.glb
```

La mesure suit la surface réelle du modèle : une image à moitié vide ne la fausse pas. Couleurs par sommet : l'outil
avertit, car le jeu les montre bien plus sombres que le chiffre. Passer d'abord `sommets_en_image.py`, puis mesurer.

| Matière | Lumière renvoyée | D'où vient ce chiffre |
|---|---|---|
| Plancher, toute matière sauf métal | 1,3 % (tolérant), 3,2 % (strict) | guide PBR d'Adobe : 30 et 50 sur 255 |
| Charbon | 2 % | physicallybased.info |
| Tissu noir, cuir noir | environ 2 % | mesures d'Unity, lues dans un résumé seulement |
| Laine et cuir sombres, **dans notre jeu** | viser 4 à 6 % | mesuré sur nos personnages |
| Vieux bois | 12 à 16 % | liste d'un blog, un ordre de grandeur |
| Bois neuf | 35 à 42 % | même liste |
| Peau | 25 à 35 % en vrai ; 19 % sur le héros | même liste ; mesuré chez nous |
| Fer, acier (métal à 1) | 50 à 65 % | physicallybased.info |
| Laiton, cuivre | 65 à 80 % | physicallybased.info |
| Plafond | 87 % | guide PBR d'Adobe : 240 sur 255 |

Vu dans le jeu, au soleil et à l'ombre : à 6 %, un spectre se lit des deux côtés ; à 10 %, il devient gris clair ; à
2,9 %, un troll va au soleil et disparaît à contre-jour. **Toujours regarder les deux côtés.**

Pourquoi viser plus que le vrai tissu noir : le jeu est peu éclairé, et sous 3 % les plis disparaissent. Un métal
rouillé, sale ou peint n'est plus du métal : le régler comme une matière ordinaire.

## 2. Corriger

- D'abord `metal_vrai.py`, si `matieres.py` répond « format reflet ».
- Puis `python3 -I outils/matieres/matieres.py relever entree.glb sortie.glb`. Chaque zone trop sombre est relevée selon
  sa clarté moyenne : le grain et la teinte restent. Ce qui dépasse 6 % ne bouge pas. Autre cible : ajouter `5` ou `4`
  à la fin.
- Toujours repartir du modèle d'origine : l'outil refuse de relever deux fois.
- Remesurer, puis regarder dans le jeu.

Un modèle dont l'image a déjà été choisie se règle pour ressembler à cette image, pas sur un pourcentage.

## 3. Compresser les images pour la carte graphique

Dans chaque fichier `.import` des images du modèle, puis réimporter :

| Réglage | Valeur |
|---|---|
| `compress/mode` | 2 |
| `compress/normal_map` | 1 pour le relief, 2 pour les autres |
| `mipmaps/generate` | true |
| `detect_3d/compress_to` | 0 |
| `mipmaps/preserve_alpha_test_coverage` | true pour les cheveux et la fourrure, avec le seuil de la matière dans `mipmaps/alpha_test_threshold` |

Pour les images **sorties d'un GLB**, un script fait tout, en BC7 (`compress/high_quality`, le format qui garde le mieux l'image) :

```
python3 -I outils/matieres/compresser_images.py lister     # ce qui manque, sans rien changer
python3 -I outils/matieres/compresser_images.py regler     # écrit les .import
godot --headless --path . -s res://outils/matieres/comparer_compression.gd -- sortie.tsv      # l'écart, image par image
godot --path . --audio-driver Dummy -s res://outils/matieres/photo_compression.gd -- photos assets/x.glb   # de tout près
```

`scripts/test_images_comprimees.gd` rougit si un nouveau modèle arrive avec de grandes images sans compression.

Mesuré sur un personnage (trois images de 2048, deux de 1024) : 57,3 Mo sans, 13,3 Mo avec. Aucune différence vue à 2 m.

## 4. Regarder dans le jeu

`outils/photo_modeles/photo_modeles.py` montre un modèle dans la lumière de la carte d'essai. La photo décide, pas la mesure.

## Les erreurs à éviter

- Juger la clarté sur une photo de Blender : ses lampes cachent un modèle trop sombre.
- Éclaircir la photo, ou ajouter une lampe dans le jeu, au lieu de corriger la matière.
- Baisser le métal pour l'éclaircir : à 35 %, il fait plastique blanc.
- Multiplier toute l'image par le même gain quand la peau y est mélangée aux tissus.
- Peindre l'ombre dans l'image de couleur : elle s'ajoute à celle du jeu.
- Oublier la couleur de fond d'une matière qui luit : elle sort blanche.
- Croire que `relever` répare une surface totalement noire : c'est souvent un trou de la cuisson, à corriger à l'export.

Sources : [guide PBR d'Adobe](https://www.adobe.com/learn/substance-3d-designer/web/the-pbr-guide-part-2),
[physicallybased.info](https://physicallybased.info/),
[mesures d'Unity](https://docs-alpha.unity3d.com/cn/2018.1/uploads/ExpertGuides/Dark_Dielectric_Materials.pdf) (page injoignable, résumé lu),
[liste d'un blog](https://blog.csdn.net/cubesky/article/details/106095521) (page injoignable, résumé lu).
