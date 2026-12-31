extends Node3D
## =============================================================================
## epave.gd — L'épave du nord-ouest, et le fusil tombé dedans
## =============================================================================
## Posée sous Essais (scenes/essais/epave.tscn), système « epave », carte d'essai seulement.
## Réglages : data/epave.json. Le modèle y est nommé (« modele ») : en changer ne demande
## que les noms de ses pièces (Coque, Verre, Terre, Sillon, Sol, Debris, Feux, Machine, toutes
## facultatives) et de ses repères (« PlaceDuFusil », « Breche », « Fente » : où vont le
## fusil et les fumées). Celui d'aujourd'hui sort de outils/epave/fabriquer.py.
##
## F ou un clic droit près de la brèche prend le fusil : la façon de jouer « soldat »
## (facons_de_jouer.gd) commence, et le fusil, un objet, est à lui. Il ne reparaît ici que
## quand le héros n'en a plus aucun, ni au sac ni au coffre : la mort le lui fait perdre
## (soldat_du_futur.gd, possede_un_fusil()). Un seul à la fois ; un héros neuf le trouve aussi.
## Journal : « [epave] découverte » (à vue), « [epave] approchée » (tout près), « [epave] fusil pris ».

const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const CHEMIN := "res://scripts/bdd/data/epave.json"
const FUSIL := "res://assets/soldat/fusil_et_bras.glb"
const BRAS := ["BrasDroit", "BrasGauche"]
const FUMEE := "res://scenes/effets/meteorite_fumee.tscn"
const COQUE := preload("res://scripts/epave/coque_brulee.gdshader")
const SOL := preload("res://scripts/signes/cratere_brule.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const ROCHE := preload("res://assets/matieres/roche.webp")
const BOUE := preload("res://assets/grand_siege/matieres/boue.webp")
const SYSTEME := "epave"
const FACON := "soldat"
## Les pièces qui arrêtent le héros.
const DURES := ["Coque", "Verre", "Terre"]

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
## Le fusil posé dans l'épave ; caché tant que le héros l'a en main.
var fusil: Node3D
var zone: Area3D

var _feux := StandardMaterial3D.new()
var _lueur := OmniLight3D.new()
var _prochaine_coupure := 0.0
var _coupure_finie := 0.0
var _f_a_servi := false
var _hasard := RandomNumberGenerator.new()
## Ce que le héros a déjà fait, pour ne l'écrire qu'une fois au journal : « découverte », « approchée ».
var vu := {}


func _ready() -> void:
	name = "Epave"
	if not Catalogue.systeme_actif(SYSTEME):
		queue_free()
		return
	var place: Array = reglages["place"]
	position = Vector3(place[0], place[1], place[2])
	rotation.y = deg_to_rad(float(reglages["cap_deg"]))
	var modele: Node3D = (load(reglages["modele"]) as PackedScene).instantiate()
	add_child(modele)
	_habiller(modele)
	_durcir(modele)
	_poser_les_fumees(modele)
	_poser_le_fusil(modele.find_child("PlaceDuFusil", true, false) as Node3D)


func _habiller(modele: Node3D) -> void:
	var coque := ShaderMaterial.new()
	coque.shader = COQUE
	coque.set_shader_parameter("bruit", BRUIT)
	var verre := StandardMaterial3D.new()
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	verre.cull_mode = BaseMaterial3D.CULL_DISABLED
	verre.albedo_color = Color(0.30, 0.34, 0.32, 0.30)
	verre.metallic = 0.4
	verre.roughness = 0.12
	var terre := StandardMaterial3D.new()
	terre.albedo_texture = BOUE
	terre.albedo_color = Color(0.62, 0.52, 0.42)
	terre.uv1_triplanar = true
	terre.uv1_scale = Vector3.ONE * 0.3
	terre.roughness = 1.0
	var sol := ShaderMaterial.new()
	sol.shader = SOL
	sol.set_shader_parameter("roche", ROCHE)
	sol.set_shader_parameter("bruit", BRUIT)
	sol.set_shader_parameter("chaleur", float(reglages["sol"]["chaleur"]))
	_feux.albedo_color = Color(0.05, 0.08, 0.06)
	_feux.emission_enabled = true
	_feux.emission = Color(reglages["feux"]["couleur"])
	_feux.emission_energy_multiplier = float(reglages["feux"]["force"])
	var habits := {"Coque": coque, "Debris": coque, "Verre": verre, "Terre": terre, "Sillon": terre, "Sol": sol, "Feux": _feux, "Machine": _feux}
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if habits.has(maille.name):
			maille.material_override = habits[maille.name]
		if maille.name == "Sol":
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			maille.sorting_offset = -1.0


# La coque, la coupole et la terre arrêtent le héros, comme un mur (Calques.DECOR).
func _durcir(modele: Node3D) -> void:
	var corps := StaticBody3D.new()
	corps.name = "Corps"
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	add_child(corps)
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.name in DURES and maille.mesh != null:
			var forme := CollisionShape3D.new()
			forme.shape = maille.mesh.create_trimesh_shape()
			forme.transform = global_transform.affine_inverse() * maille.global_transform
			corps.add_child(forme)


func _poser_les_fumees(modele: Node3D) -> void:
	for nom: String in ["Breche", "Fente"]:
		var repere := modele.find_child(nom, true, false) as Node3D
		if repere != null:
			repere.add_child((load(FUMEE) as PackedScene).instantiate())
	var breche := modele.find_child("Breche", true, false) as Node3D
	var lueur: Dictionary = reglages["lueur"]
	_lueur.name = "Lueur"
	_lueur.light_color = Color(lueur["couleur"])
	_lueur.light_energy = float(lueur["force"])
	_lueur.omni_range = float(lueur["portee_m"])
	_lueur.shadow_enabled = false
	_lueur.position = Vector3(0, -0.4, 0)
	(breche if breche != null else self).add_child(_lueur)


func _poser_le_fusil(place: Node3D) -> void:
	fusil = Node3D.new()
	fusil.name = "Fusil"
	(place if place != null else self).add_child(fusil)
	var arme: Node3D = (load(FUSIL) as PackedScene).instantiate()
	for nom: String in BRAS:
		var bras := arme.find_child(nom, true, false)
		if bras != null:
			bras.free()
	# Couché sur le flanc, sur le plancher.
	arme.rotation = Vector3(0, 0, deg_to_rad(90))
	arme.position.y = 0.05
	fusil.add_child(arme)
	zone = ZoneACliquer.poser(fusil, Vector3(1.4, 1.2, 1.4), float(reglages["fusil"]["portee_m"]), _texte, prendre)


func _texte() -> String:
	return "prendre le fusil" if fusil.visible and _facons() != null else ""


## Vrai si le héros a pris le fusil.
func prendre() -> bool:
	var facons := _facons()
	if facons == null or not fusil.visible:
		return false
	var refus: String = facons.prendre(FACON)
	if refus != "":
		_message(refus)
		get_node("/root/Debug").noter("epave", "fusil refusé : " + refus)
		return false
	fusil.visible = false
	get_node("/root/Debug").noter("epave", "fusil pris")
	return true


# Le fusil est ici tant que le héros n'en a aucun. Sans le Soldat (une autre carte de réglages),
# la façon prise suffit.
func _suivre_le_fusil() -> void:
	var facons := _facons()
	if facons == null or fusil == null:
		return
	var soldat := facons.get_node_or_null("SoldatDuFutur")
	var a_lui: bool = soldat.possede_un_fusil() if soldat != null and soldat.has_method("possede_un_fusil") \
		else facons.en_cours == FACON
	if fusil.visible == a_lui:
		fusil.visible = not a_lui
		get_node("/root/Debug").noter("epave", "le héros a le fusil : l'épave est vide" if a_lui else "fusil revenu dans l'épave")


func _facons() -> Node:
	var carte := get_tree().current_scene
	return carte.get_node_or_null("FaconsDeJouer") if carte != null else null


func _message(texte: String) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur")
	if joueur != null and joueur.has_node("Ciblage"):
		joueur.get_node("Ciblage").message(texte)


# Les feux qui restent grésillent : ils s'éteignent un instant, de temps en temps.
func _process(_delta: float) -> void:
	var maintenant := Time.get_ticks_msec() / 1000.0
	var feux: Dictionary = reglages["feux"]
	if maintenant >= _prochaine_coupure:
		_coupure_finie = maintenant + float(feux["coupure_s"]) * _hasard.randf_range(0.5, 1.5)
		var entre: Array = feux["entre_coupures_s"]
		_prochaine_coupure = _coupure_finie + _hasard.randf_range(float(entre[0]), float(entre[1]))
	_noter_la_venue()
	_suivre_le_fusil()
	var allume := 0.08 if maintenant < _coupure_finie else 1.0
	_feux.emission_energy_multiplier = float(feux["force"]) * allume
	_lueur.light_energy = float(reglages["lueur"]["force"]) * allume


# Une ligne au journal la première fois que le héros la voit de près, puis qu'il la touche presque.
func _noter_la_venue() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or vu.size() == 2:
		return
	var loin := joueur.global_position.distance_to(global_position)
	for etape: String in ["découverte", "approchée"]:
		if not vu.has(etape) and loin <= float(reglages["journal_m"][etape]):
			vu[etape] = true
			get_node("/root/Debug").noter("epave", "%s (%.0f m)" % [etape, loin])


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_echo() or not evenement.is_action_pressed("fouiller"):
		return
	if zone != null and zone.a_portee() and prendre():
		_f_a_servi = true


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
