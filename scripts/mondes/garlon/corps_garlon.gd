extends Node3D
## =============================================================================
## corps_garlon.gd — Ce qu'on voit de Garlon, et surtout ce qu'on n'en voit pas
## =============================================================================
##     corps.posture = "monte"         ou « pied » : à chacune son modèle
##     corps.poser("charge")           le geste ; une durée l'étire ou le presse
##     corps.montrer(true)             enneigé, on le voit ; sinon, rien que son ombre
##
## Invisible, il n'est pas dessiné, mais il fait toujours de l'ombre (Godot le sait faire :
## SHADOW_CASTING_SETTING_SHADOWS_ONLY), son souffle fume et ses pas lèvent la neige.
##
## Modèles et noms des gestes : « corps » dans garlon.json. Chaque posture est une liste :
## le premier modèle présent dans le projet sert, les suivants sont de secours. Il regarde
## vers +Z.

const Poudre := preload("res://scripts/mondes/garlon/poudre.gd")
const NEIGE := preload("res://scripts/mondes/garlon/neige_sur_lui.gdshader")
const BRUIT := "res://assets/lieux/gnipa/bruit.webp"
const OR := Color(1.0, 0.83, 0.5)   # à parer : l'or pâle des autres boss
const FONDU := 0.12
const AVEC_LA_LANCE := ["chute"]    # à pied, tous les autres gestes sont à l'épée
const UNE_FOIS := ["cabre", "coupe", "chute", "releve", "fauche", "pique", "touche", "mort"]

var posture := "":
	set(valeur):
		posture = valeur
		_batir_la_posture(valeur)
		for nom: String in _corps:
			_corps[nom]["noeud"].visible = nom == posture
		geste = ""
		_reparaitre()
var geste := ""
var vu := false
## Faux dans la tempête : sans soleil, il n'a plus d'ombre.
var ombre := true:
	set(valeur):
		ombre = valeur
		_reparaitre()

var _fiches: Dictionary
var _corps := {}          # posture -> {noeud, joueur, fiche, mailles}, à sa première demande
var _couche: ShaderMaterial
var _fonte: Tween
var _souffle: CPUParticles3D
var _poudre: CPUParticles3D
var _pointe: MeshInstance3D
var _feu_de_pointe: OmniLight3D
var _repere: Node3D       # la pointe de l'arme en main, si le modèle la donne


func _init(fiches: Dictionary) -> void:
	name = "Corps"
	_couche = ShaderMaterial.new()
	_couche.shader = NEIGE
	_couche.set_shader_parameter("bruit", load(BRUIT))
	_fiches = fiches
	_souffle = Poudre.jet(20, 1.2, 0.2, 1.3)
	_souffle.explosiveness = 0.6
	_souffle.color = Color(1.0, 1.0, 1.0, 0.32)  # une buée, pas une boule
	_souffle.emission_sphere_radius = 0.06
	_souffle.gravity = Vector3(0.0, 0.5, 0.0)
	_souffle.spread = 16.0
	add_child(_souffle)
	_poudre = Poudre.jet(44, 0.8, 0.6, 3.4)
	add_child(_poudre)
	_allumer_la_pointe()


# Le cheval ne se charge que s'il sert : débranché, il ne coûte rien.
func _batir_la_posture(nom: String) -> void:
	if _corps.has(nom):
		return
	for fiche: Dictionary in _fiches[nom]:
		if ResourceLoader.exists(fiche["modele"]):
			_corps[nom] = _batir(fiche)
			return


func _batir(fiche: Dictionary) -> Dictionary:
	var noeud := Node3D.new()
	add_child(noeud)
	var modele := (load(fiche["modele"]) as PackedScene).instantiate() as Node3D
	noeud.add_child(modele)
	var joueurs := modele.find_children("*", "AnimationPlayer", true, false)
	var joueur: AnimationPlayer = null if joueurs.is_empty() else joueurs[0]
	var mailles := modele.find_children("*", "MeshInstance3D", true, false)
	for maille: MeshInstance3D in mailles:
		maille.material_overlay = _couche
		maille.extra_cull_margin = 3.0  # ses gestes sortent de sa boîte au repos
	var armes := {}
	for nom: String in ["lance", "epee"]:
		armes[nom] = {"arme": modele.find_child(nom, true, false), "pointe": modele.find_child("pointe_" + nom, true, false)}
	return {"noeud": noeud, "joueur": joueur, "fiche": fiche, "mailles": mailles, "armes": armes,
		"naseaux": modele.find_child("naseaux", true, false)}


## Vrai si le vrai modèle est là, pas celui de secours.
func definitif() -> bool:
	return not _corps[posture]["fiche"].get("secours", false)


func poser(nouveau: String, duree := 0.0) -> void:
	if nouveau == geste and not nouveau in UNE_FOIS:
		return
	geste = nouveau
	var corps: Dictionary = _corps[posture]
	_prendre("lance" if posture == "monte" or geste in AVEC_LA_LANCE else "epee")
	var clip: Array = corps["fiche"]["gestes"].get(geste, ["", 1.0])
	var joueur: AnimationPlayer = corps["joueur"]
	if joueur == null or not joueur.has_animation(clip[0]):
		return
	var animation := joueur.get_animation(clip[0])
	animation.loop_mode = Animation.LOOP_NONE if geste in UNE_FOIS else Animation.LOOP_LINEAR
	joueur.stop(true)
	joueur.play(clip[0], FONDU, animation.length / duree if duree > 0.0 else float(clip[1]))


## Le temps que dure ce geste, 0 s'il manque.
func duree_de(quoi: String) -> float:
	var corps: Dictionary = _corps[posture]
	var clip: Array = corps["fiche"]["gestes"].get(quoi, ["", 1.0])
	var joueur: AnimationPlayer = corps["joueur"]
	return joueur.get_animation(clip[0]).length / float(clip[1]) if joueur != null and joueur.has_animation(clip[0]) else 0.0


## Quand son arme touche, en secondes après le début du geste.
func impact_de(quoi: String) -> float:
	var clip: Array = _corps[posture]["fiche"]["gestes"].get(quoi, ["", 1.0])
	return float(clip[2]) / float(clip[1]) if clip.size() > 2 else 0.0


func _prendre(voulue: String) -> void:
	for nom: String in _corps[posture]["armes"]:
		var arme: Node3D = _corps[posture]["armes"][nom]["arme"]
		if arme != null:
			arme.visible = nom == voulue
	_repere = _corps[posture]["armes"][voulue]["pointe"]


# --- Le voir ou non -------------------------------------------------------------

## [param tenir_s] : la neige tient sur lui aussi longtemps, puis glisse.
func montrer(oui: bool, tenir_s := 0.0) -> void:
	if _fonte != null:
		_fonte.kill()
	vu = oui
	_couche.set_shader_parameter("couvert", 1.0 if oui else 0.0)
	if oui and tenir_s > 0.0:
		_fonte = create_tween()
		_fonte.tween_method(func(part: float) -> void: _couche.set_shader_parameter("couvert", part), 1.0, 0.25, tenir_s)
	_reparaitre()


func _reparaitre() -> void:
	if not _corps.has(posture):
		return
	_corps[posture]["noeud"].visible = vu or ombre
	for maille: MeshInstance3D in _corps[posture]["mailles"]:
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if vu else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


# --- La neige, le souffle, la pointe --------------------------------------------

## [param force] : 0, rien ; 1, un cheval lancé au galop. [param large] : le pied d'un homme
## en lève moins qu'un sabot.
func lever_la_neige(force: float, large := 1.0) -> void:
	_poudre.emitting = force > 0.02
	_poudre.speed_scale = lerpf(0.7, 1.3, clampf(force, 0.0, 1.0))
	_poudre.initial_velocity_max = lerpf(0.8, 4.6, clampf(force, 0.0, 1.0)) * large
	_poudre.scale_amount_max = lerpf(0.3, 0.85, clampf(force, 0.0, 1.0)) * large
	_poudre.emission_sphere_radius = 0.7 * large


func gerbe(force := 1.0) -> void:
	Poudre.gerbe(get_parent().get_parent(), global_position + Vector3.UP * 0.3, int(50.0 * force), 0.65 * force, 6.0 * force)


func souffler(oui: bool) -> void:
	_souffle.emitting = oui


## La pointe s'allume dans le vide : à parer. 0 : éteinte.
func allumer_la_pointe(part: float) -> void:
	_pointe.visible = part > 0.0
	_pointe.scale = Vector3.ONE * lerpf(0.4, 1.0, part)
	_feu_de_pointe.light_energy = part * 3.0


func _place(quoi: String, sinon: Vector3) -> Vector3:
	var p: Array = _corps[posture]["fiche"].get(quoi, [sinon.x, sinon.y, sinon.z])
	return Vector3(p[0], p[1], p[2])


func _process(_delta: float) -> void:
	if not _corps.has(posture):
		return
	var naseaux: Node3D = _corps[posture]["naseaux"]
	_souffle.position = to_local(naseaux.global_position) if naseaux != null else _place("naseaux", Vector3(0.0, 1.8, 0.5))
	_souffle.direction = Vector3(0.0, 0.25, 1.0)
	if _pointe.visible:
		_pointe.position = to_local(_repere.global_position) if _repere != null else _place("pointe", Vector3(0.0, 1.5, 2.6))
		_feu_de_pointe.position = _pointe.position


func _allumer_la_pointe() -> void:
	var feu := StandardMaterial3D.new()
	feu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feu.albedo_color = OR * 1.8
	var fuseau := SphereMesh.new()
	fuseau.radius = 0.045
	fuseau.height = 0.5
	fuseau.radial_segments = 8
	fuseau.rings = 4
	fuseau.material = feu
	_pointe = MeshInstance3D.new()
	_pointe.mesh = fuseau
	_pointe.rotation.x = PI / 2.0
	_pointe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pointe.visible = false
	add_child(_pointe)
	_feu_de_pointe = OmniLight3D.new()
	_feu_de_pointe.light_color = OR
	_feu_de_pointe.light_energy = 0.0
	_feu_de_pointe.omni_range = 5.0
	add_child(_feu_de_pointe)
