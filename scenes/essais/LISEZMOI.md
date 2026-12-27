# Essayer une idée

La **carte de jeu** (`scenes/main.tscn`) est celle du game designer : rien n'y
entre sans son accord. La **carte d'essai** (`scenes/essai.tscn`) hérite d'elle :
même terrain, mêmes systèmes. Une correction du monde profite donc aux deux.

## Ajouter un essai

1. Faire une petite scène dans ce dossier, par exemple `scenes/essais/dragon.tscn`.
   Elle doit marcher seule : si elle a besoin du joueur, elle le trouve par le
   groupe `joueur`.
2. Ouvrir `scenes/essai.tscn` et la poser sous le nœud `Essais`. En texte, cela
   fait deux ajouts :

   ```
   [ext_resource type="PackedScene" path="res://scenes/essais/dragon.tscn" id="essai_dragon"]

   [node name="Dragon" parent="Essais" instance=ExtResource("essai_dragon")]
   ```

Pour retirer l'essai, enlever ces lignes. Un essai ne modifie jamais
`scenes/main.tscn`.

## Le faire passer dans la carte de jeu

Seulement avec l'accord du game designer : poser la même scène dans
`scenes/main.tscn` et la retirer de `essai.tscn` (la carte d'essai l'hérite).
