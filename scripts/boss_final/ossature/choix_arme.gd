extends "res://scripts/boss_final/ossature/autel.gd"
## choix_arme.gd — Une des six armes du Néant, sortie de son coffre : elle flotte, et le
## premier clic (ou F) la prend (coffre_du_neant.gd).

const HAUT_M := 1.4  # l'arme flotte à cette hauteur

var objet := ""

var _arme: Node3D


func _creer_pierre() -> void:
	collision_layer = 0  # on passe au travers
	var chemin: String = Catalogue.obtenir_objet(objet).get("modele", "")
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	_arme = (load(chemin) as PackedScene).instantiate()
	add_child(_arme)
	_arme.position.y = HAUT_M
	_arme.scale = Vector3.ONE * 1.6


## Du coffre jusqu'à [param place], autour de lui. On peut la prendre une fois arrivée.
func sortir(place: Vector3, duree: float) -> void:
	scale = Vector3.ONE * 0.05
	var vol := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vol.tween_property(self, "position", place, duree)
	vol.tween_property(self, "scale", Vector3.ONE, duree)
	vol.chain().tween_callback(ouvrir)


func ouvrir() -> void:
	super()
	_flamme.visible = false  # l'arme suffit


func _process(delta: float) -> void:
	if _arme != null:
		_arme.rotate_y(delta)
