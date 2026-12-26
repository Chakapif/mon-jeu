extends Resource
## Définition d'une entrée, pour la variante Resource .tres. Mêmes champs que
## l'entrée JSON/SQLite (voir generer_donnees.py), pour une comparaison loyale.

@export var id: String
@export var nom: String
@export var type: String
@export var valeur: int
@export var poids: float
@export var rarete: String
@export var degats: int
@export var armure: int
@export var description: String
@export var tags: Array[String] = []
