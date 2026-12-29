extends Node3D
## =============================================================================
## corps_fantome.gd — Le corps d'un héros tombé : sa silhouette, ses armes, sa brume
## =============================================================================
## Posé dans le modèle du chevalier (Knight.glb), il lui donne le même corps que le
## héros de cette carte (heros_visible.gd), accroche l'arme et le bouclier que le
## héros portait, puis passe tout dans la matière du fantôme (fantome.gdshader). On
## reconnaît donc son équipement. Sert au fantôme qui attend (figure_fantome.gd) et à
## celui qui se bat (fantome_combat.gd). Rien ici ne décide du combat.

const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const Registre := preload("res://scripts/registre_fantomes.gd")
const MATIERE := preload("res://scripts/fantome.gdshader")
const VOLUTE := preload("res://scripts/particule_douce.gdshader")
const FUMEES := [
	preload("res://assets/effets/particules/smoke_01.png"),
	preload("res://assets/effets/particules/smoke_07.png"),
]
const SYSTEME_PIECES := "equipement_16"
const BOUCLIER_AU_DOS := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -0.36))  # butin_joueur.gd

## De 0 (défait en brume) à 1.
var presence := 1.0:
	set(valeur):
		presence = clampf(valeur, 0.0, 1.0)
		for matiere in _matieres.values():
			matiere.set_shader_parameter("presence", presence)

var _allure: Dictionary = Registre.reglages()["allure"]
var _matieres := {}   # matière d'origine -> celle du fantôme
var _squelette: Skeleton3D
var _bouclier: BoneAttachment3D      # le sien, en main ou au dos
var _bouclier_leve: BoneAttachment3D  # celui qu'il montre en parant, s'il n'en tient pas
var _brumes: Array[CPUParticles3D] = []
var _changement: Tween


## Habille [param modele] (Knight.glb, déjà dans l'arbre).
func habiller(modele: Node3D, fantome: Dictionary) -> void:
	name = "CorpsFantome"
	modele.add_child(self)
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		push_warning("corps_fantome.gd : pas de squelette dans le modèle")
		return
	_squelette = squelettes[0]
	var portes: Dictionary = fantome["equipement"]
	if Catalogue.systeme_actif(SYSTEME_PIECES):
		for emplacement in Catalogue.lister_emplacements():
			for nom in emplacement.get("pieces_du_modele", []):
				var piece := modele.find_child(nom, true, false) as Node3D
				if piece != null:
					piece.visible = str(portes.get(emplacement["id"], "")) != ""
	# Avant les armes : il cache tout ce que le chevalier porte déjà.
	HerosVisible.habiller(modele)
	var arme := Catalogue.obtenir_objet(str(portes.get("arme", "")))
	_accrocher("arme", arme, str(arme.get("main", "handslot.r")) if arme.get("main") != null else "handslot.r")
	var a_deux_mains: bool = ArmeEnMain.tenue(arme).get("deux_mains", false)
	_bouclier = _accrocher("bouclier", Catalogue.obtenir_objet(str(portes.get("bouclier", ""))),
		"chest" if a_deux_mains else "handslot.l")
	if _bouclier != null and a_deux_mains:
		var bouclier := _bouclier.get_child(0) as Node3D
		bouclier.transform = HerosVisible.bouclier_au_dos(modele, BOUCLIER_AU_DOS, bouclier.scene_file_path)
	palir(modele)
	fumer()


## Lève devant lui son bouclier, ou celui de la capacité s'il n'en tient aucun en main.
func montrer_bouclier(leve: bool, modele_de_secours := "") -> void:
	var en_main := _bouclier != null and _bouclier.bone_name == "handslot.l"
	if _squelette == null or en_main:
		return
	if _bouclier != null:
		_bouclier.visible = not leve
	if not leve:
		if _bouclier_leve != null:
			_bouclier_leve.visible = false
		return
	if _bouclier_leve == null and modele_de_secours != "":
		_bouclier_leve = _accrocher("bouclier_leve", {"modele": modele_de_secours}, "handslot.l")
		palir(_bouclier_leve)
	if _bouclier_leve != null:
		_bouclier_leve.visible = true


## Il se forme peu à peu.
func apparaitre() -> void:
	presence = 0.0
	_changer(1.0, _allure["apparition_s"])


## Il se défait, puis sa brume se dissipe.
func dissoudre() -> void:
	for brume in _brumes:
		brume.emitting = false
	_changer(0.0, _allure["disparition_s"])


func _changer(vers: float, duree: float) -> void:
	if _changement != null:
		_changement.kill()
	_changement = create_tween()
	_changement.tween_property(self, "presence", vers, duree)


func _accrocher(nom: String, objet: Dictionary, os: String) -> BoneAttachment3D:
	if str(objet.get("modele", "")) == "" or _squelette.find_bone(os) < 0:
		return null
	var attache := BoneAttachment3D.new()
	attache.name = "Equipement_" + nom  # heros_visible.gd reconnaît le bouclier à son nom
	attache.bone_name = os
	_squelette.add_child(attache)
	attache.add_child(ArmeEnMain.modele(objet))
	return attache


## Passe dans la matière du fantôme tout ce que [param racine] montre.
func palir(racine: Node) -> void:
	for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		if maille.layers == 0 or maille.mesh == null:
			continue
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var au_sol := maille.skin != null
		for i in maille.mesh.get_surface_count():
			maille.set_surface_override_material(i, _palie(maille.get_active_material(i), au_sol))


func _palie(origine: Material, au_sol: bool) -> ShaderMaterial:
	var cle := [origine, au_sol]
	if _matieres.has(cle):
		return _matieres[cle]
	var matiere := ShaderMaterial.new()
	matiere.shader = MATIERE
	if origine is BaseMaterial3D:
		matiere.set_shader_parameter("image", origine.albedo_texture)
		matiere.set_shader_parameter("couleur", Vector3(origine.albedo_color.r, origine.albedo_color.g, origine.albedo_color.b))
	matiere.set_shader_parameter("brume", Color(str(_allure["brume"])))
	matiere.set_shader_parameter("opacite", _allure["opacite"])
	matiere.set_shader_parameter("decolore", _allure["decolore"])
	matiere.set_shader_parameter("fondu_bas", _allure["fondu_bas_m"] if au_sol else 0.0)
	matiere.set_shader_parameter("presence", presence)
	_matieres[cle] = matiere
	return matiere


## Une nappe de brume pâle qui traîne au sol, jusqu'à dissoudre().
func fumer() -> void:
	var teinte := Color(str(_allure["brume"]))
	var opacite: float = _allure["brume_opacite"]
	for image: Texture2D in FUMEES:
		var matiere := ShaderMaterial.new()
		matiere.shader = VOLUTE
		matiere.set_shader_parameter("image", image)
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * 1.5
		carre.material = matiere
		var nappe := CPUParticles3D.new()
		nappe.mesh = carre
		nappe.amount = 9
		nappe.lifetime = 3.4
		nappe.preprocess = 2.0
		nappe.local_coords = false
		nappe.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		nappe.emission_box_extents = Vector3(0.4, 0.05, 0.4)
		nappe.position.y = 0.3
		nappe.direction = Vector3.UP
		nappe.spread = 80.0
		nappe.gravity = Vector3(0.0, 0.05, 0.0)
		nappe.initial_velocity_min = 0.1
		nappe.initial_velocity_max = 0.35
		nappe.angle_min = 0.0
		nappe.angle_max = 360.0
		nappe.angular_velocity_min = -14.0
		nappe.angular_velocity_max = 14.0
		nappe.scale_amount_min = 0.6
		nappe.scale_amount_max = 1.2
		var vie := Gradient.new()
		vie.set_color(0, Color(teinte, 0.0))
		vie.set_color(1, Color(teinte, 0.0))
		vie.add_point(0.35, Color(teinte, opacite))
		nappe.color_ramp = vie
		nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(nappe)
		_brumes.append(nappe)
