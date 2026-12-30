extends Node
## =============================================================================
## visites_a_la_statue.gd — Les habitants s'arrêtent parfois devant la statue
## =============================================================================
## De temps en temps, un habitant de la cour (titres.json, « visites ») quitte sa place à
## pas lents, par la carte des chemins (navigation_ennemis.gd), se tient un moment devant la
## statue et la regarde, puis rentre. Jamais quand le héros est près de sa place, lui parle,
## ou quand des ennemis sont dans la cour : il rentre alors tout de suite. Un habitant dont
## le corps n'a pas de geste de marche ne bouge pas. Rien n'est sauvegardé : une carte
## rouverte le remet à sa place. Enfant de statue_du_vainqueur.gd. Chaque départ, arrêt et
## retour va au journal de partie (catégorie « titres »).

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const MARCHES := ["Walking_A", "Walking_B", "Walk", "walk", "Walking"]
const BIBLIOTHEQUE := "visite"
const RECALCUL_S := 0.3
const GRAVITE := 18.0

enum Etat { ATTEND, VA, REGARDE, RENTRE }

var etat := Etat.ATTEND
## L'habitant en visite, null s'il n'y en a pas.
var visiteur: CharacterBody3D

var _r: Dictionary = Titres.donnees()["statue"]["visites"]
var _statue: Node3D
var _prochaine := 0.0
var _reste := 0.0
var _place: Transform3D
var _regard := Vector3.ZERO
var _calque := 0
var _masque := 0
var _but := Vector3.ZERO
var _chemin := PackedVector3Array()
var _point := 0
var _perime := 0.0
var _bloque := 0.0
var _marche := ""


func _init(statue: Node3D) -> void:
	name = "Visites"
	_statue = statue


func _ready() -> void:
	_prochaine = randf_range(float(_r["premiere_s"][0]), float(_r["premiere_s"][1]))


func _physics_process(delta: float) -> void:
	if etat == Etat.ATTEND:
		_prochaine -= delta
		if _prochaine <= 0.0:
			_prochaine = randf_range(float(_r["entre_s"][0]), float(_r["entre_s"][1]))
			_partir(_choisir())
		return
	if not is_instance_valid(visiteur):
		etat = Etat.ATTEND
		return
	visiteur.velocity = Vector3(0.0, 0.0 if visiteur.is_on_floor() else visiteur.velocity.y - GRAVITE * delta, 0.0)
	if visiteur.en_dialogue:
		_jouer(false)
		return  # dialogue.gd le tourne vers le héros
	if etat != Etat.RENTRE and _doit_rentrer(visiteur):
		_noter("%s rentre plus tôt : le héros approche de sa place, ou des ennemis de la cour" % visiteur.donnees["nom"])
		_changer(Etat.RENTRE)
	match etat:
		Etat.VA:
			if _avancer(_but, delta):
				_changer(Etat.REGARDE)
				_noter("%s s'arrête devant la statue, en %s, pour %.0f s" % [visiteur.donnees["nom"], _lieu(visiteur.global_position), _reste])
			elif _bloque > float(_r["bloque_s"]):
				_noter("%s ne passe pas, en %s : il rentre" % [visiteur.donnees["nom"], _lieu(visiteur.global_position)])
				_changer(Etat.RENTRE)
		Etat.REGARDE:
			_se_tourner(_statue.global_position - visiteur.global_position, delta)
			_reste -= delta
			if _reste <= 0.0:
				_changer(Etat.RENTRE)
		Etat.RENTRE:
			if _avancer(_place.origin, delta):
				_arriver()
			elif _bloque > float(_r["bloque_s"]) and not _en_vue(visiteur.global_position):
				_noter("%s, coincé en %s hors de vue, est remis à sa place" % [visiteur.donnees["nom"], _lieu(visiteur.global_position)])
				_arriver()


## Fait partir [param pnj] tout de suite (tests, images). Faux s'il ne peut pas marcher.
func faire_venir(pnj: CharacterBody3D) -> bool:
	if etat != Etat.ATTEND or not _peut_marcher(pnj):
		return false
	_partir(pnj)
	return etat == Etat.VA


# Celui qui peut venir : un habitant de la liste, à sa place, assez près, que personne
# n'attend. Au hasard entre eux.
func _choisir() -> CharacterBody3D:
	var candidats := []
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if pnj is CharacterBody3D and str(pnj.id_pnj) in _r["habitants"] and not pnj.en_dialogue \
				and not _en_route(pnj) and _a_plat(pnj.global_position - _statue.global_position).length() <= float(_r["portee_m"]) \
				and not _doit_rentrer(pnj):
			candidats.append(pnj)
	candidats.shuffle()
	for pnj: CharacterBody3D in candidats:
		if _peut_marcher(pnj):
			return pnj
	return null


func _partir(pnj: CharacterBody3D) -> void:
	if pnj == null:
		return
	visiteur = pnj
	_place = pnj.global_transform
	_regard = pnj.modele_racine.rotation
	_calque = pnj.collision_layer
	_masque = pnj.collision_mask
	# Devant la statue, un peu de côté, à distance pour la regarder en entier.
	var cote := _statue.global_basis.x * randf_range(-float(_r["ecart_m"]), float(_r["ecart_m"]))
	_but = _statue.global_position + _statue.devant() * float(_r["distance_m"]) + cote
	pnj.collision_layer = 0
	pnj.collision_mask = Calques.OBSTACLES
	_noter("%s part voir la statue, de %s vers %s" % [pnj.donnees["nom"], _lieu(pnj.global_position), _lieu(_but)])
	var joueur := _joueur()
	if joueur != null:
		pnj.add_collision_exception_with(joueur)
	_changer(Etat.VA)


func _changer(nouvel: Etat) -> void:
	etat = nouvel
	_chemin.clear()
	_perime = 0.0
	_bloque = 0.0
	if etat == Etat.REGARDE:
		_reste = randf_range(float(_r["reste_s"][0]), float(_r["reste_s"][1]))
	_jouer(etat == Etat.VA or etat == Etat.RENTRE)


func _arriver() -> void:
	visiteur.velocity = Vector3.ZERO
	visiteur.global_transform = _place
	visiteur.modele_racine.rotation = _regard
	visiteur.collision_layer = _calque
	visiteur.collision_mask = _masque
	var joueur := _joueur()
	if joueur != null:
		visiteur.remove_collision_exception_with(joueur)
	visiteur.reset_physics_interpolation()
	_jouer(false)
	_noter("%s est revenu à sa place, en %s" % [visiteur.donnees["nom"], _lieu(visiteur.global_position)])
	visiteur = null
	etat = Etat.ATTEND


## Le héros approche de sa place, ou des ennemis sont dans la cour.
func _doit_rentrer(pnj: CharacterBody3D) -> bool:
	var place: Vector3 = _place.origin if pnj == visiteur else pnj.global_position
	var joueur := _joueur()
	if joueur != null and _a_plat(joueur.global_position - place).length() < float(_r["heros_pres_m"]):
		return true
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi.is_inside_tree() and ennemi.visible \
				and _a_plat(ennemi.global_position - _statue.global_position).length() < float(_r["ennemis_m"]):
			return true
	return false


# Vrai une fois arrivé.
func _avancer(but: Vector3, delta: float) -> bool:
	var ecart := _a_plat(but - visiteur.global_position)
	if ecart.length() < 0.35:
		return true
	_perime -= delta
	if _perime <= 0.0:
		_perime = RECALCUL_S
		_chemin = Navigation.pour(visiteur).chemin(visiteur.global_position, but)
		_point = 1
	var direction := ecart.normalized()
	while _point < _chemin.size():
		var vers := _a_plat(_chemin[_point] - visiteur.global_position)
		if vers.length() > 0.3:
			direction = vers.normalized()
			break
		_point += 1
	visiteur.velocity += direction * float(_r["vitesse"])
	visiteur.move_and_slide()
	var reelle := visiteur.get_real_velocity()
	_bloque = 0.0 if Vector2(reelle.x, reelle.z).length() > float(_r["vitesse"]) * 0.3 else _bloque + delta
	_se_tourner(direction, delta)
	return false


# --- Son pas ----------------------------------------------------------------------

func _peut_marcher(pnj: CharacterBody3D) -> bool:
	if pnj.lecteur == null or pnj.modele_racine.get_child_count() == 0:
		return false
	if pnj.lecteur.has_animation_library(BIBLIOTHEQUE):
		return not pnj.lecteur.get_animation_library(BIBLIOTHEQUE).get_animation_list().is_empty()
	var modele: Node = pnj.modele_racine.get_child(0)
	var bibliotheque := AnimationLibrary.new()
	for sien: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		for nom: String in MARCHES:
			if sien.has_animation(nom) and bibliotheque.get_animation_list().is_empty():
				var geste := sien.get_animation(nom).duplicate() as Animation
				geste.loop_mode = Animation.LOOP_LINEAR
				bibliotheque.add_animation(nom, geste)
	if not bibliotheque.get_animation_list().is_empty():
		pnj.lecteur.add_animation_library(BIBLIOTHEQUE, bibliotheque)
	# Sinon la marche de KayKit : un habitant a les mêmes noms d'os (gestes_realistes.gd).
	elif not AnimationsKayKit.charger(pnj.lecteur, modele, BIBLIOTHEQUE, [MARCHES[0]], [MARCHES[0]],
			AnimationsKayKit.FICHIERS_ANIMATIONS, false):
		pnj.lecteur.add_animation_library(BIBLIOTHEQUE, bibliotheque)  # vide : il ne viendra pas
	var lue: AnimationLibrary = pnj.lecteur.get_animation_library(BIBLIOTHEQUE) if pnj.lecteur.has_animation_library(BIBLIOTHEQUE) else null
	return lue != null and not lue.get_animation_list().is_empty()


func _jouer(marche: bool) -> void:
	if not is_instance_valid(visiteur):
		return
	var lecteur: AnimationPlayer = visiteur.lecteur
	var clip: String = BIBLIOTHEQUE + "/" + str(lecteur.get_animation_library(BIBLIOTHEQUE).get_animation_list()[0]) \
		if marche else visiteur.bibliotheque_animations + "/" + visiteur.anim_repos
	if lecteur.has_animation(clip) and lecteur.current_animation != clip:
		lecteur.play(clip, 0.3)


func _se_tourner(vers: Vector3, delta: float) -> void:
	if _a_plat(vers).length() < 0.05:
		return
	var modele: Node3D = visiteur.modele_racine
	modele.global_rotation.y = lerp_angle(modele.global_rotation.y,
		atan2(vers.x, vers.z) + visiteur.decalage_orientation, clampf(6.0 * delta, 0.0, 1.0))


func _en_route(pnj: Node) -> bool:
	var accompagnement := pnj.get_node_or_null("Accompagnement")
	return accompagnement != null and accompagnement.etat != 0


func _en_vue(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and (camera.is_position_in_frustum(point + Vector3.UP * 0.2)
		or camera.is_position_in_frustum(point + Vector3.UP * 1.8))


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("titres", message)


func _lieu(point: Vector3) -> String:
	return get_node("/root/Debug").lieu(point)


func _joueur() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _exit_tree() -> void:
	if is_instance_valid(visiteur) and visiteur.is_inside_tree():
		_arriver()
