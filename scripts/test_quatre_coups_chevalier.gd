extends "res://scripts/test_quatre_coups.gd"
## =============================================================================
## test_quatre_coups_chevalier.gd — Coup brutal, Lancer de hache et la carte « Soin »
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_chevalier.gd
## Ce que ces deux touches font de plus allumées, et la vie qu'elles rendent. La règle
## commune est dans test_quatre_coups.gd.

const QuatreCoups := preload("res://scripts/quatre_coups.gd")
const TOUR := "combat/2H_Melee_Attack_Spin"

var _portes := []  # un coup : [identifiant de l'ennemi, dégâts], dans l'ordre


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_donnees.coup_donne.connect(func(cible: Node3D, _sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
		_portes.append([cible.get_instance_id(), pris]))
	await _tout_autour()
	await _dix_rebonds()
	await _sans_personne_ou_aller()
	await _la_carte_de_soin()
	await _quinze_pour_cent()
	await _toutes_les_touches_de_la_cuirasse()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# --- Coup brutal ----------------------------------------------------------------------

func _tout_autour() -> void:
	print("\n-- Coup brutal : devant lui, puis tout autour --")
	for cas: Array in [["dague_rouillee", 3.6], ["dague", 3.6], ["epee", 6.0], ["hache", 9.6]]:
		var vus := []
		for allumee in [false, true]:
			await _se_preparer(cas[0])
			for i in 8:  # le premier devant lui, le cinquième dans son dos
				await _poser(Vector3(0.0, 0.0, 5.0).rotated(Vector3.UP, i * TAU / 8.0), 900000)
			await _poser(Vector3(0.0, 0.0, 7.2).rotated(Vector3.UP, TAU / 16.0), 900000)
			if allumee:
				_quatre.allumer()
			_combat.lancer("coup_brutal")
			var geste := String(_joueur.get_node("AnimationPlayer").current_animation)
			var attente := _reste("coup_brutal")
			await _temps(1.2)
			vus.append({"touches": range(9).filter(func(i: int) -> bool: return _perdu(_ennemis[i]) > 0), "perdu": _perdu(_ennemis[0]), "tour": geste == TOUR, "attente": snappedf(attente, 0.1)})
		_verifier(vus[0]["touches"] == [0, 1, 7] and not vus[0]["tour"] and is_equal_approx(vus[0]["attente"], cas[1]), "%s, éteint : ceux de devant, puis %.1f s %s" % [cas[0], cas[1], vus[0]])
		_verifier(vus[1]["touches"] == range(8) and vus[1]["tour"] and absi(vus[1]["perdu"] - 2 * vus[0]["perdu"]) <= 1, "%s, allumé : les huit autour à 5 m, pas celui à 7 m, deux fois plus fort, et il tourne sur lui-même %s" % [cas[0], vus[1]])
	var modele: AnimationPlayer = _joueur.get_node("ArbreAnimation")._lecteur
	_verifier(modele.has_animation("vie/2H_Melee_Attack_Spin"), "ce geste est aussi chargé sur le modèle qu'on voit")
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite("coup_brutal"))
	_verifier("tout autour" in bulle and "5,5 m" in bulle, "au survol : « %s »" % bulle)


# --- Lancer de hache ------------------------------------------------------------------

# Des ennemis serrés, toujours aux mêmes places, à [param loin] mètres devant lui.
func _foule(nombre: int, rayon: float, loin: float, pv := 900000) -> void:
	for i in nombre:
		var place := Vector3(0.0, 0.0, rayon * sqrt((i + 0.5) / nombre)).rotated(Vector3.UP, i * 2.4)
		await _poser(place + Vector3(0.0, 0.0, loin), pv)
	await _temps(0.1)


# Lance la hache et la suit jusqu'à son retour. [param en_route] : appelée à chaque image.
func _jeter(allumee: bool, en_route := Callable()) -> Dictionary:
	_portes.clear()
	if allumee:
		_quatre.allumer()
	_combat.lancer("lancer_hache")
	var hache: Node3D = null
	for i in 60:
		hache = get_first_node_in_group("projectiles_joueur")
		if hache != null:
			break
		await physics_frame
	var jet := {"rebonds": 0, "duree": 0.0, "revenue": false}
	while is_instance_valid(hache) and jet["duree"] < 12.0:
		var faits = hache.get("_rebonds")
		jet["rebonds"] = faits if faits != null else 0
		if en_route.is_valid():
			en_route.call()
		await physics_frame
		jet["duree"] += 1.0 / 60.0
	jet["revenue"] = not is_instance_valid(hache)
	jet["ordre"] = _portes.map(func(coup: Array) -> int: return coup[0])
	jet["degats"] = _portes.reduce(func(somme: int, coup: Array) -> int: return somme + coup[1], 0)
	jet["coups"] = _ennemis.map(func(e: Node3D) -> int: return jet["ordre"].count(e.get_instance_id()) if is_instance_valid(e) else 0)
	return jet


func _dix_rebonds() -> void:
	print("\n-- Lancer de hache : dix rebonds, puis elle revient --")
	for foule: Array in [[20, 4.0, 6.0], [60, 5.5, 7.0]]:
		var jets := []
		for allumee in [false, true]:
			await _se_preparer()
			await _foule(foule[0], foule[1], foule[2])
			jets.append(await _jeter(allumee))
		var eteinte: Dictionary = jets[0]
		var allumee: Dictionary = jets[1]
		_verifier(eteinte["rebonds"] == 0 and eteinte["coups"].max() == 2 and eteinte["revenue"], "%d ennemis, éteinte : tout droit et retour, %d coups, %d dégâts en %.1f s" % [foule[0], eteinte["ordre"].size(), eteinte["degats"], eteinte["duree"]])
		_verifier(allumee["rebonds"] == 10 and allumee["revenue"], "allumée : %d rebonds, puis elle revient (%.1f s)" % [allumee["rebonds"], allumee["duree"]])
		_verifier(allumee["coups"].max() == 3, "trois fois au plus sur le même ennemi %s" % [allumee["coups"]])
		_verifier(allumee["degats"] > 2 * eteinte["degats"], "elle fait plus que doubler : %d coups, %d dégâts" % [allumee["ordre"].size(), allumee["degats"]])

	await _se_preparer()
	for ecart: float in [4.0, 6.0, 8.0]:
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
	var ids := _ennemis.map(func(e: Node3D) -> int: return e.get_instance_id())
	var jet := await _jeter(true)
	_verifier(jet["ordre"].slice(0, 3) == ids and jet["coups"] == [3, 3, 3], "elle traverse celui qui est entre deux rebonds %s" % [jet["coups"]])
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite("lancer_hache"))
	_verifier("rebondit 10 fois" in bulle and "3 fois au plus chacun" in bulle, "au survol : « %s »" % bulle)


func _sans_personne_ou_aller() -> void:
	print("\n-- Lancer de hache allumé : seul, loin, à l'abri, mort ou en fuite --")
	for ecart: float in [5.0, 8.5]:
		await _se_preparer()
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
		var seul := await _jeter(true)
		_verifier(seul["coups"] == [2] and seul["revenue"], "un seul ennemi, à %.1f m : aller et retour %s" % [ecart, seul["coups"]])
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 3.5), 900000)
	await _poser(Vector3(0.0, 0.0, 13.0), 900000)
	var loin := await _jeter(true)
	_verifier(loin["coups"].min() >= 1, "deux ennemis trop loin l'un de l'autre : elle continue tout droit et touche les deux %s" % [loin["coups"]])

	await _se_preparer()
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(0.5, 8.0, 8.0)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(2.2, 2.0, 5.0)
	await _poser(Vector3(0.0, 0.0, 5.0), 900000)
	await _poser(Vector3(5.0, 0.0, 5.0), 900000)
	var abri := await _jeter(true)
	_verifier(abri["coups"][0] >= 1 and abri["coups"][1] == 0 and abri["revenue"], "elle ne rebondit pas à travers un mur %s" % [abri["coups"]])
	mur.free()

	await _se_preparer()
	await _foule(20, 4.0, 6.0, 1)
	var morts := await _jeter(true)
	_verifier(morts["ordre"].size() >= 15 and morts["coups"].max() == 1 and morts["revenue"], "ils meurent en route : %d tués, et elle revient" % morts["ordre"].size())

	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 4.0), 900000)
	var fuyard := await _poser(Vector3(0.0, 0.0, 10.0), 900000)
	var fuite := await _jeter(true, func() -> void:
		if get_nodes_in_group("projectiles_joueur").any(func(hache: Node) -> bool: return hache.get("_rebonds") == 1):
			fuyard.global_position += Vector3(0.0, 0.0, 1.0))
	_verifier(fuite["revenue"] and fuite["duree"] < 6.0, "il fuit plus vite qu'elle : elle renonce et revient (%.1f s)" % fuite["duree"])


# --- La carte « Soin » ----------------------------------------------------------------

func _la_carte_de_soin() -> void:
	print("\n-- La carte « Soin » : à qui elle est proposée --")
	var cartes: Ameliorations = _donnees.ameliorations
	var proposee := func() -> bool: return cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "soin_allume")
	var fautes := []
	for cas: Array in [["epee", "cape_elfe", true], ["hache", "robe_magicien", true], ["dague", "", true], ["dague_rouillee", "", true], ["epee", "cuirasse", true],
			["arc", "cuirasse", true], ["arbalete", "cuirasse", true], ["baton", "cuirasse", true], ["arc", "cape_elfe", false], ["baton", "robe_magicien", false], ["arc", "", false]]:
		_s_equiper({"arme": cas[0], "torse": cas[1]})
		if proposee.call() != cas[2]:
			fautes.append(cas)
	_verifier(fautes.is_empty(), "épée, hache ou dague en main, ou cuirasse sur le dos, jamais sinon %s" % [fautes])
	_s_equiper({"arme": "epee", "torse": "cape_elfe"})
	Catalogue.forcer_systeme("quatre_coups", false)
	var sans: bool = proposee.call()
	Catalogue.forcer_systeme("quatre_coups", true)
	cartes.offrir_choix()
	cartes._en_attente[0]["tirage"] = ["soin_allume:epique", "vie:commun", "vitesse:commun"]
	var avant := cartes.tirage_en_cours(3).map(func(a: Dictionary) -> String: return a["id"])
	_s_equiper({"arme": "arc"})
	var apres := cartes.tirage_en_cours(3).map(func(a: Dictionary) -> String: return a["id"])
	cartes.oublier_les_choix()
	_verifier(not sans and "soin_allume" in avant and apres.size() == 3 and not "soin_allume" in apres, "jamais sans les quatre coups, et le choix en attente s'adapte si l'arc remplace l'épée %s" % [apres])
	_s_equiper({"arme": "epee"})
	_verifier(cartes.donner("soin_allume", "epique") and not proposee.call(), "une seule fois")
	var textes := ["soin_allume", "soif_de_sang"].map(func(id: String) -> String: return Ameliorations.texte_effet(Catalogue.obtenir_amelioration(id)))
	_verifier(textes.all(func(texte: String) -> bool: return "15 % au plus" in texte) and "1 % de vie par ennemi" in textes[0], "la limite est écrite sur les deux cartes %s" % [textes])
	cartes.reinitialiser()


# Ces cartes, cet équipement, [param nombre] ennemis tout autour de lui, et la moitié de sa vie.
func _blesse(cartes: Array, arme: String, tenue: String, nombre: int, pv := 900000) -> void:
	await _se_preparer(arme, tenue)
	_donnees.ameliorations.reinitialiser()
	for carte: String in cartes:
		_donnees.ameliorations.donner(carte.get_slice(":", 0), carte.get_slice(":", 1))
	for i in nombre:
		await _poser(Vector3(0.0, 0.0, 1.0 + 3.8 * sqrt(i / 25.0)).rotated(Vector3.UP, i * 2.4), pv)
	_donnees.personnage.definir_pv(_donnees.personnage.obtenir_pv_max() / 2)
	await physics_frame


# La vie que rend ce sort, en pour cent.
func _rendu(id: String, allumee: bool, attente := 1.2) -> float:
	var vie: Personnage = _donnees.personnage
	var avant := vie.obtenir_pv()
	if allumee:
		_quatre.allumer()
	_combat.lancer(id)
	await _temps(attente)
	return snappedf((vie.obtenir_pv() - avant) * 100.0 / vie.obtenir_pv_max(), 0.1)


func _quinze_pour_cent() -> void:
	print("\n-- Coup brutal allumé : 1 % de vie par ennemi touché, 15 % au plus --")
	const SOIN := "soin_allume:epique"
	const SOIF := "soif_de_sang:legendaire"
	await _au_niveau(Catalogue.niveau_max())  # tous ces morts ne le font plus monter
	for cas: Array in [
			[[SOIN], "cuirasse", 7, 900000, true, 7.0, "sept touchés"],
			[[SOIN], "robe_magicien", 7, 900000, true, 7.0, "avec une robe aussi"],
			[[SOIN], "cuirasse", 7, 900000, false, 0.0, "éteint, rien"],
			[[], "cuirasse", 7, 900000, true, 0.0, "sans la carte, rien"],
			[[SOIN], "cuirasse", 25, 900000, true, 15.0, "vingt-cinq touchés"],
			[[SOIF], "cuirasse", 25, 1, true, 15.0, "« Soif de sang » seule, allumé, vingt-cinq morts"],
			[[SOIN, SOIF], "cuirasse", 25, 1, true, 15.0, "les deux cartes, vingt-cinq morts"],
			[[SOIN, SOIF], "cuirasse", 3, 1, true, 8.4, "les deux cartes, trois morts"]]:
		await _blesse(cas[0], "epee", cas[1], cas[2], cas[3])
		var rendu := await _rendu("coup_brutal", cas[4])
		_verifier(absf(rendu - cas[5]) < 0.15, "%s : %.1f %% (%.1f)" % [cas[6], cas[5], rendu])
	await _blesse([SOIN, SOIF], "epee", "cuirasse", 25, 1)
	var eteint := await _rendu("coup_brutal", false)
	var morts := _ennemis.filter(func(e: Node) -> bool: return not is_instance_valid(e) or not e.est_vivant()).size()
	_verifier(morts > 10 and absf(eteint - 1.8 * morts) < 0.3, "éteint, « Soif de sang » n'a pas de limite, comme avant : %d morts, %.1f %%" % [morts, eteint])
	await _blesse([SOIN, SOIF], "epee", "cuirasse", 1, 1)
	var simple := await _rendu("coup_simple", false)
	_verifier(absf(simple - 1.8) < 0.15, "un coup simple qui tue : « Soif de sang » comme avant (%.1f)" % simple)


func _toutes_les_touches_de_la_cuirasse() -> void:
	print("\n-- Avec la cuirasse, toute touche allumée soigne --")
	const SOIN := ["soin_allume:epique"]
	for cas: Array in [["arc", "cuirasse", "lancer_hache", 4.0], ["arc", "cuirasse", "fleche_explosive", 4.0], ["baton", "cuirasse", "baiser_dragon", 4.0],
			["epee", "cape_elfe", "pique", 0.0], ["arc", "cape_elfe", "fleche_explosive", 0.0]]:
		await _blesse(SOIN, cas[0], cas[1], 0)
		for x: float in [-0.9, -0.3, 0.3, 0.9]:
			await _poser(Vector3(x, 0.0, 4.0), 900000)
		_joueur.get_node("Ciblage").choisir(_ennemis[1])
		await _temps(0.1)
		var rendu := await _rendu(cas[2], true, 4.5)
		_verifier(_ennemis.map(_perdu).min() > 0 and is_equal_approx(rendu, cas[3]), "%s et %s, %s sur quatre ennemis : %.1f %% (%.1f)" % [cas[0], cas[1], cas[2], cas[3], rendu])
	# Deux haches en l'air : chacune garde son compte, et l'éteinte ne soigne pas.
	for allumees: Array in [[true, false], [false, true]]:
		await _blesse(SOIN, "epee", "cuirasse", 0)
		for x: float in [-0.6, 0.0, 0.6]:
			await _poser(Vector3(x, 0.0, 9.0), 900000)
		await _temps(0.1)
		_portes.clear()
		var rendu := 0.0
		for allumee: bool in allumees:
			_combat._recharges.clear()
			rendu += await _rendu("lancer_hache", allumee, 0.55)
		var en_l_air := get_nodes_in_group("projectiles_joueur").size()
		var vie: Personnage = _donnees.personnage
		var avant := vie.obtenir_pv()
		await _temps(4.0)
		rendu += snappedf((vie.obtenir_pv() - avant) * 100.0 / vie.obtenir_pv_max(), 0.1)
		_verifier(en_l_air == 2 and is_equal_approx(rendu, 3.0), "deux haches à la fois, allumées %s : 3 %% (%.1f, %d en l'air, %d coups)" % [allumees, rendu, en_l_air, _portes.size()])
	_donnees.ameliorations.reinitialiser()
	_donnees.actualiser_le_style()
