extends "res://scripts/test_tireurs_de_vague.gd"
## =============================================================================
## test_elephant_de_vague.gd — L'éléphant des vagues 5 et 9 (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant_de_vague.gd
## Il cherche le héros partout dehors, charge à travers la foule, et laisse le château
## tranquille. Code de sortie 1 si un test échoue.

const Apparition := preload("res://scripts/apparition.gd")
const ELEPHANT := "elephant_guerre"


class Oreille extends Logger:
	var erreurs := 0

	func _log_error(_fonction: String, _fichier: String, _ligne: int, _code: String, _raison: String,
			_editeur: bool, _genre: int, _traces: Array[ScriptBacktrace]) -> void:
		erreurs += 1


func _tester() -> void:
	_les_vagues()
	await _sa_vie()
	await _ses_chemins()
	await _il_cherche_le_heros()
	await _le_heros_dans_la_cour()
	await _il_charge_dans_la_foule()
	await _un_corps_eteint()
	await _un_archer_descendu()


func _l_elephant(foule: Array) -> Node3D:
	return foule.filter(func(e: Node3D) -> bool: return e.id_pnj == ELEPHANT)[0]


func _les_vagues() -> void:
	print("\n-- Dans quelles vagues --")
	var combien := range(1, 10).map(func(n: int) -> int:
		return Assaut.composition(n, 5).reduce(func(somme: int, g: Dictionary) -> int: return somme + int(g["ennemis"].get(ELEPHANT, 0)), 0))
	_verifier(combien == [0, 0, 0, 0, 1, 0, 0, 0, 1], "un à la 5 et un à la 9 %s" % [combien])
	var fiche := Catalogue.obtenir_pnj(ELEPHANT)
	_verifier(fiche["niveaux_donnes"] == 0 and fiche["experience_donnee"] == Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"],
		"il donne l'expérience d'un squelette, aucun niveau entier")


func _sa_vie() -> void:
	print("\n-- Sa vie --")
	var vies := []
	for cas in [[5, 7], [9, 12]]:
		_heros.definir_niveau(cas[1])
		var foule := await _poser({ELEPHANT: 1, "brute": 1}, 30.0, false, cas[0])
		var elephant := _l_elephant(foule)
		var brute: Node3D = foule.filter(func(e: Node3D) -> bool: return e != elephant)[0]
		vies.append(elephant.pv_max)
		_verifier(elephant.pv_max >= brute.pv_max * 0.8 and elephant.pv_max <= brute.pv_max * 1.35,
			"vague %d, niveau %d : %d, pour %d à une Brute" % [cas[0], cas[1], elephant.pv_max, brute.pv_max])
	_verifier(vies[1] > vies[0] * 1.5, "elle suit le héros")


# Sa carte des chemins, à part : calculée en tâche de fond, en temps réel.
func _ses_chemins() -> void:
	var elephant := _l_elephant(await _poser({ELEPHANT: 1}, 30.0))
	for i in 3000:
		await _tenir(1)
		if elephant._navigation.est_prete():
			break
		OS.delay_msec(10)
	_verifier(elephant._navigation.est_prete(), "sa carte des chemins est prête")


func _il_cherche_le_heros() -> void:
	print("\n-- Le héros loin dehors --")
	var foule := await _poser({ELEPHANT: 1, "squelette_guerrier": 1}, 45.0)
	var elephant := _l_elephant(foule)
	var guerrier: Node3D = foule.filter(func(e: Node3D) -> bool: return e != elephant)[0]
	for ennemi in foule:  # si loin de la plaine, le sol monte
		ennemi.global_position = _vagues._au_sol(ennemi.global_position * Vector3(1, 0, 1)) + Vector3.UP * 0.1
		ennemi.marche.oublier()  # sans la rancune d'un coup reçu, que lui donne _poser()
	var avant := _distance(elephant)
	await _tenir(360)
	_verifier(elephant.marche.en_poursuite() and _distance(elephant) < avant - 12.0,
		"l'éléphant vient de %.0f m à %.0f m en 6 s" % [avant, _distance(elephant)])
	_verifier(not guerrier.marche.en_poursuite(), "un squelette ordinaire, à la même distance, suit sa route")


# Le château n'est pas soigné entre deux images : la moindre perte se verrait.
func _le_heros_dans_la_cour() -> void:
	print("\n-- Le héros dans la cour --")
	var porte: Array = Assaut.reglages()["porte"][0]
	var seuil: Vector3 = _vagues._au_sol(Vector3(porte[0], 0.0, porte[1]))
	var elephant := _l_elephant(await _poser({ELEPHANT: 1}, 14.0))
	elephant.global_position = _vagues._au_sol(Vector3(10.0, 0.0, 20.0)) + Vector3.UP * 0.05
	elephant.marche.reprendre_au_plus_pres()
	_place = _vagues._au_sol(Vector3(90.0, 0.0, 4.0)) + Vector3.UP * 0.1
	_joueur.assaut.vie = 1.0
	var entre := false
	var saut := 0.0
	for i in 2400:
		_corps.global_position = _place
		_corps.velocity = Vector3.ZERO
		_heros.definir_pv(_heros.obtenir_pv_max())
		var avant := elephant.global_position
		await physics_frame
		saut = maxf(saut, elephant.global_position.distance_to(avant))
		entre = entre or Assaut.dans_la_cour(elephant.global_position)
	var ecart := (elephant.global_position - seuil) * Vector3(1, 0, 1)
	_verifier(not entre and ecart.length() >= 9.0 and ecart.length() <= 25.0, "il attend dehors, à %.0f m de la porte" % ecart.length())
	_verifier(is_equal_approx(_joueur.assaut.vie, 1.0) and _vagues.dedans() == 0, "le château ne perd rien")
	_verifier(saut < 1.0, "il n'est jamais déplacé d'un coup (%.2f m au plus par image)" % saut)
	_place = seuil + Vector3(-8.0, 0.1, 6.0)
	await _tenir(30)
	_verifier(elephant.marche.en_poursuite(), "le héros ressort : il le reprend en chasse")


func _il_charge_dans_la_foule() -> void:
	print("\n-- Attirer sa charge dans la foule --")
	var foule := await _poser({ELEPHANT: 1, "squelette_guerrier": 8}, 6.0)
	var elephant := _l_elephant(foule)
	elephant.global_position = PLAINE + Vector3(18.0, 0.0, 0.0)
	var fins := []
	elephant.charge_finie.connect(func(resultat: String, _contre: Node) -> void: fins.append(resultat))
	var sonnes := {}
	for i in 1200:
		await _tenir(1)
		if elephant.charge == elephant.Charge.COURSE:
			for ennemi in foule:
				if ennemi != elephant and ennemi.etat == ennemi.Etat.TOUCHE:
					sonnes[ennemi] = true
		if not fins.is_empty():
			break
	_verifier(not fins.is_empty() and sonnes.size() >= 2, "sa charge finit sur « %s » et étourdit %d squelettes sur 8" % [fins[0] if not fins.is_empty() else "rien", sonnes.size()])


# Le dragon vert, avant son combat : dans le groupe des ennemis, mais hors de la physique.
func _un_corps_eteint() -> void:
	print("\n-- Un ennemi éteint contre lui --")
	var foule := await _poser({ELEPHANT: 1, "squelette_guerrier": 1}, 20.0)
	var elephant := _l_elephant(foule)
	var eteint: Node3D = foule.filter(func(e: Node3D) -> bool: return e != elephant)[0]
	eteint.process_mode = Node.PROCESS_MODE_DISABLED
	var oreille := Oreille.new()
	OS.add_logger(oreille)
	for i in 30:
		eteint.global_position = elephant.global_position + Vector3(0.3, 0.0, 0.0)
		await _tenir(1)
	OS.remove_logger(oreille)
	_verifier(oreille.erreurs == 0, "il ne cherche pas à l'écarter (%d erreurs)" % oreille.erreurs)
	eteint.process_mode = Node.PROCESS_MODE_INHERIT


# Ses archers arrivent avec la PR de l'éléphant : ici, un arbalétrier créé à la main.
func _un_archer_descendu() -> void:
	print("\n-- Un archer descendu de son éléphant mort --")
	var foule := await _poser({ELEPHANT: 1, "squelette_arbaletrier": 1}, 20.0)
	var elephant := _l_elephant(foule)
	var autre: Node3D = _tireurs(foule)[0]
	var archer := Apparition.creer("squelette_arbaletrier")
	archer.position = elephant.global_position + Vector3.UP * 0.1
	archer.set_meta("poste_bulle", true)
	_vagues.add_child(archer)
	await _tuer(elephant)
	_vagues.adopter(archer, elephant)
	_verifier(archer.has_node("TirDeVague") and archer.approche > 0.0
		and archer.experience_donnee == roundi(50.0 * Assaut.part_de_recompense(9)), "il vise et rapporte comme les autres tireurs de la vague")
	await _tenir(30)
	var ecrits: Array = _joueur.assaut.foule.get("vivants", []).filter(func(v: Array) -> bool: return v[0] == "squelette_arbaletrier")
	_verifier(ecrits.size() == 2, "une partie quittée le garde (%d arbalétriers écrits)" % ecrits.size())
	await _tuer(autre)
	await _tenir(60)
	_verifier(_vagues.numero == 9 and _vagues.restants() == 1, "la vague l'attend")
	await _tuer(archer)
	await _tenir(60)
	_verifier(_vagues.numero != 9, "lui mort, elle finit")


# Un gros coup ne suffit pas toujours (assauts.json, « os_ensorceles »).
func _tuer(ennemi: Node3D) -> void:
	for i in 10:
		if not ennemi.est_vivant():
			return
		ennemi.subir_degats(99999999)
		await _tenir(1)
