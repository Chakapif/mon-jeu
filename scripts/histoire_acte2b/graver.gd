extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## graver.gd — Quête 11, l'aube : le héros grave le nom de Roland, puis rentre
## =============================================================================
## Étape « roland » de 11_la_nuit_du_grand_siege.json. Une pierre est posée devant le héros.
## Rester près d'elle « graver_s » secondes grave le nom : sur la pierre (on le lit), et sur
## le mur des noms du compte (histoire_du_compte.gd), qui survit à la mort. La ligne
## « passage : nom de Roland » finit l'étape, et la quête. Puis, « rentrer_s » plus tard et le
## coffre de l'aube vidé (« rentrer_au_plus_s » au plus), le héros quitte la gorge et revient
## sur sa carte, là où il l'avait quittée.

const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Cartes := preload("res://scripts/cartes.gd")

var _pierre: Node3D
var _nom: Label3D
var _pres := 0.0
var _grave := false
var _rentrer_dans := -1.0
var _apres_le_nom := 0.0
var _attend_le_coffre := false


func _commencer() -> void:
	garder = true  # il a encore à ramener le héros, la quête finie


func _physics_process(delta: float) -> void:
	if _rentrer_dans > 0.0:
		_rentrer_dans -= delta
		_apres_le_nom += delta
		if _rentrer_dans <= 0.0:
			if _coffre_plein() and _apres_le_nom < float(reglages.get("rentrer_au_plus_s", 180.0)):
				_rentrer_dans = 1.0  # le coffre de l'aube attend encore
				if not _attend_le_coffre:
					_attend_le_coffre = true
					noter("retour de la gorge : le coffre de l'aube attend encore")
				return
			_rentrer()
		return
	if _grave:
		return
	if not en_cours(str(etape.get("id", ""))):
		queue_free()  # la quête a été quittée autrement (mort, essai)
		return
	var lui := heros()
	if lui == null:
		return
	if not is_instance_valid(_pierre):
		_poser_la_pierre(lui)
		return
	if lui.global_position.distance_to(_pierre.global_position) > float(reglages.get("pres_m", 2.5)):
		_pres = 0.0
		return
	_pres += delta
	if _pres >= float(reglages.get("graver_s", 3.0)):
		_graver()


func _poser_la_pierre(lui: Node3D) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	_pierre = Node3D.new()
	_pierre.name = "PierreDeRoland"
	var bloc := MeshInstance3D.new()
	var forme := BoxMesh.new()
	forme.size = Vector3(1.1, 1.8, 0.35)
	bloc.mesh = forme
	bloc.position.y = 0.9
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.22, 0.22, 0.24)
	matiere.roughness = 0.95
	bloc.material_override = matiere
	_pierre.add_child(bloc)
	_nom = Label3D.new()
	_nom.text = ""
	_nom.font_size = 48
	_nom.modulate = Color(0.85, 0.8, 0.7)
	_nom.position = Vector3(0, 1.2, 0.19)
	_pierre.add_child(_nom)
	scene.add_child(_pierre)
	var devant := -lui.global_transform.basis.z
	devant.y = 0.0
	_pierre.global_position = lui.global_position + devant.normalized() * float(reglages.get("devant_m", 4.0))
	_pierre.look_at(lui.global_position, Vector3.UP, true)
	noter("une pierre attend le nom de Roland, à (%.0f, %.0f, %.0f)" % [_pierre.global_position.x, _pierre.global_position.y, _pierre.global_position.z])


func _graver() -> void:
	_grave = true
	_nom.text = "Roland"
	var sauvegarde := get_node("/root/Sauvegarde")
	Compte.graver(sauvegarde.compte, "Roland", "roland", 11, sauvegarde.manche())
	noter("le héros grave le nom de Roland sur la pierre et sur le mur des noms")
	passage("nom de Roland")
	sauvegarde.demander_sauvegarde()
	_rentrer_dans = float(reglages.get("rentrer_s", 10.0))
	noter("retour de la gorge dans %d s" % roundi(_rentrer_dans))


# Le coffre de l'aube (nuit.gd) est là, et on n'y a rien pris.
func _coffre_plein() -> bool:
	var scene := get_tree().current_scene
	var nuit: Variant = scene.get("nuit") if scene != null else null
	if not nuit is Node:
		return false
	var coffre: Variant = (nuit as Node).get("coffre")
	return is_instance_valid(coffre) and coffre is Node and not bool((coffre as Node).get("_vide"))


func _rentrer() -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	if not sauvegarde.en_visite():
		noter("retour : le héros n'est pas en visite, il reste où il est")
		queue_free()
		return
	var de := str(sauvegarde.visite.get("de", "essai"))
	noter("retour de la gorge vers %s" % de)
	sauvegarde.conclure()
	get_tree().change_scene_to_file(Cartes.CARTES[de]["scene"])
	queue_free()
