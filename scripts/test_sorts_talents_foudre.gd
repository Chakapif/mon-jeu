extends "res://scripts/test_boss_final_foudre.gd"
## =============================================================================
## test_sorts_talents_foudre.gd — Charge et téléportation ne sautent aucun passage
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_talents_foudre.gd
## Sur le vrai combat de la Foudre : des sept plateformes et de chaque passage, dans
## toutes les directions. Ni mur, ni cloison du labyrinthe, ni vide, ni obstacle qui
## arrive ne se franchit gratuitement. Les outils viennent de test_boss_final_foudre.gd.

const ArriveeTeleportation := preload("res://scripts/arrivee_teleportation.gd")
const TELEPORTATION := "teleportation_mage"
const CHARGE := "charge_chevalier"
const DIRECTIONS := 24
const DIRECTIONS_DE_CHARGE := 6
## Un vide plus court n'est qu'un angle coupé.
const VIDE_M := 0.5
## Devant lui, l'obstacle qui arrive : à portée des deux sorts.
const DEVANT_M := 8.0

var _passage: Node3D
## La charge dont les portes du labyrinthe lui sont ouvertes, notée avant qu'il bouge : un
## pylône peut la changer dans l'image même où il vient de passer une porte.
var _ouverte := Formes.RIEN


func _lancer() -> void:
	print("=== Les sorts de l'arbre dans le combat de la Foudre ===")
	Catalogue.choisir_reglages("essai")
	var graine := int(OS.get_environment("GRAINE")) if OS.has_environment("GRAINE") else 7
	seed(graine)
	await _preparer()
	_verifier(_combat.sorts_talents != null, "les sorts de l'arbre sont là")
	await _depuis_les_plateformes()
	await _sur_le_pont()
	await _face_aux_obstacles()
	await _sur_les_dalles_de_memoire()
	await _devant_les_murs()
	await _face_au_balayage()
	await _dans_le_labyrinthe()
	await _sur_l_echiquier()
	await _porte_par_l_aimant()
	_monde.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------------

func _direction(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS)


func _tourner(sens: Vector3) -> void:
	_joueur.cap = atan2(sens.x, sens.z)


func _a_pied_sec(point: Vector3) -> bool:
	return not ArriveeTeleportation.sol_sous(_joueur, point).is_empty()


## Ce passage, ouvert. Y arriver au bout ne fait pas passer à la plateforme suivante.
func _entrer(nom: String) -> void:
	_passage = await _ouvrir(nom)
	_passage.traverse.disconnect(_p.phase._sur_traverse)


## De chaque place, dans toutes les directions : téléporté, puis en charge depuis
## [param departs] d'entre elles. [param faute] (départ, arrivée) rend ce qu'il a franchi
## sans en avoir le droit, ou "". [param par_image] : la charge glisse le long des murs, on
## la suit donc pas à pas ; au-dessus des vides, elle l'est toujours.
func _essayer(titre: String, places: Array, faute: Callable, departs := 8, par_image := false) -> void:
	var distance := float(Catalogue.obtenir_capacite(TELEPORTATION)["distance"])
	var fautes := []
	var loin := 0.0
	for place: Vector3 in places:
		_poser(place)
		await physics_frame
		for i in DIRECTIONS:
			_noter_la_charge()
			var arrivee := ArriveeTeleportation.chercher(_joueur, _direction(i), distance)
			loin = maxf(loin, Formes.a_plat(place, arrivee))
			var quoi: String = faute.call(place, arrivee)
			if quoi != "" or not _a_pied_sec(arrivee):
				fautes.append("%s vers %d : %s" % [_passage_ou(place), i, quoi if quoi != "" else "pas de sol"])
	_verifier(fautes.is_empty(), "%s : aucune téléportation ne triche (%d sur %d, au plus loin %.1f m) %s" % [titre, fautes.size(), places.size() * DIRECTIONS, loin, fautes.slice(0, 4)])
	fautes = []
	var parties := 0
	for rang in range(0, places.size(), maxi(places.size() / departs, 1)):
		for i in DIRECTIONS_DE_CHARGE:
			_neuf()
			_poser(places[rang])
			_tourner(_direction(i * DIRECTIONS / DIRECTIONS_DE_CHARGE))
			await _secondes(0.1)
			var depart := _joueur.global_position
			if not _combat.lancer(CHARGE):
				continue  # un vide ou un mur juste devant : elle ne part pas
			parties += 1
			var quoi := ""
			var ici := depart
			var trajet := [depart]
			for image in 42:
				_noter_la_charge()
				await _pas()
				if par_image and quoi == "":
					quoi = faute.call(ici, _joueur.global_position)
				ici = _joueur.global_position
				trajet.append(ici)
			if faute == _vide_franchi:
				quoi = _vide_du_trajet(trajet)
			elif not par_image:
				quoi = faute.call(depart, ici)
			if _punitions.any(func(x: Array) -> bool: return x[0] == "foudre.chute") or not _a_pied_sec(ici):
				quoi += " tombé"
			if quoi != "":
				fautes.append("%s vers %d : %s ; finit en %s, puni %s, à %.2f m" % [_passage_ou(places[rang]), i, quoi, ici, _punitions, Formes.a_plat(ici, _p.chemin.centre(_p.phase.etape))])
	_verifier(parties > 0 and fautes.is_empty(), "%s : aucune charge ne triche ni ne tombe (%d sur %d) %s" % [titre, fautes.size(), parties, fautes.slice(0, 4)])


func _noter_la_charge() -> void:
	if is_instance_valid(_passage) and "_ouvertes" in _passage:
		_ouverte = _passage._ouvertes.get(_joueur, Formes.RIEN)


func _passage_ou(point: Vector3) -> Vector2:
	return (_passage.ou(point) if is_instance_valid(_passage) else Vector2(point.x, point.z)).snappedf(0.1)


# --- Les plateformes et le pont -------------------------------------------------------

func _depuis_les_plateformes() -> void:
	_p.commencer_phase(1)
	_p.phase._suite = []
	var arche := float(Formes.reglages()["porte"]["arche_m"])
	for etape in _p.chemin.etapes.size():
		_p.phase.aller_a(etape)
		await _secondes(0.1)
		var porte: Node3D = _p.phase.porte
		porte.fige = true  # une charge peut poser une bonne réponse en route, et l'ouvrir
		var places := range(8).map(func(i: int) -> Vector3:
			return porte.to_global(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 6.5 + Vector3.UP * 0.05))
		await _essayer("plateforme %d, porte fermée" % (etape + 1), places, func(_de: Vector3, vers: Vector3) -> String:
			if Formes.a_plat(vers, _p.chemin.centre(etape)) > _p.chemin.rayon() + 0.1:
				return "hors de la plateforme"
			return "porte franchie" if porte.to_local(vers).z < -arche else "", 2)
		_verifier(_p.phase.passage == null and _p.phase.etape == etape, "plateforme %d : la porte est restée fermée" % (etape + 1))


func _sur_le_pont() -> void:
	await _entrer("pont")
	var places := []
	for part: float in [0.1, 0.5, 0.9]:
		for cote: float in [-1.0, 0.0, 1.0]:
			places.append(_passage.en(cote * (float(Formes.reglages()["pont"]["demi_largeur_m"]) - 0.5), lerpf(_passage.debut, _passage.fin, part), 0.05))
	await _essayer("pont", places, func(_de: Vector3, _vers: Vector3) -> String: return "")


# --- Ce qui arrive sur lui --------------------------------------------------------------

## Un seul obstacle, devant lui, et le sort lancé à l'image d'après. [param paie] : il doit être
## touché, et ne pas se retrouver plus loin.
func _croiser_un_seul(titre: String, sort: String, paie: bool, poser: Callable) -> void:
	_neuf()
	_poser(_passage.en(0.0, _passage.debut + 20.0, 0.05))
	_tourner(-_passage.global_basis.z)
	await _secondes(0.1)
	var depart: float = _passage.ou(_joueur.global_position).y
	poser.call(depart + DEVANT_M)
	await _pas()  # le moteur le met en place ; en jeu, il apparaît toujours bien plus loin
	var parti: bool = _combat.lancer(sort)
	var plus_loin := depart
	for image in 60:
		await _pas()
		plus_loin = maxf(plus_loin, _passage.ou(_joueur.global_position).y)
	var ici: float = _passage.ou(_joueur.global_position).y
	var touche := not _punitions.is_empty()
	_verifier(parti and touche == paie and (ici < depart + DEVANT_M if paie else ici > depart + DEVANT_M),
		"%s, %s : %s (%.1f m, au plus loin %.1f) %s" % [titre, "téléportation" if sort == TELEPORTATION else "charge", "il paie et recule" if paie else "il passe", ici - depart, plus_loin - depart, _punitions])


func _face_aux_obstacles() -> void:
	for sorte: String in ["rouge", "jaune", "saut"]:
		for sort: String in [TELEPORTATION, CHARGE]:
			await _entrer("obstacles")
			for ancien: Dictionary in _passage.obstacles.duplicate():
				_passage._retirer(ancien)
			_passage._r = _passage._r.duplicate(true)
			_passage._r["parts"] = {sorte: 1}
			_passage._avant_le_prochain = 1e9
			# La charge est une ruée, comme le dash : elle seule traverse le rouge.
			await _croiser_un_seul("obstacle « %s »" % sorte, sort, not (sorte == "rouge" and sort == CHARGE), func(devant: float) -> void:
				_passage._libre = {"rouge": 0.0, "jaune": 0.0}
				_passage._ajouter(devant)
				_passage._avant_le_prochain = 1e9)


func _face_au_balayage() -> void:
	for sort: String in [TELEPORTATION, CHARGE]:
		for dans_le_trou: bool in [false, true]:
			await _entrer("balayage")
			for ancien: Dictionary in _passage.murs:
				ancien["noeud"].queue_free()
			_passage.murs.clear()
			_passage._r = _passage._r.duplicate(true)
			_passage._r["espacement_m"] = 1e9  # pas d'autre mur que celui du test
			await _croiser_un_seul("mur qui balaie, %s" % ("en face du trou" if dans_le_trou else "à côté du trou"), sort, not dans_le_trou, func(devant: float) -> void:
				_passage._ajouter(devant)
				_passage.murs[-1]["trou"] = 0.0 if dans_le_trou else 3.5
				_passage.murs[-1]["glisse"] = 0.0
				_passage._placer(_passage.murs[-1]))
	await _pendant_que_le_trou_glisse()


## Le trou bouge : à chaque image, la téléportation passe là où l'on passe en courant, et
## nulle part ailleurs.
func _pendant_que_le_trou_glisse() -> void:
	await _entrer("balayage")
	for ancien: Dictionary in _passage.murs:
		ancien["noeud"].queue_free()
	_passage.murs.clear()
	_passage._r = _passage._r.duplicate(true)
	_passage._r["espacement_m"] = 1e9
	_passage._vitesse = 0.0  # il glisse sans avancer
	_passage._ajouter(_passage.debut + 20.0)
	var mur: Dictionary = _passage.murs[0]
	var fautes := []
	var passes := 0
	var essais := 0
	for image in 150:
		await _pas()
		for cote: float in range(-5, 6):
			var ecart := absf(cote - mur["trou"])
			if absf(ecart - _passage.demi_trou()) < 0.1:
				continue  # pile sur le bord du trou : l'un ou l'autre
			_poser(_passage.en(cote, mur["devant"] - 5.0, 0.05))
			var arrivee: Vector2 = _passage.ou(ArriveeTeleportation.chercher(_joueur, -_passage.global_basis.z, 15.0))
			var passe: bool = arrivee.y > mur["devant"]
			essais += 1
			passes += int(passe)
			if passe != (ecart < _passage.demi_trou()):
				fautes.append("côté %.0f, trou %.2f : %s" % [cote, mur["trou"], "passe" if passe else "arrêté"])
	_verifier(fautes.is_empty() and passes > 0 and passes < essais, "trou qui glisse : on ne se téléporte que par lui (%d faute(s), %d passages sur %d) %s" % [fautes.size(), passes, essais, fautes.slice(0, 4)])


# --- Les vides --------------------------------------------------------------------------

## Vrai si [param ici] est au-dessus de quelque chose qui porte.
func _porte_la(ici: Vector2) -> bool:
	if ici.y <= _passage.debut + _passage._seuil or ici.y >= _passage.fin - _passage._seuil:
		return true
	if _passage.dalles is Dictionary:
		return _passage.case_sous(ici) in _passage.chemin
	for rang in _passage.dalles.size():
		var ecart: Vector2 = (ici - _passage._milieu(_passage.chemin[rang])).abs()
		if _passage.porte(rang) and maxf(ecart.x, ecart.y) <= _passage._pas / 2.0:
			return true
	return false


func _vide_franchi(de: Vector3, vers: Vector3) -> String:
	return _vide_du_trajet([de, vers])


## Le plus long vide d'affilée sous ce trajet. Une charge se suit image par image : un
## pilier de la porte la dévie, et la ligne droite dirait autre chose que son vrai chemin.
func _vide_du_trajet(trajet: Array) -> String:
	var vide := 0.0
	var pire := 0.0
	for rang in range(1, trajet.size()):
		var a: Vector2 = _passage.ou(trajet[rang - 1])
		var b: Vector2 = _passage.ou(trajet[rang])
		var pas := maxi(ceili(a.distance_to(b) / 0.05), 1)
		for i in range(1, pas + 1):
			vide = 0.0 if _porte_la(a.lerp(b, i / float(pas))) else vide + a.distance_to(b) / pas
			pire = maxf(pire, vide)
	return "un vide de %.2f m franchi" % pire if pire > VIDE_M else ""


func _sur_les_dalles_de_memoire() -> void:
	await _entrer("memoire")
	while _passage.temps != _passage.Temps.REFAIRE:
		await _pas()
	await _secondes(0.1)
	_passage.set_physics_process(false)  # sinon une dalle prise dans le désordre se brise
	var places := [_passage.en(0.0, _passage.debut + 0.8, 0.05), _passage.en(_passage.ou(_passage.place(0)).x, _passage.debut + 0.8, 0.05)]
	for rang in _passage.chemin.size():
		places.append(_passage.place(rang) + Vector3.UP * 0.05)
	await _essayer("mémoire, dalles creuses", places, _vide_franchi)


func _sur_l_echiquier() -> void:
	await _entrer("echiquier")
	_passage.set_physics_process(false)  # les dalles ne bougent plus que par ce test
	for debut in range(0, _passage.dalles.size() - 3, 3):
		var places := [] if debut > 0 else [_passage.en(_passage.ou(_passage.place(0)).x, _passage.debut + 0.8, 0.05)]
		for rang in _passage.dalles.size():
			if rang >= debut and rang < debut + 4:
				_passage._poser(rang)
				places.append(_passage.place(rang) + Vector3.UP * 0.05)
			else:
				_passage._retirer(rang)
		await _secondes(0.1)
		await _essayer("échiquier, dalles %d à %d" % [debut + 1, debut + 4], places, _vide_franchi, 3)
	# Pas de côté : il ne revient pas sur une dalle tombée.
	var sorts: Node = _combat.sorts_talents
	_passage._poser(0)
	_passage._poser(1)
	await _secondes(0.1)
	_neuf()
	_poser(_passage.place(1) + Vector3.UP * 0.05)
	await _secondes(0.1)
	sorts._depart = _passage.place(0)
	sorts._ici = _joueur.global_position
	sorts._retour = 3.0
	_passage._retirer(0)
	await _secondes(0.1)
	_verifier(not sorts.revenir(), "Pas de côté : on ne revient pas sur une dalle tombée")
	sorts._oublier_le_retour()


# --- Les murs ---------------------------------------------------------------------------

func _devant_les_murs() -> void:
	await _entrer("mur")
	_passage.set_physics_process(false)  # l'Élémentaire ne plonge pas pendant les essais
	var places := []
	for mur: Dictionary in _passage.murs:
		for ecart: float in [-6.0, -2.0, -0.9, 0.9]:
			for cote: float in [-3.3, 0.0, 3.3]:
				places.append(_passage.en(cote, mur["devant"] + ecart, 0.05))
	var faute := func(de: Vector3, vers: Vector3) -> String:
		for mur: Dictionary in _passage.murs:
			if (mur["devant"] - _passage.ou(de).y) * (mur["devant"] - _passage.ou(vers).y) < 0.0:
				return "mur franchi"
		return ""
	await _essayer("deux murs", places, faute, 8, true)
	# Du plus haut d'un saut, contre le mur.
	var fuites := 0
	for cote: float in [-3.0, 0.0, 3.0]:
		var ici: Vector3 = _passage.en(cote, _passage.murs[0]["devant"] - 0.8, 1.55)
		_poser(ici)
		var arrivee := ArriveeTeleportation.chercher(_joueur, -_passage.global_basis.z, 15.0)
		fuites += int(faute.call(ici, arrivee) != "")
	_verifier(fuites == 0, "en plein saut non plus : %d" % fuites)


func _dans_le_labyrinthe() -> void:
	await _entrer("labyrinthe")
	await _secondes(0.1)
	var places := []
	for y in _passage._rangees:
		for x in _passage._colonnes:
			for ecart: Vector2 in [Vector2.ZERO, Vector2(1.3, 0.0), Vector2(-1.3, 0.0), Vector2(0.0, 1.3), Vector2(0.0, -1.3)]:
				var milieu: Vector2 = _passage.ou(_passage.milieu(Vector2i(x, y)))
				places.append(_passage.en(milieu.x + ecart.x, milieu.y + ecart.y, 0.05))
	await _essayer("labyrinthe", places, _cloison_franchie, 12, true)
	var fuites := 0
	for place: Vector3 in places:
		_poser(place + Vector3.UP * 1.5)
		await physics_frame
		_noter_la_charge()
		for i in range(0, DIRECTIONS, 3):
			var arrivee := ArriveeTeleportation.chercher(_joueur, _direction(i), 15.0)
			fuites += int(_cloison_franchie(place, arrivee) != "")
	_verifier(fuites == 0, "en plein saut non plus : %d" % fuites)


## La première cloison entre [param de] et [param vers] que sa charge n'ouvre pas.
func _cloison_franchie(de: Vector3, vers: Vector3) -> String:
	var a: Vector2 = _passage.ou(de)
	var b: Vector2 = _passage.ou(vers)
	var ici: Vector2i = _passage.case_sous(a)
	var pas := maxi(ceili(a.distance_to(b) / 0.05), 1)
	for i in range(1, pas + 1):
		var point := a.lerp(b, i / float(pas))
		var la: Vector2i = _passage.case_sous(point)
		if la == ici:
			continue
		if not _ouvert(ici, la, point):
			return "cloison %s-%s" % [ici, la]
		ici = la
	return ""


func _ouvert(de: Vector2i, vers: Vector2i, point: Vector2) -> bool:
	if de.x < 0 or vers.x < 0:
		var dedans := vers if de.x < 0 else de
		return dedans == _passage.entree and point.y < _passage.debut + 0.1 or dedans == _passage.sortie and point.y > _passage.fin - 0.1
	if (de - vers).length_squared() == 1:
		return _passage.lien(de, vers) in [_passage.OUVERT, _ouverte]
	# Pile sur un angle : par l'une ou l'autre des deux cases d'à côté.
	return [Vector2i(de.x, vers.y), Vector2i(vers.x, de.y)].any(func(coin: Vector2i) -> bool:
		return _passage._dedans(coin) and _ouvert(de, coin, point) and _ouvert(coin, vers, point))


# --- Porté --------------------------------------------------------------------------------

func _porte_par_l_aimant() -> void:
	await _preparer()
	_p.commencer_phase(1)
	_p.phase._suite = []
	await _secondes(0.2)
	_neuf()
	var tire: bool = _aimant().tirer_vers(_joueur.global_position + Vector3(6.0, 0.0, 0.0))
	await _pas()
	_verifier(tire and not _combat.lancer(TELEPORTATION) and not _combat.lancer(CHARGE), "tiré par l'aimant : ni téléportation ni charge")
