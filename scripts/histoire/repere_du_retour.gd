extends "res://scripts/fleches_des_derniers.gd"
## =============================================================================
## repere_du_retour.gd — Le portail à repasser pour rentrer d'un autre monde
## =============================================================================
## Posé par ecran_histoire.gd. Ces mondes n'ont pas de minimap : le repère est à l'écran même, aux
## couleurs de l'histoire. Un triangle au-dessus du portail, ou une flèche au bord de l'écran, et sa
## distance, arrondie comme sous l'objectif. Devant le portail, il s'efface.

const VueCarte := preload("res://scripts/vue_carte.gd")
const TOUT_PRES_M := 6.0
const AU_DESSUS_DES_PHRASES := 220.0  # du bas de l'écran : les sous-titres de l'histoire restent lisibles


## [param ou] : rend la place du portail (Vector3), ou null quand il n'y a rien à montrer.
func _init(ou: Callable) -> void:
	super(ou, null)
	name = "RepereDuRetour"
	_couleur = VueCarte.COULEUR_QUETE
	_marge_bas = AU_DESSUS_DES_PHRASES


func _ready() -> void:
	super()
	set_process(true)


func _process(_delta: float) -> void:
	var avant := _reperes.size()
	_reperes.clear()
	var ou: Variant = _restants.call()
	var camera := get_viewport().get_camera_3d()
	_heros = get_tree().get_first_node_in_group("joueur") as Node3D
	if ou is Vector3 and camera != null and _heros != null:
		var loin := Vector2(ou.x - _heros.global_position.x, ou.z - _heros.global_position.z).length()
		if loin >= TOUT_PRES_M:
			var repere := _repere(camera, ou)
			repere["metres"] = roundi(loin / 5.0) * 5
			_reperes.append(repere)
	if avant > 0 or not _reperes.is_empty():
		_dessin.queue_redraw()


func _dessiner() -> void:
	super()
	for repere in _reperes:
		if not repere["dehors"]:  # au bord, la flèche a déjà sa distance
			_ecrire_la_distance(repere["place"] + Vector2(-20.0, -18.0), repere["metres"])
