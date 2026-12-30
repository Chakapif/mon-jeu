extends SceneTree
## =============================================================================
## test_ennemis_agressifs.gd — Bond, tour, second coup, esquive, pas de côté
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_agressifs.gd
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.
## Durée des combats et temps sans rien faire : outils/mesurer_combats.gd.

const BancCombat := preload("res://scripts/banc_combat.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const RouteEnnemi := preload("res://scripts/route_ennemi.gd")
const NOM := "ConduiteVive"

var _echecs := 0
var _banc := BancCombat.new()
var _journal: Node
var _regles: Dictionary


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Ennemis agressifs ===")
	root.add_child(_banc)
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	var demandees := OS.get_cmdline_user_args()
	if demandees.is_empty():
		await _ailleurs()
	await _banc.ouvrir("essai")
	_regles = Catalogue.reglages_combats()["ennemis"]
	for partie: Array in [["bond", _bond], ["limite", _limite], ["places", _places], ["marches", _marches], ["tour", _tour], ["suite", _enchainement],
			["esquive", _esquive], ["tireur", _tireur]]:
		if demandees.is_empty() or partie[0] in demandees:
			await partie[1].call()
	await process_frame
	var lignes := FileAccess.get_file_as_string(_journal._chemin_fichier)
	if demandees.is_empty():
		for voulue in ["bond de .+ : annoncé", "bond de .+ : touché", "bond de .+ : paré", "bond de .+ : esquivé",
				"second coup de .+ : à venir", "esquive de .+ : recule de 2\\.5 m"]:
			_verifier(RegEx.create_from_string("\\[combat\\] .*" + voulue).search(lignes) != null, "au journal : « %s »" % voulue)
	DirAccess.remove_absolute(_journal._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _attendre(condition: Callable, limite: float) -> bool:
	for i in roundi(limite * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


func _pv() -> int:
	return _banc.donnees.personnage.obtenir_pv()


## Un seul comportement à la fois : les autres ne viennent pas brouiller la mesure.
func _seulement(quoi: String) -> void:
	_regles["enchainement"]["chance"] = 1.0 if quoi == "enchainement" else 0.0
	_regles["esquive"]["chance"] = 1.0 if quoi == "esquive" else 0.0


func _venir(loin: float, id := "squelette_guerrier") -> Node3D:
	var e := _banc.poser(Vector3(0.0, 0.0, loin), id, true)
	e._changer_etat(e.Etat.POURSUITE)
	var conduite := e.get_node(NOM)
	conduite._attente_bond = INF
	conduite._attente_esquive = INF
	return e


func _ailleurs() -> void:
	print("-- Carte de jeu, puis une carte qui hérite de la carte d'essai : rien ne change --")
	for carte: String in ["jeu", "essai"]:
		if carte == "essai":
			CarteHeritiere.preparer()
		await _banc.ouvrir(carte)
		await _banc.vider()
		var e := _banc.poser(Vector3(0.0, 0.0, 5.0), "squelette_guerrier", true)
		_verifier(e.get_node_or_null(NOM) == null and not e.lecteur.has_animation("ennemi/1H_Melee_Attack_Jump_Chop"),
			"sa conduite d'origine")
	CarteHeritiere.ranger()


func _bond() -> void:
	print("-- Le bond --")
	_seulement("bond")
	var fiche: Dictionary = _regles["bond"]
	for cas: String in ["reste", "sort", "pare", "etourdi"]:
		await _banc.vider()
		if cas == "pare":
			_banc.donnees.inventaire.ajouter("ecu")
			_banc.donnees.equiper(Catalogue.obtenir_objet("ecu")["emplacement"], "ecu")
		var e := _venir(5.0)
		var conduite: Node = e.get_node(NOM)
		conduite._attente_bond = 0.0
		var pv := _pv()
		if not await _attendre(func() -> bool: return conduite.annonce > 0.0, 2.0):
			_verifier(false, "%s : aucun bond" % cas)
			continue
		var debut: float = _banc.temps
		_verifier(conduite.touche(_banc.joueur.global_position) and conduite.is_in_group(CoupAnnonce.GROUPE)
			and e.get_node_or_null("Cercle") != null, "%s : un cercle sous les pieds du héros" % cas)
		match cas:
			"sort":
				await _banc.secondes(0.3)
				_banc.combat.lancer("dash")
			"pare":
				await _banc.secondes(0.4)
				_banc.combat.lancer("blocage")
			"etourdi":
				await _banc.secondes(0.2)
				e.etourdir(1.0)
		await _attendre(func() -> bool: return conduite.annonce <= 0.0, 2.0)
		var duree: float = _banc.temps - debut
		match cas:
			"reste":
				_verifier(absf(duree - float(fiche["annonce_s"])) < 0.05, "%.2f s pour réagir" % duree)
				_verifier(pv - _pv() == e._degats_du_coup(), "sans bouger : les dégâts d'un coup ordinaire (%d)" % (pv - _pv()))
				_verifier(_banc.loin(e) < e.portee_attaque and _banc.loin(e) > 0.4, "il retombe au contact (%.2f m)" % _banc.loin(e))
			"etourdi":
				_verifier(duree < 0.5 and _pv() == pv, "étourdi accroupi : le bond est arrêté")
			_:
				_verifier(_pv() == pv, "%s : rien perdu" % ("un dash hors du cercle" if cas == "sort" else "bouclier levé"))
		_verifier(not conduite.is_in_group(CoupAnnonce.GROUPE), "le cercle est rendu")


func _limite() -> void:
	print("-- Jamais plus de deux à la fois --")
	await _banc.vider()
	for i in 5:
		var e := _venir(5.0)
		e.global_position = BancCombat.SOL + Vector3(0.0, 0.05, 5.0).rotated(Vector3.UP, (i - 2) * 0.5)
		e.get_node(NOM)._attente_bond = 0.0
	var plus := 0
	for i in 180:
		await physics_frame
		plus = maxi(plus, get_node_count_in_group(CoupAnnonce.GROUPE))
	_verifier(plus == 2, "%d cercles au plus, pour cinq squelettes" % plus)


# La place où il retombe, celle qu'on lui a demandée, et un bond que le jeu fige.
func _places() -> void:
	print("-- Chacun sa place --")
	_seulement("bond")
	await _banc.vider()
	var plante := _banc.poser(Vector3(0.0, 0.0, 0.9), "squelette_guerrier", false)
	plante.set_physics_process(false)
	var e := _venir(5.0)
	var conduite: Node = e.get_node(NOM)
	conduite._attente_bond = 0.0
	_verifier(await _attendre(func() -> bool: return conduite.annonce > 0.0, 2.0), "la place devant le héros est prise : il bondit quand même")
	await _attendre(func() -> bool: return conduite.annonce <= 0.0, 2.0)
	var entre_eux := e.global_position.distance_to(plante.global_position)
	_verifier(entre_eux > 0.5 and _banc.loin(e) < e.portee_attaque, "à côté de l'autre (%.2f m), pas dessus" % entre_eux)

	await _banc.vider()
	e = _venir(5.0)
	conduite = e.get_node(NOM)
	conduite._attente_bond = 0.0
	e.route.demander_place(RouteEnnemi.Place.A_DISTANCE, 5.0)
	await _banc.secondes(2.0)
	_verifier(absf(_banc.loin(e) - 5.0) < 0.6 and conduite.annonce <= 0.0, "on lui demande de rester à 5 m : il y reste (%.1f m)" % _banc.loin(e))

	await _banc.vider()
	e = _venir(5.0)
	conduite = e.get_node(NOM)
	conduite._attente_bond = 0.0
	await _attendre(func() -> bool: return conduite.annonce > 0.0, 2.0)
	e.set_physics_process(false)
	await _banc.images(3)
	_verifier(get_node_count_in_group(CoupAnnonce.GROUPE) == 0, "figé en plein bond, il rend sa place aux autres")


# Un bond est à plat : il remonte une pente, pas une marche ni un muret (l'estrade du donjon :
# test_ennemis_dans_les_tours). L'ennemi ne marche pas : seul un bond l'approcherait.
func _marches() -> void:
	print("-- Une pente, une marche, un muret --")
	_seulement("bond")
	var pente := atan(0.8 / 5.0)
	for cas: Array in [
			["en haut d'une pente", Vector3(4.0, 0.2, 14.0), Vector3(0.0, 0.4, 2.5) - Vector3.UP.rotated(Vector3.RIGHT, pente) * 0.1, pente, 0.8, true],
			["sur une marche de 0,9 m", Vector3(3.0, 0.9, 3.0), Vector3(0.0, 0.45, 0.0), 0.0, 0.9, false],
			["derrière un muret", Vector3(6.0, 0.6, 0.3), Vector3(0.0, 0.3, 2.5), 0.0, 0.0, false]]:
		await _banc.vider()
		var bloc := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = cas[1]
		bloc.add_child(forme)
		bloc.transform = Transform3D(Basis(Vector3.RIGHT, cas[3]), BancCombat.SOL + cas[2])
		_banc.add_child(bloc)
		var place := _banc.joueur.global_position
		_banc.joueur.global_position = BancCombat.SOL + Vector3.UP * (float(cas[4]) + 0.05)
		await _banc.secondes(0.3)
		_verifier(absf(_banc.joueur.global_position.y - BancCombat.SOL.y - float(cas[4])) < 0.15, "le héros est %s" % cas[0])
		var e := _venir(5.0)
		e.vitesse = 0.001
		await _banc.secondes(0.2)
		var conduite: Node = e.get_node(NOM)
		conduite._attente_bond = 0.0
		var bondit := await _attendre(func() -> bool: return conduite.annonce > 0.0, 2.0)
		_verifier(bondit == cas[5], "%s : il %s" % [cas[0], "bondit" if bondit else "ne bondit pas"])
		if bondit:
			await _attendre(func() -> bool: return conduite.annonce <= 0.0, 2.0)
			_verifier(_banc.loin(e) < e.portee_attaque, "et il retombe au contact (%.2f m)" % _banc.loin(e))
		bloc.free()
		_banc.joueur.global_position = place


func _tour() -> void:
	print("-- Entre deux coups --")
	_seulement("tour")
	await _banc.vider()
	var e := _venir(1.4)
	_banc.ciblage.choisir(e)
	var chemin := 0.0
	var pire := 0.0
	var trop_loin := 0
	var avant := e.global_position
	for i in 900:
		await physics_frame
		chemin += (e.global_position - avant).length()
		avant = e.global_position
		var vers := (e.global_position - _banc.joueur.global_position) * Vector3(1, 0, 1)
		pire = maxf(pire, rad_to_deg(_banc.joueur.devant().angle_to(vers.normalized())))
		trop_loin += int(vers.length() > e.portee_attaque)
	_verifier(chemin > 4.0, "il se déplace au contact : %.1f m en 15 s" % chemin)
	_verifier(pire < float(_regles["tour"]["angle_vise_degres"]) + 15.0, "visé, il reste devant le héros (%.0f degrés au pire)" % pire)
	_verifier(trop_loin < 90, "sans sortir de sa portée (%d images)" % trop_loin)


func _enchainement() -> void:
	print("-- Le second coup --")
	_seulement("enchainement")
	await _banc.vider()
	var e := _venir(1.4)
	var coups: Array = []
	e.coup_donne.connect(func() -> void: coups.append(_banc.temps))
	await _banc.secondes(12.0)
	_verifier(coups.size() >= 5, "%d coups en 12 s" % coups.size())
	if coups.size() < 5:
		return
	var ecarts := []
	for i in coups.size() - 1:
		ecarts.append(snappedf(coups[i + 1] - coups[i], 0.01))
	var court: float = ecarts.min()
	_verifier(court >= e.delai_impact and court < 1.0, "le second part vite, mais se voit venir : %s" % [ecarts])
	_verifier(ecarts.max() > e.cadence_attaque + 0.5, "puis il souffle : le moment de frapper")
	var rythme: float = (coups[-1] - coups[0]) / (coups.size() - 1)
	_verifier(absf(rythme / e.cadence_attaque - 1.0) < 0.2, "en moyenne, un coup toutes les %.2f s, comme avant (%.1f)" % [rythme, e.cadence_attaque])


func _esquive() -> void:
	print("-- L'esquive --")
	_seulement("esquive")
	for cas: String in ["simple", "gros"]:
		await _banc.vider()
		var e := _venir(1.8)
		e.degats = 0
		await _banc.images(3)
		e._recharge = 5.0
		e.get_node(NOM)._attente_esquive = 0.0
		var pv: int = e.personnage.obtenir_pv()
		var ici := e.global_position
		_banc.choisir(e, cas == "simple")
		if cas == "gros":
			_banc.combat.lancer("coup_puissant")
		var recul := 0.0
		for i in 30 if cas == "simple" else 57:
			await physics_frame
			recul = maxf(recul, e.global_position.distance_to(ici))
		if cas == "simple":
			_verifier(recul > 2.2 and e.personnage.obtenir_pv() == pv, "un coup simple peut manquer : il recule de %.1f m" % recul)
		else:
			_verifier(e.personnage.obtenir_pv() < pv, "un gros coup ne s'esquive pas")


func _tireur() -> void:
	print("-- Un tireur --")
	await _banc.vider()
	var e := _venir(10.0, "squelette_arbaletrier")
	e.get_node(NOM)._attente_pas = 0.5
	var bord := 0.0
	for i in 480:
		await physics_frame
		bord = maxf(bord, absf(e.global_position.x))
	_verifier(bord > 0.8, "il fait un pas de côté entre deux tirs (%.1f m)" % bord)
	_verifier(_banc.loin(e) > 6.0, "sans s'approcher")
