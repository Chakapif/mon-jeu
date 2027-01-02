extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## graver.gd — Quête 11, l'aube : le héros grave le nom de Roland, puis rentre
## =============================================================================
## Étape « roland » de 11_la_nuit_du_grand_siege.json. Une pierre est posée devant le héros, au sol,
## là où il peut aller à pied (_place_de_la_pierre).
## Rester près d'elle « graver_s » secondes grave le nom : sur la pierre (on le lit), et sur
## le mur des noms du compte (histoire_du_compte.gd), qui survit à la mort. La ligne
## « passage : nom de Roland » finit l'étape, et la quête. Puis, « rentrer_s » plus tard et le
## coffre de l'aube vidé (« rentrer_au_plus_s » au plus), le héros quitte la gorge et revient
## sur sa carte, là où il l'avait quittée.

const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Cartes := preload("res://scripts/cartes.gd")

const PAS_M := 0.5        # le sol se lit tous les demi-mètres
const MARCHE_M := 0.6     # d'un pas au suivant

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
	_pierre.add_to_group(&"de_l_histoire")
	scene.add_child(_pierre)
	var devant := -lui.global_transform.basis.z
	devant.y = 0.0
	devant = devant.normalized() if devant.length() > 0.01 else Vector3.FORWARD
	_pierre.global_position = _place_de_la_pierre(lui, devant)
	var vers := (lui.global_position - _pierre.global_position) * Vector3(1, 0, 1)
	_pierre.look_at(_pierre.global_position + (vers if vers.length() > 0.1 else -devant), Vector3.UP, true)
	noter("une pierre attend le nom de Roland, à (%.0f, %.0f, %.0f)" % [_pierre.global_position.x, _pierre.global_position.y, _pierre.global_position.z])


# Devant lui d'abord, puis autour, puis plus près ; de plain-pied d'abord, puis sur une pente. Posée à
# sa hauteur sans chercher le sol, elle flottait au-dessus de l'escalier de la cour haute, hors de
# portée. Aucune place : à ses pieds. Aucun sol sous lui : devant, comme avant.
func _place_de_la_pierre(lui: Node3D, devant: Vector3) -> Vector3:
	var devant_m := float(reglages.get("devant_m", 4.0))
	# Il est peut-être en plein saut : le sol se cherche plus bas que ses pieds.
	var dessous := _rayon(lui.global_position + Vector3.UP * 0.5, lui.global_position + Vector3.DOWN * 20.0)
	if dessous.is_empty():
		return lui.global_position + devant * devant_m
	var ici: Vector3 = dessous["position"]
	for denivele: float in [0.5, 2.0]:
		for loin: float in [devant_m, devant_m * 0.75, devant_m * 0.5]:
			for tour: int in [0, 1, -1, 2, -2, 3, -3, 4]:
				var sens := devant.rotated(Vector3.UP, tour * PI / 4.0)
				var place: Variant = _au_bout_d_un_pas(ici, sens, loin)
				if place != null and absf(place.y - ici.y) <= denivele and _degagee(place, sens):
					return place
	return ici


# Le sol à [param loin] mètres, si on y va tout droit : ni mur, ni vide, ni marche trop haute. null sinon.
func _au_bout_d_un_pas(depart: Vector3, sens: Vector3, loin: float) -> Variant:
	var avant := depart
	var pas := ceili(loin / PAS_M)
	for i in range(1, pas + 1):
		var sol: Variant = _sol(depart + sens * loin * i / pas, avant.y)
		if sol == null or absf(sol.y - avant.y) > MARCHE_M or not _rayon(avant + Vector3.UP, sol + Vector3.UP).is_empty():
			return null
		avant = sol
	return avant


func _sol(point: Vector3, pres_de_y: float) -> Variant:
	var touche := _rayon(Vector3(point.x, pres_de_y + 1.5, point.z), Vector3(point.x, pres_de_y - 1.5, point.z))
	return touche["position"] if not touche.is_empty() else null


# La pierre tient là : rien dans son volume, un demi-mètre au-dessus du sol pour laisser passer une pente.
func _degagee(place: Vector3, sens: Vector3) -> bool:
	var boite := BoxShape3D.new()
	boite.size = Vector3(1.1, 1.3, 0.35)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.collision_mask = 1
	demande.transform = Transform3D(Basis(Vector3.UP, atan2(sens.x, sens.z)), place + Vector3.UP * 1.15)
	return get_viewport().world_3d.direct_space_state.intersect_shape(demande, 16).all(
		func(t: Dictionary) -> bool: return t["collider"] is CharacterBody3D)


# Le premier décor touché : jamais un corps vivant.
func _rayon(de: Vector3, a: Vector3) -> Dictionary:
	var exclus: Array[RID] = []
	for essai in 30:
		var touche := get_viewport().world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, 1, exclus))
		if touche.is_empty() or not touche["collider"] is CharacterBody3D:
			return touche
		exclus.append(touche["rid"])
	return {}


## Le repère de la quête (ecran_histoire.gd).
func but_de_l_histoire() -> Variant:
	return _pierre.global_position if is_instance_valid(_pierre) and _pierre.is_inside_tree() and not _grave else null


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
	Cartes.aller(get_tree(), Cartes.CARTES[de]["scene"])
	queue_free()
