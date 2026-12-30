# L'infernal de lave : du modèle trouvé au modèle du jeu

Le corps est « Volcanic Stone Lava Magma Golem » de Pigcraft (CC-BY 4.0, voir `assets/creatures/infernal_lave/License.txt`).
Il faut Python avec bpy, numpy, scipy et Pillow. Depuis la racine du projet :

```
python3 outils/infernal_lave/squelette.py N . base.glb                              # os et gestes de l'infernal d'avant
python3 outils/infernal_lave/habiller.py outils/infernal_lave/lave.json base.glb corps   # allège, assombrit, pose les os : corps-vert.glb, corps-orange.glb, et leurs feux à copier en feu_vert.jpg et feu_orange.jpg
python3 outils/infernal_lave/passe.py corps-vert.glb avec-passe.glb                 # ajoute le geste « Passe » (portes du château)
python3 outils/infernal_lave/images_a_part.py avec-passe.glb assets/creatures/infernal_lave   # le modèle et ses images, chacun son fichier
python3 outils/infernal_lave/points_de_feu.py assets/creatures/infernal_lave/infernal_lave.glb assets/creatures/infernal_lave/feu_vert.jpg assets/creatures/infernal_lave/flammes.json   # où naissent ses flammes
python3 outils/infernal_lave/encombrement.py assets/creatures/infernal_lave/infernal_lave.glb   # largeur et hauteur de chaque geste
```

- `lave.json` : où sont ses articulations, la teinte de sa pierre, sa posture. `fichier` est l'archive prise sur la page de l'auteur.
- `feux.json` : les couleurs de feu, du bord froid au cœur. Dans le jeu, la couleur se choisit dans `scripts/bdd/data/essai/pnjs.json`, clé `feu`.
- « Passe » : 2,43 m de large, 3,21 m de haut, 6,28 m de long ; ses pas collent à 1,54 m/s.
