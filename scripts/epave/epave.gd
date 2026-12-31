extends Node3D
## =============================================================================
## epave.gd — L'épave du nord-ouest, et le fusil tombé dedans
## =============================================================================
## Posée sous Essais (scenes/essais/epave.tscn), système « epave », carte d'essai seulement.
## Réglages : data/epave.json. Le modèle y est nommé (« modele ») : en changer ne demande
## que les noms de ses pièces (Coque, Verre, Terre, Sillon, Sol, Debris, Feux, Machine, toutes
## facultatives) et de ses repères (« PlaceDuFusil », « Breche », « Fente » : où vont le
## fusil et les fumées). Celui d'aujourd'hui sort de outils/piece_no/fabriquer.py.
##
## F ou un clic droit près de la brèche prend le fusil : la façon de jouer « soldat »
## (facons_de_jouer.gd) commence, et le fusil, un objet, est à lui. Le fusil de précision,
## couché à côté, se prend de même (le Soldat déjà pris, il passe en main). Chacun ne reparaît
## ici que quand le héros ne l'a plus, ni au sac ni au coffre : la mort les lui fait perdre
## (soldat_du_futur.gd, possede()). Un seul de chaque ; un héros neuf les trouve aussi.
## Journal : « [epave] découverte » (à vue), « [epave] approchée » (tout près), « [epave] fusil pris : … ».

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
## Les deux objets fusils du Soldat (soldat_du_futur.gd), et le modèle du second.
const CARABINE := "fusil_du_futur"
const PRECISION := "fusil_de_precision"
const SOLDAT := "res://scripts/bdd/data/soldat_du_futur.json"
## Les pièces qui arrêtent le héros.
const DURES := ["Coque", "Verre", "Terre"]

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
## Le fusil posé dans l'épave ; caché tant que le héros l'a.
var fusil: Node3D
var zone: Area3D
## Le fusil de précision, posé à côté ; caché tant que le héros l'a.
var precision: Node3D
var zone_precision: Area3D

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
	_poser_la_precision(place if place != null else self)


# Le fusil de précision, couché à côté du premier ; ses bras, faits pour la main, sont cachés.
func _poser_la_precision(parent: Node3D) -> void:
	var fiche: Dictionary = reglages.get("precision", {})
	var soldat: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOLDAT)) if FileAccess.file_exists(SOLDAT) else null
	if fiche.is_empty() or not soldat is Dictionary or not (soldat as Dictionary).has("precision"):
		return
	var modele: Dictionary = soldat["precision"]["modele"]
	precision = Node3D.new()
	precision.name = "FusilDePrecision"
	var decalage: Array = fiche["decalage"]
	precision.position = Vector3(decalage[0], decalage[1], decalage[2])
	precision.rotation.y = deg_to_rad(float(fiche["cap_deg"]))
	parent.add_child(precision)
	var arme: Node3D = (load(modele["chemin"]) as PackedScene).instantiate()
	for piece: Node in arme.find_children("*", "MeshInstance3D", true, false):
		var forme: Mesh = (piece as MeshInstance3D).mesh
		if forme != null and forme.resource_name.begins_with("armmesh"):
			(piece as MeshInstance3D).visible = false
	arme.scale = Vector3.ONE * float(modele["grandeur"])
	arme.rotation = Vector3(0, 0, deg_to_rad(90))
	arme.position.y = 0.05
	precision.add_child(arme)
	zone_precision = ZoneACliquer.poser(precision, Vector3(1.0, 1.0, 1.0), float(reglages["fusil"]["portee_m"]),
		_texte_precision, prendre_la_precision)


func _texte() -> String:
	return "prendre le fusil" if fusil.visible and _facons() != null else ""


func _texte_precision() -> String:
	return "prendre le fusil de précision" if precision.visible and _facons() != null else ""


## Vrai si le héros a pris le fusil.
func prendre() -> bool:
	return _prendre(fusil, CARABINE)


## Vrai si le héros a pris le fusil de précision.
func prendre_la_precision() -> bool:
	return _prendre(precision, PRECISION)


func _prendre(pose: Node3D, cle: String) -> bool:
	var facons := _facons()
	if facons == null or pose == null or not pose.visible:
		return false
	var soldat := facons.get_node_or_null("SoldatDuFutur")
	var refus: String = soldat.ramasser(cle) if soldat != null and soldat.has_method("ramasser") \
		else facons.prendre(FACON)
	if refus != "":
		_message(refus)
		get_node("/root/Debug").noter("epave", "fusil refusé : " + refus)
		return false
	pose.visible = false
	get_node("/root/Debug").noter("epave", "fusil pris : " + cle)
	return true


# Chaque fusil est ici tant que le héros ne l'a pas. Sans le Soldat (une autre carte de réglages),
# la façon prise suffit.
func _suivre_le_fusil() -> void:
	var facons := _facons()
	if facons == null or fusil == null:
		return
	var soldat := facons.get_node_or_null("SoldatDuFutur")
	var lu: bool = soldat != null and soldat.has_method("possede")
	for pose: Node3D in [fusil, precision]:
		if pose == null:
			continue
		var cle := CARABINE if pose == fusil else PRECISION
		var a_lui: bool = soldat.possede(cle) if lu else facons.en_cours == FACON
		if pose.visible == a_lui:
			pose.visible = not a_lui
			get_node("/root/Debug").noter("epave", ("le héros a %s : sa place est vide" if a_lui else "%s revenu dans l'épave") % cle)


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
	if zone != null and zone.a_portee() and prendre() \
			or zone_precision != null and zone_precision.a_portee() and prendre_la_precision():
		_f_a_servi = true


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)
