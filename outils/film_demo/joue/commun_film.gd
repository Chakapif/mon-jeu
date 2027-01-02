extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## commun_film.gd — Jouer un combat qu'on a envie de regarder
## =============================================================================
## Un fichier par quête, « joue/<id de la quête>.gd », qui étend celui-ci. Mêmes règles que les combats du pilote
## (outils/pilote_combats/commun.gd) : il lit le jeu et n'envoie que des touches et des clics. Aucune aide.
## En plus, pour l'image : il choisit ce qui est devant lui, reste là où la vue a de la place, garde ses
## objets à lancer pour les groupes, et bouge au lieu d'attendre.

var cadreur: Node
var _centre := Vector3.ZERO
var _rayon := 12.0
var _face := Vector3.ZERO     # d'où ils viennent
var _objet_a := -100.0
var _choix_a := -100.0
var _pas_a := 0.0
var _soin_a := -100.0


func arene(centre: Vector3, rayon: float, face: Vector3) -> void:
	_centre = centre
	_rayon = rayon
	_face = face


## La molette, comme un joueur : la vue le plus loin possible.
func reculer_la_vue(p) -> void:
	for i in 14:
		p._souris(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, true)
		p._souris(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, false)
		await p.process_frame


func regarder(p, ou: Vector3) -> bool:
	return p._orienter(ou - p._joueur.global_position)


func ennemis(p, rayon: float) -> Array[Node3D]:
	var tous: Array[Node3D] = []
	for groupe: String in ["ennemis", "boss"]:
		for n: Node in p.get_nodes_in_group(groupe):
			if vivant(n) and not n in tous and distance(p, n) <= rayon and not p._mannequin(n):
				tous.append(n)
	return tous


## Une image de combat. Toujours vrai : c'est l'étape qui dit quand c'est fini.
func se_battre(p) -> bool:
	if not heros_vivant(p):
		return true
	var t: float = p._temps
	var tous := ennemis(p, 40.0)
	if vie(p) < vie_max(p) * 0.45 and t - _soin_a > 2.0:
		_soin_a = t
		barre(p, ["soin", "grand_soin"], "se soigner")
	if t - _choix_a > 0.5:
		_choix_a = t
		_choisir(p, tous)
	if not vivant(cible):
		_attendre_en_place(p)
		return true
	var d := distance(p, cible)
	if d > 5.0 and d < 17.0 and _groupe_autour(cible, tous, 4.5) >= 3 and regarder(p, cible.global_position) and t - _objet_a > 1.0 and _lancer_pret(p):
		_objet_a = t
		_compter("lancé")
		_cibler_et_lancer(p)
		return true
	if d > 5.0 and t - _objet_a > 0.8 and regarder(p, cible.global_position) and _au_loin(p):
		return true
	# Trop loin de la place : il laisse venir, en se décalant, au lieu de courir au milieu d'eux.
	var la: Vector3 = cible.global_position
	if d > 4.0 and Vector2(la.x - _centre.x, la.z - _centre.z).length() > _rayon:
		_attendre_en_place(p)
		return true
	frapper(p)
	return true


func _choisir(p, tous: Array[Node3D]) -> void:
	var devant := Vector3(sin(float(p._joueur.cap)), 0.0, cos(float(p._joueur.cap)))
	var mieux: Node3D = null
	var note := INF
	for e in tous:
		var vers: Vector3 = e.global_position - p._joueur.global_position
		if absf(vers.y) > 3.0:
			continue
		vers.y = 0.0
		var n := vers.length() + 3.0 * devant.angle_to(vers.normalized()) - (1.5 if e == cible else 0.0)
		if n < note:
			note = n
			mieux = e
	if mieux != null and mieux != cible:
		viser(p, mieux, "film")


func _groupe_autour(qui: Node3D, tous: Array[Node3D], rayon: float) -> int:
	return tous.filter(func(e: Node3D) -> bool: return e.global_position.distance_to(qui.global_position) <= rayon).size()


func _attendre_en_place(p) -> void:
	tenir(p, KEY_Q, false)
	tenir(p, KEY_E, false)
	var vers: Vector3 = _centre - p._joueur.global_position
	vers.y = 0.0
	if vers.length() > 2.5:
		regarder(p, _face)
		aller_dans(p, vers)
		return
	tenir(p, KEY_W, false)
	tenir(p, KEY_S, false)
	regarder(p, _face)


## Une attaque de la barre qui porte loin, prête. Chaque quête peut en dire d'autres.
func sorts_de_loin() -> Array:
	return ["boule_de_feu", "foudre", "tir_puissant"]


func _au_loin(p) -> bool:
	if p._temps - _barre_a < 0.7:
		return false
	for sort: String in sorts_de_loin():
		for i in mini(cases(p).size(), 9):
			if _sort_de(cases(p)[i]) == sort and _pret(p, sort):
				_barre_a = p._temps
				_cliquer_la_cible(p)
				return barre(p, [sort], "de loin")
	return false


func _cliquer_la_cible(p) -> void:
	var ecran: Vector3 = cible.global_position + Vector3.UP
	if not p._camera.is_position_behind(ecran):
		p._clic(p._camera.unproject_position(ecran), MOUSE_BUTTON_RIGHT)


func _lancer_pret(p) -> bool:
	var j: Node = p._joueur_commun
	return j.attente_objet <= 0.0 and _case_a_lancer(p) >= 0


func _case_a_lancer(p) -> int:
	var j: Node = p._joueur_commun
	for i in j.barre_objets.size():
		var cle := str(j.barre_objets[i])
		if cle.begins_with("bombe") and j.inventaire.possede(cle):
			return i
	return -1


func _cibler_et_lancer(p) -> void:
	var i := _case_a_lancer(p)
	_cliquer_la_cible(p)
	for n in 6:
		await p.process_frame
	for enfonce: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = (KEY_1 + i) as Key
		touche.keycode = touche.physical_keycode
		touche.alt_pressed = true
		touche.pressed = enfonce
		Input.parse_input_event(touche)
		Input.flush_buffered_events()
		await p.process_frame


## Pour choisir une place, au journal : « # » un obstacle entre 0,5 et 1,5 m de haut, un mètre par lettre, le nord en haut.
func sonder(p, centre: Vector3, rayon: int) -> void:
	var espace: PhysicsDirectSpaceState3D = p._joueur.get_world_3d().direct_space_state
	var forme := BoxShape3D.new()
	forme.size = Vector3(0.9, 1.0, 0.9)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = forme
	q.collision_mask = 1
	for z in range(-rayon, rayon + 1):
		var ligne := ""
		for x in range(-rayon, rayon + 1):
			q.transform = Transform3D(Basis(), centre + Vector3(x, 1.0, z))
			ligne += "o" if x == 0 and z == 0 else ("." if espace.intersect_shape(q, 1).is_empty() else "#")
		print("PLAN %4d %s" % [roundi(centre.z) + z, ligne])
