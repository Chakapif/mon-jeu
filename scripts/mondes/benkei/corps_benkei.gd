extends Node3D
## =============================================================================
## corps_benkei.gd — Le moine de bronze, ses gestes, et l'arme qu'il a en main
## =============================================================================
##     corps.poser("coupe", 0.7)       le geste ; l'arme touche 0,7 s plus tard
##     corps.armer("tetsubo", noeud)   ce nœud passe dans sa main droite
##     corps.user(0.5)                 l'arme se fend, de 0 à 1
##     corps.casser()                  il ne lui reste que le manche
##
## Le modèle tient ses armes par le repère « prise_r » : l'axe Y va vers la tête de l'arme, le
## poing est à l'origine. Les sept armes du dos sont des morceaux du modèle, à leur nom. Il
## regarde vers +Z. Gestes et instants : « corps » dans benkei.json.

const FISSURES := preload("res://scripts/boss_final/commun/fissures.gdshader")
const BRAISE := Color(1.0, 0.42, 0.14)
const OR := Color(1.0, 0.83, 0.5)   # à parer : l'or pâle des autres boss
const FONDU := 0.12
const MOIGNON := 0.32               # ce qui reste d'une arme cassée, en part de sa longueur

var geste := ""
var arme := ""                      # le nom de ce qu'il tient, "" pour rien

var _fiche: Dictionary
var _joueur: AnimationPlayer
var _prise: Node3D
var _en_main: Node3D
var _fentes: ShaderMaterial
var _pointe: MeshInstance3D
var _feu: OmniLight3D
var _modele: Node3D


func _init(fiche: Dictionary) -> void:
	name = "Corps"
	_fiche = fiche
	_modele = (load(fiche["modele"]) as PackedScene).instantiate() as Node3D
	add_child(_modele)
	_joueur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_prise = _modele.find_child("prise_r", true, false)
	for maille: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		maille.extra_cull_margin = 3.0  # ses gestes sortent de sa boîte au repos
	_fentes = ShaderMaterial.new()
	_fentes.shader = FISSURES
	_fentes.set_shader_parameter("couleur", BRAISE)
	_fentes.set_shader_parameter("densite", 9.0)
	_fentes.set_shader_parameter("force", 2.2)
	_allumer_la_pointe()


# --- Ses gestes -------------------------------------------------------------------

## [param touche_dans] : l'arme touche dans tant de secondes ; 0 : à l'allure du geste.
func poser(nouveau: String, touche_dans := 0.0) -> void:
	var fiche: Dictionary = _fiche["gestes"][nouveau]
	if nouveau == geste and not fiche.get("une_fois", false):
		return
	geste = nouveau
	var clip: String = fiche["clip"]
	if not _joueur.has_animation(clip):
		return
	_joueur.get_animation(clip).loop_mode = Animation.LOOP_NONE if fiche.get("une_fois", false) else Animation.LOOP_LINEAR
	_joueur.stop(true)
	if fiche.has("fige"):
		_joueur.play(clip, 0.25, 0.0)
		_joueur.seek(fiche["fige"], true)
		return
	var allure := float(fiche.get("vitesse", 1.0))
	if touche_dans > 0.0:
		allure = float(fiche["touche_s"]) / touche_dans
	_joueur.play(clip, FONDU, allure)


## Combien de temps ce geste met à toucher, à son allure d'origine.
func touche_de(quoi: String) -> float:
	return float(_fiche["gestes"][quoi].get("touche_s", 0.0))


# --- Son dos ----------------------------------------------------------------------

func du_dos(nom: String) -> MeshInstance3D:
	return _modele.find_child(nom, true, false) as MeshInstance3D


## Une copie d'une de ses armes, pour la planter ou la lui rendre.
func copie(nom: String) -> MeshInstance3D:
	var modele := du_dos(nom)
	var vue := MeshInstance3D.new()
	vue.name = nom
	vue.mesh = modele.mesh
	for surface in modele.mesh.get_surface_count():
		vue.set_surface_override_material(surface, modele.get_active_material(surface))
	return vue


## Le faisceau entier et sa corde, ou plus rien.
func montrer_le_dos(noms: Array, oui: bool) -> void:
	for nom: String in noms + ["corde_du_dos"]:
		var morceau := du_dos(nom)
		if morceau != null:
			morceau.visible = oui


# --- Sa main ----------------------------------------------------------------------

## [param objet] passe dans sa main. Il est jeté au prochain changement.
func armer(nom: String, objet: Node3D) -> void:
	_vider_la_main()
	arme = nom
	_en_main = objet
	_prise.add_child(objet)
	user(0.0)
	for maille in _mailles():
		maille.extra_cull_margin = 3.0
		maille.material_overlay = _fentes


## Son naginata, celui qui est déjà dans sa main dans le modèle.
func armer_du_naginata() -> void:
	du_dos("naginata_main").visible = false
	armer("naginata", copie("naginata_main"))


func desarmer() -> void:
	_vider_la_main()
	du_dos("naginata_main").visible = false


func _vider_la_main() -> void:
	arme = ""
	if is_instance_valid(_en_main):
		_en_main.queue_free()
	_en_main = null


func user(part: float) -> void:
	_fentes.set_shader_parameter("avance", clampf(part, 0.0, 1.0) * 0.8)


## La tête de l'arme vole ; il garde le bout du manche. Renvoie où elle a cédé.
func casser() -> Vector3:
	var ou := bout()
	if is_instance_valid(_en_main):
		_en_main.scale *= Vector3(1.0, MOIGNON, 1.0)
		user(0.0)
	arme = ""
	allumer(0.0)
	return ou


## La tête de ce qu'il tient, dans le monde du jeu ; son poing, s'il ne tient rien.
func bout() -> Vector3:
	return _prise.to_global(Vector3.UP * _longueur())


func _longueur() -> float:
	var loin := 0.0
	for maille in _mailles():
		var boite: AABB = _prise.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		loin = maxf(loin, boite.end.y)
	return loin


func _mailles() -> Array:
	if not is_instance_valid(_en_main):
		return []
	return _en_main.find_children("*", "MeshInstance3D", true, false) + ([_en_main] if _en_main is MeshInstance3D else [])


# --- L'or : à parer ---------------------------------------------------------------

func allumer(part: float) -> void:
	_pointe.visible = part > 0.0
	_pointe.scale = Vector3.ONE * lerpf(0.4, 1.0, part)
	_feu.light_energy = part * 3.0
	if part > 0.0 and _prise.is_inside_tree():
		_pointe.position = Vector3.UP * maxf(_longueur() - 0.15, 0.1)
		_feu.position = _pointe.position


func _allumer_la_pointe() -> void:
	var feu := StandardMaterial3D.new()
	feu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feu.albedo_color = OR * 1.8
	var fuseau := SphereMesh.new()
	fuseau.radius = 0.05
	fuseau.height = 0.6
	fuseau.radial_segments = 8
	fuseau.rings = 4
	fuseau.material = feu
	_pointe = MeshInstance3D.new()
	_pointe.name = "Or"
	_pointe.mesh = fuseau
	_pointe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pointe.visible = false
	_prise.add_child(_pointe)
	_feu = OmniLight3D.new()
	_feu.light_color = OR
	_feu.light_energy = 0.0
	_feu.omni_range = 5.0
	_prise.add_child(_feu)
