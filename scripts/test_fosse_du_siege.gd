extends SceneTree
## =============================================================================
## test_fosse_du_siege.gd — Au pied du premier mur, on remonte à pied sur la chaussée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fosse_du_siege.gd
## Sur le banc du grand siège (scripts/grand_siege/banc.gd), le vrai héros, son vrai corps, à sa
## vitesse : posé tous les deux mètres le long du pied du mur, il marche jusqu'au point voisin, plus
## près de la porte, et le premier jusqu'à la chaussée. Puis là où il était tombé, devant la tour de
## la porte, des deux côtés. Puis le journal du creux (grand_siege/creux.gd). Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Creux := preload("res://scripts/grand_siege/creux.gd")
const CHAUSSEE_X := 12.0
const CHAUSSEE_DEMI := 2.8      # m : le dessus de la chaussée
const CHAUSSEE_Z := Vector2(-44.0, -5.6)
const PAS_M := 2.0
const PAR_PAS_S := 6.0          # pour deux mètres à 5 m/s, c'est large : au-delà, il est coincé
## Vus en jeu : la fente entre la tour de la porte et le palier de la poterne, à l'est ; puis à
## l'ouest, devant l'autre tour.
const LA_OU_IL_EST_TOMBE := [Vector2(19.8, -6.7), Vector2(19.0, -5.4), Vector2(-6.5, -6.9)]

var _echecs := 0
var _banc: Node3D
var _nuit: Node3D
var _heros: CharacterBody3D
var _creux: Node
var _lignes: Array[String] = []
var _vitesse := 5.0


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	_vitesse = float(Catalogue.reglage("vitesse_joueur"))
	_banc = Banc.new()
	_banc.avec_image = false
	root.add_child(_banc)
	_nuit = _banc.nuit
	_heros = _banc.heros
	_heros.set_physics_process(false)  # on le fait marcher ici, avec son corps à lui
	_nuit.set_process(false)  # la nuit attend : personne ne vient
	_nuit.set_physics_process(false)
	_creux = Creux.new()
	_nuit.add_child(_creux)
	await _images(10)
	_creux.set_physics_process(false)  # il servira à la fin : là, on pose le héros sans cesse
	await _tester_le_pied_du_mur()
	await _tester_la_ou_il_est_tombe()
	await _tester_le_journal()
	print("FOSSE DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _sur_la_chaussee(p: Vector3) -> bool:
	return absf(p.x - CHAUSSEE_X) <= CHAUSSEE_DEMI and p.z >= CHAUSSEE_Z.x and p.z <= CHAUSSEE_Z.y \
		and p.y >= _nuit.hauteur(CHAUSSEE_X, p.z) - 0.3


func _poser(ou: Vector2) -> bool:
	# Un peu au-dessus du sol : sur une pente, son pied rond toucherait déjà le flanc.
	_heros.global_position = Vector3(ou.x, _nuit.hauteur(ou.x, ou.y) + 0.2, ou.y)
	_heros.velocity = Vector3.ZERO
	return not _heros.test_move(_heros.global_transform, Vector3.ZERO, null, 0.001, false)


# Le premier endroit libre devant le mur, à ce x : contre le mur, ou devant la tour qui dépasse.
func _au_pied(x: float) -> Variant:
	for i in 24:
		var ici := Vector2(x, -2.9 - 0.5 * i)
		if _poser(ici):
			return ici
	return null


# Il marche vers chaque étape, en ligne droite, à sa vitesse, par son corps : rend vrai s'il arrive
# à moins de 0,8 m de la dernière.
func _marcher(etapes: Array[Vector2], fini: Callable) -> bool:
	var delta := 1.0 / 60.0
	for but: Vector2 in etapes:
		var temps := 0.0
		while temps < PAR_PAS_S:
			var ici := Vector2(_heros.global_position.x, _heros.global_position.z)
			if fini.call() or ici.distance_to(but) < 0.4:
				break
			var sens := (but - ici).normalized() * _vitesse
			var chute := 0.0 if _heros.is_on_floor() else _heros.velocity.y - 18.0 * delta
			_heros.velocity = Vector3(sens.x, chute, sens.y)
			_heros.move_and_slide()
			await physics_frame
			temps += delta
		if fini.call():
			return true
	return false


func _tester_le_pied_du_mur() -> void:
	print("-- Le pied du mur, tous les %.0f m --" % PAS_M)
	var ouest: Array[Vector2] = []
	var est: Array[Vector2] = []
	var sans_place: Array[float] = []
	var x := CHAUSSEE_X - 4.0
	while x >= -40.0:
		var ici = _au_pied(x)
		if ici != null:
			ouest.append(ici)
		else:
			sans_place.append(x)
		x -= PAS_M
	x = CHAUSSEE_X + 4.0
	while x <= 40.0:
		var ici = _au_pied(x)
		if ici != null:
			est.append(ici)
		else:
			sans_place.append(x)
		x += PAS_M
	_verifier(sans_place.is_empty(), "%d points à l'ouest de la porte, %d à l'est ; aucune place pour lui en x = %s" % [ouest.size(), est.size(), sans_place])
	for cote in [ouest, est]:
		var avant := Vector2.INF  # le point voisin, déjà remonté
		for ici: Vector2 in cote:
			_poser(ici)
			var bas := _heros.global_position.y
			var etapes: Array[Vector2] = []
			var but := avant
			if avant == Vector2.INF:
				but = Vector2(CHAUSSEE_X, -9.0)
			# D'abord s'écarter du mur ou y revenir, puis le long : jamais en biais contre un coin.
			etapes.append(Vector2(ici.x, but.y))
			etapes.append(but)
			var arrive := func() -> bool:
				var p := _heros.global_position
				if avant == Vector2.INF:
					return _sur_la_chaussee(p)
				return Vector2(p.x, p.z).distance_to(avant) < 0.8 and absf(p.y - _nuit.hauteur(avant.x, avant.y)) < 0.6
			var ok: bool = await _marcher(etapes, arrive)
			var p := _heros.global_position
			_verifier(ok, "de (%.0f, %.1f, %.1f), il remonte à pied vers %s : arrivé en (%.1f, %.1f, %.1f)" % [
				ici.x, bas, ici.y, "la chaussée" if avant == Vector2.INF else "(%.0f, %.1f)" % [avant.x, avant.y], p.x, p.y, p.z])
			if not ok:
				break  # la suite du côté passe par là
			avant = ici


func _tester_la_ou_il_est_tombe() -> void:
	print("-- Là où il était tombé, devant la tour de la porte --")
	for ici: Vector2 in LA_OU_IL_EST_TOMBE:
		if ici.x > CHAUSSEE_X:
			_verifier(_nuit.hauteur(ici.x, ici.y) > -0.5, "en (%.1f, %.1f) le sol est à %.2f m, au niveau du palier" % [ici.x, ici.y, _nuit.hauteur(ici.x, ici.y)])
		else:
			var mur: float = _nuit.hauteur(ici.x, -2.6)
			_verifier(mur > -2.5, "en (%.1f, %.1f), le glacis monte jusqu'au mur : %.2f m au pied, %.2f m contre le mur" % [ici.x, ici.y, _nuit.hauteur(ici.x, ici.y), mur])
		_verifier(_creux.bord_autour(Vector3(ici.x, _nuit.hauteur(ici.x, ici.y), ici.y)) < float(_creux.reglages["bord_m"]), "ce n'est plus un creux")
		_poser(ici)
		var etapes: Array[Vector2] = [Vector2(ici.x, -9.0), Vector2(CHAUSSEE_X, -9.0)]
		var ok: bool = await _marcher(etapes, func() -> bool: return _sur_la_chaussee(_heros.global_position))
		_verifier(ok, "de là, il rejoint la chaussée à pied")
	var champ := Vector3(-20, _nuit.hauteur(-20, -6), -6)
	_verifier(_creux.bord_autour(champ) < float(_creux.reglages["bord_m"]), "au pied du mur, loin de la porte : pas un creux non plus")


func _tester_le_journal() -> void:
	print("-- Le journal du creux --")
	var regle: Dictionary = _creux.reglages
	var bord := float(regle["bord_m"])
	_poser(Vector2(-20, -8))
	_heros.velocity = Vector3.ZERO
	await _images(5)
	_creux.set_physics_process(true)
	regle["bord_m"] = -1000.0  # ici, tout compte pour un creux
	await _images(roundi(60 * (float(regle["apres_s"]) + 1.0)))
	_verifier(_creux.note and _trace("creux : le héros y est depuis") == 1, "resté %.0f s, une ligne : %s" % [regle["apres_s"], _derniere("creux")])
	regle["bord_m"] = 1000.0  # et plus rien
	await _images(60)
	_verifier(not _creux.note and _trace("en sort après") == 1 and _trace("à pied") == 1, "il en sort à pied : %s" % _derniere("creux"))
	regle["bord_m"] = -1000.0
	await _images(roundi(60 * (float(regle["apres_s"]) + 1.0)))
	_poser(Vector2(-20, -30))
	await _images(60)
	_verifier(_trace("sans marcher") == 1, "porté ailleurs d'un coup, c'est dit : %s" % _derniere("creux"))
	regle["bord_m"] = bord
	_creux.set_physics_process(false)


func _trace(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


func _derniere(morceau: String) -> String:
	for i in range(_lignes.size() - 1, -1, -1):
		if morceau in _lignes[i]:
			return _lignes[i].strip_edges()
	return "(aucune)"
