extends Node3D
## =============================================================================
## reine_voilee.gd — Une des deux grandes reines de pierre du bras de mer (terres du Nord)
## =============================================================================
## Posées par lieux.json (« reine_ouest », « reine_est »), dans l'eau, de part et d'autre du gué
## où la route du défilé passe le bras de mer. Le modèle est statue_gothique.glb (Poly Haven), à
## 46 m ; la seconde est la même, en miroir (« miroir » dans les réglages du lieu). Le corps qui arrête
## le héros est un simple cylindre, hors du miroir. Une ligne au journal : « [paysage] ».

@export var miroir := false
## Pour /lieu reines (emmene_moi.json) : une seule des deux le porte, sur la carte du Nord comme
## dans le pays collé à la carte d'essai, où les lieux ne sont pas à la racine.
@export var groupe := ""


func _ready() -> void:
	if groupe != "":
		add_to_group(groupe)
	if miroir:
		$Modele.scale.x = -$Modele.scale.x
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "grande reine posée en (%.0f ; %.0f)%s" % [global_position.x, global_position.z, ", en miroir" if miroir else ""])
