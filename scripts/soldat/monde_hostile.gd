extends Node
## =============================================================================
## monde_hostile.gd — Le monde essaie d'éliminer le Soldat du futur
## =============================================================================
## Tant que son malus agit (soldat_du_futur.gd, malus_actif()), le temps passé au même endroit
## monte en paliers (« monde_hostile.paliers_s », soldat_du_futur.json). Sortir de la zone fait
## redescendre d'un palier ; reposer le fusil remet tout à zéro. Rien ne vise une autre façon
## de jouer. Tout ce que tente le monde se voit venir et s'esquive.
##
## Palier 1 : les ennemis des environs se tournent vers lui, même ceux qui dormaient ; le vent
## se lève autour de lui (la poussière de poussiere_de_pierre.gd) et les oiseaux s'en vont (la
## volée de signes_de_vague.gd, oiseaux.gdshader).
## Les paliers 2 et 3 viendront ensuite ; ils sont déjà comptés et écrits au journal.

var palier := 0
var _soldat: Node
var _joueur: Node3D
var _temps := 0.0        # secondes de malus dans la zone
var _ancre := Vector3.ZERO
var _avant_tentative := 0.0
var _actif := false
var _vent: CPUParticles3D


const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const SignesDeVague := preload("res://scripts/signes_de_vague.gd")


func _init(soldat: Node) -> void:
	name = "MondeHostile"
	_soldat = soldat


func _fiche() -> Dictionary:
	return _soldat.reglages["monde_hostile"]


func _physics_process(delta: float) -> void:
	if _joueur == null:
		_joueur = _soldat.get("_joueur")
		if _joueur == null:
			return
	var actif: bool = _soldat.malus_actif()
	if actif != _actif:
		_actif = actif
		if not actif:
			_remettre_a_zero("le fusil est reposé")
		else:
			_ancre = _joueur.global_position
	if not actif:
		return
	_temps += delta
	if _vent != null:
		_vent.global_position = _joueur.global_position
	if _ancre.distance_to(_joueur.global_position) > float(_fiche()["zone_m"]):
		_changer_de_zone()
	var voulu := _palier_du_temps(_temps)
	if voulu != palier:
		_monter(voulu, "%d s au même endroit" % roundi(_temps))
	if palier >= 1:
		_avant_tentative -= delta
		if _avant_tentative <= 0.0:
			_avant_tentative = float(_fiche()["palier_1"]["entre_s"])
			_tourner_les_ennemis()


func _palier_du_temps(secondes: float) -> int:
	var n := 0
	for seuil: float in _fiche()["paliers_s"]:
		if secondes >= seuil:
			n += 1
	return n


# Une autre zone : un palier de moins, et le temps repart du début de ce palier.
func _changer_de_zone() -> void:
	_ancre = _joueur.global_position
	var seuils: Array = _fiche()["paliers_s"]
	var nouveau := maxi(palier - 1, 0)
	_temps = 0.0 if nouveau == 0 else float(seuils[nouveau - 1])
	if nouveau != palier:
		_monter(nouveau, "changement de zone")


func _monter(nouveau: int, cause: String) -> void:
	_noter("palier %d (avant %d) : %s" % [nouveau, palier, cause])
	if nouveau >= 1 and palier < 1:
		_lever_le_vent()
		_chasser_les_oiseaux()
	elif nouveau < 1:
		_calmer_le_vent()
	palier = nouveau
	_avant_tentative = 0.0


func _remettre_a_zero(cause: String) -> void:
	if palier > 0 or _temps > 0.0:
		_noter("palier 0 (avant %d) : %s" % [palier, cause])
	palier = 0
	_temps = 0.0
	_calmer_le_vent()


## Pour aller droit à un palier (commande de la liste privée) : le temps y est posé.
func aller_au_palier(n: int) -> String:
	if not _soldat.malus_actif():
		return "Le monde ne s'en prend qu'au Soldat, fusil en main."
	var seuils: Array = _fiche()["paliers_s"]
	n = clampi(n, 0, seuils.size())
	_temps = 0.0 if n == 0 else float(seuils[n - 1])
	_ancre = _joueur.global_position
	_monter(n, "commande")
	return "Palier %d." % n


# Palier 1 : ceux qui sont là se tournent vers lui, même endormis.
func _tourner_les_ennemis() -> void:
	var fiche: Dictionary = _fiche()["palier_1"]
	var venus := 0
	var proches := 0
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi is Node3D or not ennemi.has_method("rejoindre"):
			continue
		if (ennemi as Node3D).global_position.distance_to(_joueur.global_position) > float(fiche["rayon_m"]):
			continue
		proches += 1
		if ennemi.rejoindre(float(fiche["acharnement_s"])):
			venus += 1
	if venus > 0:
		_noter("palier 1, tentative : %d ennemi(s) sur %d à moins de %.0f m se tournent vers lui" % [venus, proches, fiche["rayon_m"]])


# Palier 1 : de la poussière file autour de lui, toujours du même côté, et le suit.
func _lever_le_vent() -> void:
	var fiche: Dictionary = _fiche()["palier_1"]["vent"]
	var sens := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	var rayon := float(fiche["rayon_m"])
	_vent = Poussiere.preparer(Vector3(rayon, 1.5, rayon), int(fiche["grains"]), 2.5, sens * float(fiche["force_m_s"]), 3.0, Poussiere.TERRE)
	_vent.name = "Vent"
	_vent.one_shot = false
	_vent.explosiveness = 0.0
	_vent.gravity = Vector3.ZERO
	_vent.top_level = true
	add_child(_vent)
	_vent.global_position = _joueur.global_position
	_vent.emitting = true
	_noter("palier 1, tentative : le vent se lève (%.0f m/s)" % float(fiche["force_m_s"]))


func _calmer_le_vent() -> void:
	if _vent == null:
		return
	_vent.emitting = false
	var fin := _vent.create_tween()  # lié à lui : s'il part avant, rien ne reste
	fin.tween_interval(_vent.lifetime)
	fin.tween_callback(_vent.queue_free)
	_vent = null
	_noter("le vent retombe")


# Palier 1 : une volée prend son envol près de lui, tourne un peu et part au loin.
func _chasser_les_oiseaux() -> void:
	var fiche: Dictionary = _fiche()["palier_1"]["oiseaux"]
	var nombre := int(fiche["nombre"])
	var volee := MultiMesh.new()
	volee.transform_format = MultiMesh.TRANSFORM_3D
	volee.use_custom_data = true
	volee.mesh = SignesDeVague._un_oiseau()
	volee.instance_count = nombre
	for i in nombre:
		volee.set_instance_transform(i, Transform3D.IDENTITY.scaled(Vector3.ONE * 0.5))
		volee.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	var oiseaux := MultiMeshInstance3D.new()
	oiseaux.name = "OiseauxQuiPartent"
	oiseaux.multimesh = volee
	oiseaux.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	oiseaux.custom_aabb = AABB(Vector3(-30.0, -1.0, -30.0), Vector3(60.0, 40.0, 60.0))
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/oiseaux.gdshader")
	matiere.set_shader_parameter("rayon_m", 12.0)
	matiere.set_shader_parameter("hauteur_m", 16.0)
	matiere.set_shader_parameter("clarte", Color(0.2, 0.2, 0.22))
	oiseaux.material_override = matiere
	oiseaux.top_level = true
	add_child(oiseaux)
	var depart := _joueur.global_position + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * 15.0
	oiseaux.global_position = depart
	var loin := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * float(fiche["loin_m"]) + Vector3.UP * 40.0
	var envol := create_tween()
	envol.tween_method(func(part: float) -> void: matiere.set_shader_parameter("envol", part), 0.0, 1.0, 3.0)
	envol.tween_property(oiseaux, "global_position", depart + loin, float(fiche["depart_s"])).set_ease(Tween.EASE_IN)
	envol.tween_callback(oiseaux.queue_free)
	_noter("palier 1, tentative : %d oiseaux s'envolent et quittent les lieux" % nombre)


func _noter(message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("monde_hostile", message)
