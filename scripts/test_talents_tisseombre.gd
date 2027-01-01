extends SceneTree
## =============================================================================
## test_talents_tisseombre.gd — L'arbre du Tisseombre : chaque choix, un par un
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talents_tisseombre.gd
## Sur la plateforme de banc_combat.gd. Chaque partie prend UN choix (forcé, sans l'écran
## des talents) et vérifie ce qu'il change, puis la ligne du journal.
## Après « -- », le nom d'une ou plusieurs parties (le choix : « percant », « festin »…).

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const TalentsTisseombre := preload("res://scripts/talents_tisseombre.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Etat := Tisseombre.Etat

var _echecs := 0
var _banc := BancCombat.new()
var _combat: Node
var _p: Personnage
var _donnees: Node
var _t: Node
var _facons: Node
var _traces: Array = []
var _frappes: Array = []   # [sort, coup voulu sans le critique], par coup_donne


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Talents du Tisseombre ===")
	root.add_child(_banc)
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _traces.append(l))
	_donnees.coup_donne.connect(func(_c: Node3D, sort: String, voulu: int, _pris: int, _e: String, critique: bool) -> void:
		_frappes.append([sort, voulu / float(Caracteristiques.reglage("critique_multiplie")) if critique else float(voulu)]))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_donnees.relire_donnees()
	await _banc.ouvrir("essai")
	_combat = _banc.combat
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	_t.explique = true
	_t.talents.tout_su = true  # chaque partie prend son choix ; les sorts, tous
	_donnees_justes()
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["sorts", _sorts_de_l_arbre], ["percant", _percant], ["tisseur", _tisseur], ["jete", _jete],
			["contagion", _contagion], ["double", _double], ["ancree", _ancree], ["deferlante", _deferlante],
			["eclatement", _eclatement], ["arrachee", _arrachee], ["echo", _echo],
			["barre", _barre], ["puissance", _puissance], ["mot", _mot], ["faim", _faim],
			["tenir", _tenir], ["bruler", _bruler], ["respirer", _respirer],
			["immobile", _immobile], ["en_marche", _en_marche], ["rompue", _rompue],
			["chaine", _chaine], ["sentence", _sentence], ["prix_du_sang", _prix_du_sang],
			["ombre_qui_marche", _ombre_qui_marche], ["retour", _retour], ["brume_qui_ronge", _brume_qui_ronge],
			["coupure_qui_frappe", _coupure_qui_frappe], ["coupure_nette", _coupure_nette], ["fil_tendu", _fil_tendu],
			["festin", _festin], ["victoire_froide", _victoire_froide], ["trophee", _trophee], ["sans_facon", _sans_facon]]:
		if demandees.is_empty() or partie[0] in demandees:
			await partie[1].call()
	_t.talents.oublier_les_forces()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils ------------------------------------------------------------------------

func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


## Le héros neuf, le style pris, ce seul choix, un ennemi increvable à 8 m devant, choisi.
func _nouveau(id_point: String, id_choix: String) -> Node3D:
	_facons.rendre()
	await _banc.vider("baton")
	_p = _donnees.personnage
	_p.immortel = false
	_p.repit = false
	_p.restaurer_tout()
	var ennemi: Node3D = _banc.poser(Vector3(0.0, 0.0, 8.0))
	_banc.choisir(ennemi)
	var refus: String = _facons.prendre("tisseombre")
	if refus != "":
		_verifier(false, "le style se prend : " + refus)
	_t.talents.oublier_les_forces()
	_t.talents.forcer(id_point, id_choix)
	await _images(3)
	_p.restaurer_tout()
	print("\n-- %s : %s --" % [TalentsTisseombre.point(id_point)["nom"],
		TalentsTisseombre.point(id_point)["choix"][id_choix]["nom"]])
	return ennemi


## Vrai si le journal a dit, depuis la ligne [param depuis], ce que fait ce choix.
func _dit(depuis: int, id_point: String, id_choix: String, contient := "") -> bool:
	var nom: String = TalentsTisseombre.point(id_point)["choix"][id_choix]["nom"]
	var vu := _traces.slice(depuis).any(func(l: String) -> bool:
		return l.begins_with("[tisseombre] talent « %s »" % nom) and (contient == "" or contient in l))
	if not vu:
		print("      le journal depuis : ", _traces.slice(depuis).filter(func(l: String) -> bool:
			return l.begins_with("[tisseombre]")).slice(-6))
	return vu


func _pv(e: Node3D) -> int:
	return e.personnage.obtenir_pv()


func _tuer(e: Node3D) -> void:
	e.personnage.definir_pv(1)
	root.get_node("Debug").annoncer_coup("essai")
	CoupDonne.porter(e, 50, false)


func _clavier(enfoncee: bool) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = (KEY_1 + _combat._barre().find(Tisseombre.FORME)) as Key
	touche.keycode = touche.physical_keycode
	touche.pressed = enfoncee
	Input.parse_input_event(touche)
	Input.flush_buffered_events()


func _entrer() -> void:
	_clavier(true)
	await _images(3)
	_clavier(false)
	await _images(2)
	if _t.etat != Etat.FORME:
		_verifier(false, "il entre dans la forme")


func _abandon() -> void:
	await _entrer()
	_clavier(true)
	await _secondes(1.1)
	_clavier(false)
	if _t.etat != Etat.ABANDON:
		_verifier(false, "il s'abandonne")
	await _secondes(2.1)


func _maudit_reste(e: Node3D) -> float:
	for m: Dictionary in _t._maudits:
		if is_instance_valid(m["cible"]) and m["cible"] == e:
			return float(m["reste"])
	return 0.0


## Ce que la mana gagne dans l'image où le trait touche (la mana qui revient seule à part).
func _saut_de_mana_au_trait() -> int:
	_frappes.clear()
	_combat._recharges.clear()
	_combat.lancer(Tisseombre.TRAIT)
	var avant := _p.obtenir_mana()
	for i in 240:
		await physics_frame
		if _frappes.any(func(f: Array) -> bool: return f[0] == Tisseombre.TRAIT):
			return _p.obtenir_mana() - avant
		avant = _p.obtenir_mana()
	return 9999


## Le trait part pour de bon (incantation comprise) et a le temps de toucher.
func _trait() -> bool:
	_combat._recharges.clear()
	var parti: bool = _combat.lancer(Tisseombre.TRAIT)
	await _secondes(0.2)
	while _combat.incante():
		await physics_frame
	await _secondes(0.6)
	return parti


# --- Les données --------------------------------------------------------------------

func _donnees_justes() -> void:
	print("\n-- Les données --")
	var points: Array = TalentsTisseombre.reglages()["points"]
	var bons := points.size() == 10 and points.all(func(p: Dictionary) -> bool:
		return p["choix"].size() >= 2 and p["choix"].size() <= (4 if p["id"] in ["etendre", "nourrir"] else 3) \
			and p["choix"].values().all(func(c: Dictionary) -> bool: return c.has("nom") and c.has("effet")))
	_verifier(bons, "dix points, deux ou trois choix chacun (quatre pour « La malédiction s'étend » et « La malédiction nourrit »), un nom et une phrase par choix")
	_verifier(TalentsTisseombre.id_du_talent("trait", "percant") == "tisseombre_trait_percant", "le talent d'un choix : tisseombre_<point>_<choix>")


# --- Ses sorts viennent de l'arbre ------------------------------------------------------

func _sorts_de_l_arbre() -> void:
	await _nouveau("trait", "percant")
	var lignes := _traces.size()
	_verifier(_p.sorts.obtenir_barre() == Tisseombre.reglages()["barre"], "« tout su » (les essais) : tous ses sorts")
	_verifier(not _donnees.talents.talent("tisseombre_dispersion_retour").is_empty()
		and _donnees.talents.talent("tisseombre_dispersion_retour")["choix"] == "tisseombre_dispersion", "ses trente choix sont dans talents.json, un « choix » par point")
	_t.talents.tout_su = false
	_verifier(_t.talents.decide(), "l'arbre est actif ici : ses sorts viennent de ses points")
	_verifier(not _t.talents._demande_sue("eclater"), "sans la malédiction, « la malédiction éclate » attend")
	_t.relire_la_barre()
	_verifier(_p.sorts.obtenir_barre() == ["trait_du_vide", "", "", "", "dash", ""], "l'arbre décide, un point : le trait seul (et le dash commun)")
	_t.talents.forcer("dispersion", "retour")
	_verifier(_p.sorts.obtenir_barre() == ["trait_du_vide", "", "", "", "dash", "dispersion"], "un second point, au palier de Dispersion : elle vient tout de suite")
	_t.talents.forcer("forme", "tenir")
	await _entrer()
	_clavier(true)
	await _secondes(1.2)
	_clavier(false)
	await _images(2)
	_verifier(_t.etat == Etat.FORME, "la forme sans le palier de L'Abandon : tenir sa touche ne fait rien")
	_t.talents.forcer("couper", "coupure_nette")
	_clavier(true)
	await _secondes(1.2)
	_clavier(false)
	await _images(2)
	_verifier(_t.etat == Etat.ABANDON, "avec lui, L'Abandon part")
	_t.couper()
	_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] barre selon l'arbre")), "le journal dit la barre")
	_t.talents.oublier_les_forces()
	_t.talents.tout_su = true


# --- 1. Le trait ----------------------------------------------------------------------

func _percant() -> void:
	var e := await _nouveau("trait", "percant")
	var derriere: Node3D = _banc.poser(Vector3(0.3, 0.0, 12.0))
	var cote: Node3D = _banc.poser(Vector3(5.0, 0.0, 12.0))
	var avant := [_pv(derriere), _pv(cote)]
	var lignes := _traces.size()
	await _trait()
	_verifier(_pv(e) < 1000000 and _pv(derriere) < avant[0] and _pv(cote) == avant[1],
		"celui de derrière est touché aussi, pas celui d'à côté (%d, %d)" % [avant[0] - _pv(derriere), avant[1] - _pv(cote)])
	_verifier(_dit(lignes, "trait", "percant", "derrière"), "le journal le dit")


func _tisseur() -> void:
	var e := await _nouveau("trait", "tisseur")
	_t._maudire(e)
	await _secondes(3.0)
	var avant := _maudit_reste(e)
	var lignes := _traces.size()
	_p.definir_mana(roundi(_p.obtenir_mana_max() * 0.5))
	var saut := await _saut_de_mana_au_trait()
	_verifier(avant < 3.5 and _maudit_reste(e) > 5.0, "la malédiction relancée (%.1f s, puis %.1f s)" % [avant, _maudit_reste(e)])
	_verifier(saut < roundi(_p.obtenir_mana_max() * 0.05), "rien de rendu au moment du coup (%+d de mana)" % saut)
	_verifier(_dit(lignes, "trait", "tisseur", "relancée"), "le journal le dit")


func _jete() -> void:
	var e := await _nouveau("trait", "jete")
	var pv := _pv(e)
	Input.action_press("avancer")
	await _images(5)
	var parti: bool = _combat.lancer(Tisseombre.TRAIT)
	var incante: bool = _combat.incante()
	Input.action_release("avancer")
	await _secondes(1.0)
	_verifier(parti and not incante and _pv(e) < pv, "il part en courant, sans préparation, et touche")
	_p.definir_mana(roundi(_p.obtenir_mana_max() * 0.5))
	await _trait()
	_verifier(_p.obtenir_mana() < roundi(_p.obtenir_mana_max() * 0.56), "il ne rend rien (mana %d)" % _p.obtenir_mana())


# --- 2. La malédiction s'étend --------------------------------------------------------------

func _contagion() -> void:
	var e := await _nouveau("etendre", "contagion")
	var voisin: Node3D = _banc.poser(Vector3(3.0, 0.0, 8.0))
	var lignes := _traces.size()
	_t._maudire(e, 1.0)
	await _secondes(1.5)
	_verifier(not _t.est_maudit(e) and _t.est_maudit(voisin), "finie sur l'un, elle saute sur l'autre")
	_verifier(_dit(lignes, "etendre", "contagion", "saute"), "le journal le dit")


func _double() -> void:
	var e := await _nouveau("etendre", "double")
	var voisin: Node3D = _banc.poser(Vector3(3.0, 0.0, 8.0))
	var lignes := _traces.size()
	_combat.lancer(Tisseombre.MALEDICTION)
	await _secondes(1.0)
	_verifier(_t.est_maudit(e) and _t.est_maudit(voisin), "les deux maudits")
	_verifier(_maudit_reste(e) < 3.0 and _maudit_reste(voisin) < 3.0, "moitié moins longtemps (%.1f s)" % _maudit_reste(e))
	_verifier(_dit(lignes, "etendre", "double", "aussi"), "le journal le dit")


func _ancree() -> void:
	var e := await _nouveau("etendre", "ancree")
	var voisin: Node3D = _banc.poser(Vector3(3.0, 0.0, 8.0))
	var lignes := _traces.size()
	_t._maudire(voisin, 4.0)
	var pv := _pv(voisin)
	await _secondes(4.05)
	var morsures := roundi(float(pv - _pv(voisin)) / _t.force(Tisseombre.MALEDICTION))
	_verifier(morsures >= 5, "ses 2 dernières secondes : une morsure toutes les 0,5 s (%d en 4 s, 4 sans lui)" % morsures)
	_t._maudits.clear()
	_t._maudire(e)
	await _images(2)
	_tuer(e)
	await _secondes(0.5)
	_verifier(not _t.est_maudit(voisin), "l'ennemi mort, elle ne passe pas au voisin")
	_verifier(_dit(lignes, "etendre", "ancree", "deux fois plus vite") and _dit(lignes, "etendre", "ancree", "personne"), "le journal le dit")


func _deferlante() -> void:
	var e := await _nouveau("etendre", "deferlante")
	var barre: Array = _p.sorts.obtenir_barre()
	var fiche := Catalogue.obtenir_capacite(Tisseombre.DEFERLANTE)
	_verifier(barre[1] == Tisseombre.DEFERLANTE and not Tisseombre.MALEDICTION in barre
		and fiche["icone"] != Catalogue.obtenir_capacite(Tisseombre.MALEDICTION)["icone"],
		"la touche 2 devient Déferlante, avec son icône (%s)" % [barre])
	for n: int in [1, 3, 8]:
		e = await _nouveau("etendre", "deferlante")
		var autour: Array = [e]
		for i in n - 1:
			autour.append(_banc.poser(Vector3(cos(TAU * i / 7.0) * 3.0, 0.0, 8.0 + sin(TAU * i / 7.0) * 3.0)))
		var loin: Node3D = _banc.poser(Vector3(0.0, 0.0, 25.0))
		var lignes := _traces.size()
		var mana := _p.obtenir_mana()
		var parti: bool = _combat.lancer(Tisseombre.DEFERLANTE)
		var paye: int = mana - _p.obtenir_mana()
		await _secondes(0.8)
		var maudits: int = autour.filter(func(a: Node3D) -> bool: return _t.est_maudit(a)).size()
		_verifier(parti and maudits == n and not _t.est_maudit(loin) and _maudit_reste(e) > 5.0,
			"%d ennemi%s : %d maudit%s d'un coup pour 6 s (%.1f s), pas celui qui est à 17 m" % [n, "s" if n > 1 else "", maudits,
			"s" if maudits > 1 else "", _maudit_reste(e)])
		_verifier(paye == int(fiche["cout_mana"]), "elle coûte sa mana, aussitôt (%d payés, %d voulus)" % [paye, int(fiche["cout_mana"])])
		_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] déferlante : %d ennemi" % n)), "le journal le dit")
		if n == 3:
			_verifier(not _combat.lancer(Tisseombre.DEFERLANTE) and _combat.recharge_restante(Tisseombre.DEFERLANTE) > 9.0,
				"pas deux fois de suite : 10 s de recharge (%.1f s)" % _combat.recharge_restante(Tisseombre.DEFERLANTE))
			_p.definir_pv(1)
			lignes = _traces.size()
			await _secondes(2.3)
			_verifier(_p.obtenir_pv() > 1 and _traces.slice(lignes).any(func(l: String) -> bool:
				return l.begins_with("[tisseombre] la malédiction le nourrit") and "3 ennemis" in l), "la même malédiction : elle le nourrit, les trois comptent")
	# En pleine partie, un autre choix au même point : la touche 2 redevient la malédiction.
	_t.talents.forcer("etendre", "contagion")
	await _images(3)
	_verifier(_p.sorts.obtenir_barre()[1] == Tisseombre.MALEDICTION and _t.est_maudit(e), "changé en pleine partie : la malédiction revient, celles en cours continuent")
	_t.talents.forcer("etendre", "deferlante")
	await _images(3)
	_verifier(_p.sorts.obtenir_barre()[1] == Tisseombre.DEFERLANTE, "et Déferlante, de nouveau")
	# Une vieille partie, d'avant Déferlante : son choix revient tel quel ; la nouvelle s'enregistre.
	_t.talents.oublier_les_forces()
	var arbre = _donnees.talents
	var avant: Dictionary = arbre.vers_dictionnaire()
	_banc.joueur.get_node("Regeneration").avancer_temps(6.0)
	arbre.vider()
	_p.gagner_niveaux(12)
	arbre.mettre("tisseombre_etendre_ancree")
	arbre.charger_dictionnaire(arbre.vers_dictionnaire())
	await _images(3)
	_verifier(_t.talents.choix("etendre") == "ancree" and _p.sorts.obtenir_barre()[1] == Tisseombre.MALEDICTION,
		"une vieille partie : Ancrée revient, la touche 2 reste la malédiction")
	var mis: bool = arbre.mettre("tisseombre_etendre_deferlante")
	arbre.charger_dictionnaire(arbre.vers_dictionnaire())
	await _images(3)
	_verifier(mis and _t.talents.choix("etendre") == "deferlante" and _p.sorts.obtenir_barre()[1] == Tisseombre.DEFERLANTE,
		"Déferlante prise à sa place, enregistrée et relue (%s)" % arbre.refus("tisseombre_etendre_deferlante"))
	_banc.joueur.get_node("Regeneration").avancer_temps(6.0)
	arbre.vider()
	arbre.charger_dictionnaire(avant)


# --- 3. La malédiction éclate ----------------------------------------------------------------

func _eclatement() -> void:
	var e := await _nouveau("eclater", "eclatement")
	var autour := [_banc.poser(Vector3(2.0, 0.0, 8.0)), _banc.poser(Vector3(-2.0, 0.0, 9.0)), _banc.poser(Vector3(0.0, 0.0, 9.5))]
	var loin: Node3D = _banc.poser(Vector3(0.0, 0.0, 20.0))
	var lignes := _traces.size()
	_t._maudire(e)
	await _images(2)
	_tuer(e)
	await _secondes(0.5)
	_verifier(autour.all(func(a: Node3D) -> bool: return _t.est_maudit(a)) and not _t.est_maudit(loin),
		"les trois voisins maudits d'un coup, pas celui qui est loin")
	_verifier(_dit(lignes, "eclater", "eclatement", "éclate"), "le journal le dit")


func _arrachee() -> void:
	var e := await _nouveau("eclater", "arrachee")
	_t._maudire(e)
	await _images(2)
	var lignes := _traces.size()
	var morsure: int = _t.force(Tisseombre.MALEDICTION)
	var coup := await _dernier_mot()
	_t._maudits.clear()
	var seul := await _dernier_mot()
	_verifier(not _t.est_maudit(e) and coup - seul > 2 * morsure,
		"la malédiction consumée, ses morsures d'un coup (%.0f, sans elle %.0f)" % [coup, seul])
	_verifier(_dit(lignes, "eclater", "arrachee", "arrachée"), "le journal le dit")


func _echo() -> void:
	var e := await _nouveau("eclater", "echo")
	var voisin: Node3D = _banc.poser(Vector3(2.0, 0.0, 9.0))
	_t._maudire(e)
	await _images(2)
	var pv := _pv(voisin)
	var lignes := _traces.size()
	await _trait()
	_verifier(_pv(voisin) < pv, "le voisin blessé par l'onde (%d)" % (pv - _pv(voisin)))
	_verifier(_dit(lignes, "eclater", "echo", "onde"), "le journal le dit")


# --- 4. La malédiction nourrit -----------------------------------------------------------------

func _barre() -> void:
	var e := await _nouveau("nourrir", "barre")
	await _entrer()
	var lignes := _traces.size()
	var avant: float = _t.reste
	await _secondes(2.0)
	var sans: float = avant - _t.reste
	_t._maudire(e)
	avant = _t.reste
	await _secondes(2.0)
	var avec: float = avant - _t.reste
	_verifier(avec < sans * 0.95, "avec un maudit, la barre descend moins vite (%.3f contre %.3f)" % [avec, sans])
	_verifier(_dit(lignes, "nourrir", "barre", "ralentit"), "le journal le dit")


func _puissance() -> void:
	for minute: bool in [false, true]:  # la forme d'avant, puis celle d'une minute (son bouton)
		var e := await _nouveau("nourrir", "puissance")
		_t.minute = minute
		await _entrer()
		var lignes := _traces.size()
		var par := float(_t.talents.regle("nourrir")["secondes_par_morsure"])
		_t._maudire(e)
		var avant: float = _t._pousse
		var vraies: float = _t._temps
		await _secondes(2.05)
		_verifier(_t._pousse - avant > par * 1.8 and absf(_t._temps - vraies - 2.05) < 0.1,
			"%s : deux morsures, %.1f s de forme en plus chacune (%.2f s), et le temps vrai reste vrai (%.2f s)" % [
			"une minute" if minute else "d'avant", par, _t._pousse - avant, _t._temps - vraies])
		_verifier(_dit(lignes, "nourrir", "puissance", "pousse"), "le journal le dit")
		var forme: Dictionary = Tisseombre.reglages()["forme"]
		var secondes: float = _t._temps if minute else _t._temps + _t._pousse
		_verifier(absf(_t.allure() - minf(1.0 + float(forme["allure_par_s"]) * secondes, float(forme["allure_max"]))) < 0.001,
			"%s : l'allure compte %.1f s (×%.3f)" % ["une minute, le temps vrai" if minute else "d'avant, secondes données comprises", secondes, _t.allure()])


func _mot() -> void:
	var e := await _nouveau("nourrir", "mot")
	var autre: Node3D = _banc.poser(Vector3(3.0, 0.0, 8.0))
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(0.3)
	while _combat.incante():
		await physics_frame
	await _secondes(0.5)
	var avant: float = _combat.recharge_restante(Tisseombre.DERNIER_MOT)
	var lignes := _traces.size()
	_t._maudire(autre)
	await _images(2)
	_tuer(autre)
	await _images(3)
	var apres: float = _combat.recharge_restante(Tisseombre.DERNIER_MOT)
	_verifier(avant > 3.0 and avant - apres > 2.9, "un maudit tombe : la recharge de Dernier mot perd 3 s (%.1f puis %.1f)" % [avant, apres])
	_verifier(_dit(lignes, "nourrir", "mot", "tombe") and e != null, "le journal le dit")


func _faim() -> void:
	var e := await _nouveau("nourrir", "faim")
	_t.minute = true
	await _entrer()
	var vues: Array = []
	var voir := func(quoi: String, part: float) -> void: vues.append([quoi, snappedf(part, 0.001)])
	_t.remontee.connect(voir)
	_t._maudire(e)
	await _secondes(1.1)
	_t.remontee.disconnect(voir)
	var r: Dictionary = Tisseombre.reglages()["remonte"]
	var voulu := snappedf(float(r["morsure"]) * float(TalentsTisseombre.point("nourrir")["choix"]["faim"]["fois"]), 0.001)
	_verifier(vues.has(["morsure", voulu]), "dans la forme, une morsure remonte la barre 2,5 fois plus (%s, %.3f voulu)" % [vues, voulu])


# --- 5. La forme du Vide -----------------------------------------------------------------------

func _tenir() -> void:
	for minute: bool in [false, true]:
		await _nouveau("forme", "tenir")
		_t.minute = minute
		var lignes := _traces.size()
		await _entrer()
		_t._temps = 20.0
		var fois := float(_t.talents.regle("forme")["fois"])
		var p: float = _t.puissance()
		var f: Dictionary = Tisseombre.reglages()["forme"]
		var t := 20.0 * fois
		var attendu := 1.0 + float(f["puissance_entree"]) + float(f["puissance_par_s"]) * t + float(f["puissance_de_plus"]) * t * t
		_verifier(absf(p - attendu) < 0.001, "%s : après 20 s, la puissance de %.0f s (×%.3f)" % ["une minute" if minute else "d'avant", t, p])
		var avant: float = _t.reste
		await _secondes(1.0)
		var vide: float = avant - _t.reste
		var v: Dictionary = Tisseombre.reglages()["forme_d_une_minute" if minute else "forme"]
		var normal := (float(v["vide_par_s"]) + float(v["vide_de_plus"]) * t) * fois
		_verifier(absf(vide - normal) < 0.006, "la barre fond %.0f %% moins vite (%.4f par s, %.4f voulus)" % [(1.0 - fois) * 100.0, vide, normal])
		_verifier(_dit(lignes, "forme", "tenir"), "le journal le dit")


func _bruler() -> void:
	await _nouveau("forme", "bruler")
	var lignes := _traces.size()
	await _entrer()
	var f: Dictionary = Tisseombre.reglages()["forme"]
	_verifier(absf(_t.puissance() - 1.0 - float(f["puissance_max"])) < 0.001, "dès l'entrée, la plus grande puissance (×%.2f)" % _t.puissance())
	var avant: float = _t.reste
	await _secondes(1.0)
	_verifier(avant - _t.reste > float(f["vide_par_s"]) * 1.9, "la barre fond deux fois plus vite (%.3f par s)" % (avant - _t.reste))
	_verifier(_dit(lignes, "forme", "bruler", "plus grande"), "le journal le dit")


func _respirer() -> void:
	await _nouveau("forme", "respirer")
	await _entrer()
	_t.reste = 0.62
	var lignes := _traces.size()
	_clavier(true)
	await _images(10)
	_clavier(false)
	await _images(3)
	var mana := float(_p.obtenir_mana()) / _p.obtenir_mana_max()
	_verifier(_t.etat == Etat.EPUISE and absf(mana - 0.62) < 0.02, "un appui bref : forme quittée, la mana à %.0f %%" % (mana * 100.0))
	_verifier(_dit(lignes, "forme", "respirer", "appui"), "le journal le dit")


# --- 6. Les incantations ------------------------------------------------------------------------

func _immobile() -> void:
	var e := await _nouveau("incantation", "immobile")
	await _secondes(2.0)
	var lignes := _traces.size()
	var pv := _pv(e)
	_combat._recharges.clear()
	var parti: bool = _combat.lancer(Tisseombre.TRAIT)
	var incante: bool = _combat.incante()
	await _secondes(0.8)
	_verifier(parti and not incante and _pv(e) < pv, "après 2 s sur place, le trait part aussitôt")
	_combat._recharges.clear()
	_combat.lancer(Tisseombre.TRAIT)
	_verifier(_combat.incante(), "le suivant se prépare de nouveau")
	await _secondes(2.0)
	_verifier(_dit(lignes, "incantation", "immobile", "aussitôt"), "le journal le dit")


func _en_marche() -> void:
	var e := await _nouveau("incantation", "en_marche")
	var pv := _pv(e)
	Input.action_press("avancer")
	await _images(5)
	var parti: bool = _combat.lancer(Tisseombre.TRAIT)
	await _secondes(1.2)
	var encore: bool = _combat.incante()
	Input.action_release("avancer")
	await _secondes(1.5)
	_verifier(parti and encore and _pv(e) < pv, "il se prépare en courant, plus longtemps (encore à 1,2 s, quand il serait parti en 1 s), et part")


func _rompue() -> void:
	var e := await _nouveau("incantation", "rompue")
	var lignes := _traces.size()
	_combat.lancer(Tisseombre.TRAIT)
	await _secondes(0.5)
	Input.action_press("avancer")
	await _images(5)
	Input.action_release("avancer")
	_verifier(not _combat.incante() and _t.est_maudit(e), "coupé en bougeant : la cible maudite quand même")
	_verifier(_dit(lignes, "incantation", "rompue", "maudit"), "le journal le dit")


# --- 7. Dernier mot -------------------------------------------------------------------------------

## Lance Dernier mot, attend qu'il frappe ; rend son coup, sans le critique.
func _dernier_mot() -> float:
	_frappes.clear()
	_combat._recharges.clear()
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(0.3)
	while _combat.incante():
		await physics_frame
	await _secondes(0.5)
	for f: Array in _frappes:
		if f[0] == Tisseombre.DERNIER_MOT:
			return f[1]
	return 0.0


func _chaine() -> void:
	var e := await _nouveau("dernier_mot", "chaine")
	var suivant: Node3D = _banc.poser(Vector3(3.0, 0.0, 10.0))
	e.personnage.definir_pv(1)
	suivant.personnage.definir_pv(1)
	var vie := _p.obtenir_pv()
	var lignes := _traces.size()
	await _dernier_mot()
	_verifier(not e.est_vivant() and not suivant.est_vivant() and _p.obtenir_pv() >= vie,
		"il tue, repart sur le voisin et le tue, rien à payer (vivants : %s, %s ; vie %d puis %d)" % [e.est_vivant(), suivant.est_vivant(), vie, _p.obtenir_pv()])
	var dernier: Node3D = _banc.poser(Vector3(-3.0, 0.0, 8.0))
	var troisieme: Node3D = _banc.poser(Vector3(-5.0, 0.0, 9.0))
	_banc.choisir(dernier)
	dernier.personnage.definir_pv(1)
	vie = _p.obtenir_pv()
	await _dernier_mot()
	var part: float = float(_pv(troisieme)) / troisieme.personnage.obtenir_pv_max()
	_verifier(not dernier.est_vivant() and troisieme.est_vivant() and vie - _p.obtenir_pv() >= _t.prix_du_dernier_mot(part) * 0.75
		and vie - _p.obtenir_pv() <= _t.prix_du_dernier_mot(),
		"le voisin survit : la chaîne coûte selon la vie qui lui reste, jamais plus que le plafond (vivants : %s, %s ; %d perdus, %d %% de vie, prix %d, plafond %d)" % [
			dernier.est_vivant(), troisieme.est_vivant(), vie - _p.obtenir_pv(), roundi(part * 100.0), _t.prix_du_dernier_mot(part), _t.prix_du_dernier_mot()])
	_verifier(_dit(lignes, "dernier_mot", "chaine", "repart"), "le journal le dit")


func _sentence() -> void:
	var e := await _nouveau("dernier_mot", "sentence")
	var lignes := _traces.size()
	var premier := await _dernier_mot()
	_p.restaurer_tout()
	var second := await _dernier_mot()
	_verifier(premier > 0.0 and absf(second / premier - 2.0) < 0.05, "le second sur la cible marquée frappe deux fois plus (%.0f puis %.0f)" % [premier, second])
	_verifier(_dit(lignes, "dernier_mot", "sentence", "marqué"), "le journal le dit")


func _prix_du_sang() -> void:
	await _nouveau("dernier_mot", "prix_du_sang")
	var plein := await _dernier_mot()
	_p.restaurer_tout()
	_p.definir_pv(roundi(_p.obtenir_pv_max() * 0.4))
	var lignes := _traces.size()
	var bas := await _dernier_mot()
	_verifier(plein > 0.0 and bas > plein * 1.5, "à 40 %% de vie, il frappe bien plus fort (%.0f contre %.0f)" % [bas, plein])
	_verifier(_dit(lignes, "dernier_mot", "prix_du_sang", "perdue"), "le journal le dit")


# --- 8. Dispersion ----------------------------------------------------------------------------------

func _ombre_qui_marche() -> void:
	var e := await _nouveau("dispersion", "ombre_qui_marche")
	_combat.lancer(Tisseombre.DISPERSION)
	await _secondes(0.3)
	var lignes := _traces.size()
	var pv := _pv(e)
	var parti := await _trait()
	_verifier(_t.disperse() and parti and _pv(e) < pv, "dispersé, le trait part et touche")
	_combat._recharges.clear()
	_verifier(not _combat.lancer(Tisseombre.MALEDICTION), "les autres sorts restent interdits")
	_verifier(_dit(lignes, "dispersion", "ombre_qui_marche", "brume"), "le journal le dit")


func _retour() -> void:
	await _nouveau("dispersion", "retour")
	var depart: Vector3 = _banc.joueur.global_position
	_combat.lancer(Tisseombre.DISPERSION)
	await _secondes(0.3)
	var lignes := _traces.size()
	_banc.joueur.global_position = depart + Vector3(5.0, 0.0, 0.0)
	await _secondes(float(Tisseombre.reglages()["dispersion"]["duree_s"]))
	_verifier(not _t.disperse() and _banc.joueur.global_position.distance_to(depart) < 0.5,
		"à la fin, il est revenu au départ (%.1f m)" % _banc.joueur.global_position.distance_to(depart))
	_verifier(_dit(lignes, "dispersion", "retour", "départ"), "le journal le dit")


func _brume_qui_ronge() -> void:
	var e := await _nouveau("dispersion", "brume_qui_ronge")
	var pres: Node3D = _banc.poser(Vector3(1.5, 0.0, 0.0))
	var lignes := _traces.size()
	_combat.lancer(Tisseombre.DISPERSION)
	await _secondes(0.6)
	_verifier(_t.est_maudit(pres) and not _t.est_maudit(e), "celui qui est dans la brume maudit, pas celui à 8 m")
	_verifier(_dit(lignes, "dispersion", "brume_qui_ronge", "brume"), "le journal le dit")


# --- 9 et 10. L'Abandon ------------------------------------------------------------------------------

func _coupure_qui_frappe() -> void:
	await _nouveau("couper", "coupure_qui_frappe")
	var pres: Node3D = _banc.poser(Vector3(3.0, 0.0, 0.0))
	var loin: Node3D = _banc.poser(Vector3(0.0, 0.0, 20.0))
	await _abandon()
	_t.reste = 0.4
	var pv := [_pv(pres), _pv(loin)]
	var vie := _p.obtenir_pv_max()
	var lignes := _traces.size()
	_t.couper()
	await _images(2)
	_verifier(_pv(pres) < pv[0] and _pv(loin) == pv[1], "le fil coupé frappe celui d'à côté, pas celui qui est loin (%d)" % (pv[0] - _pv(pres)))
	_verifier(_p.obtenir_pv() <= roundi(vie * 0.4), "la vie descend quand même à la barre (%d sur %d)" % [_p.obtenir_pv(), vie])
	_verifier(_dit(lignes, "couper", "coupure_qui_frappe", "lâchés"), "le journal le dit")


func _coupure_nette() -> void:
	await _nouveau("couper", "coupure_nette")
	await _abandon()
	_t.reste = 0.45
	var lignes := _traces.size()
	_t.couper()
	await _images(3)
	var mana := float(_p.obtenir_mana()) / _p.obtenir_mana_max()
	_verifier(_t.etat == Etat.HORS and absf(mana - 0.45) < 0.02, "pas épuisé, la mana à %.0f %%" % (mana * 100.0))
	_verifier(_p.obtenir_pv() <= roundi(_p.obtenir_pv_max() * 0.45), "la vie descend quand même à la barre")
	_verifier(_dit(lignes, "couper", "coupure_nette", "épuisement"), "le journal le dit")


func _fil_tendu() -> void:
	await _nouveau("couper", "fil_tendu")
	await _abandon()
	_t.reste = 0.8
	_verifier(not _t.coupe_prete(), "barre à 80 % : le fil ne se coupe pas")
	_t.reste = 0.4
	_verifier(_t.coupe_prete(), "barre à 40 % : il se coupe")
	var lignes := _traces.size()
	_t.couper()
	await _images(3)
	_verifier(_p.obtenir_mana() == _p.obtenir_mana_max() and _p.obtenir_pv() <= roundi(_p.obtenir_pv_max() * 0.4),
		"toute la mana revient, la vie descend à la barre")
	_verifier(_dit(lignes, "couper", "fil_tendu", "mana"), "le journal le dit")


func _festin() -> void:
	var e := await _nouveau("gagner", "festin")
	var suivante: Node3D = _banc.poser(Vector3(3.0, 0.0, 10.0))
	await _abandon()
	var lignes := _traces.size()
	_tuer(e)
	await _images(3)
	_verifier(_t.etat == Etat.ABANDON and _t._marquee == suivante, "la cible morte, la marque passe à la suivante")
	_tuer(suivante)
	await _images(3)
	_verifier(_t.etat == Etat.EPUISE, "plus personne : gagné")
	_verifier(_dit(lignes, "gagner", "festin", "passe"), "le journal le dit")


func _victoire_froide() -> void:
	var e := await _nouveau("gagner", "victoire_froide")
	_combat.lancer(Tisseombre.DISPERSION)
	await _secondes(float(Tisseombre.reglages()["dispersion"]["duree_s"]) + 0.2)
	var avant: float = _combat.recharge_restante(Tisseombre.DISPERSION)
	await _abandon()
	var lignes := _traces.size()
	_tuer(e)
	await _images(3)
	_verifier(avant > 10.0 and _combat.recharge_restante(Tisseombre.DISPERSION) == 0.0,
		"gagné : Dispersion prête (elle attendait %.0f s)" % avant)
	_verifier(_dit(lignes, "gagner", "victoire_froide", "prête"), "le journal le dit")


func _trophee() -> void:
	var e := await _nouveau("gagner", "trophee")
	await _abandon()
	_t._temps = 30.0
	var lignes := _traces.size()
	_tuer(e)
	await _images(3)
	await _secondes(float(Tisseombre.reglages()["forme"]["epuise_s"]) + 0.3)
	_p.restaurer_tout()
	await _entrer()
	_verifier(_t._temps >= 30.0, "la forme suivante reprend à %.1f s" % _t._temps)
	_verifier(_dit(lignes, "gagner", "trophee", "gardés") and _dit(lignes, "gagner", "trophee", "reprend"), "le journal le dit")


# --- Sans /facon : un point dans sa branche suffit ---------------------------------------------

func _sans_facon() -> void:
	print("\n-- Sans /facon : un point de sa branche --")
	_facons.rendre()
	await _banc.vider("baton")
	_t.talents.oublier_les_forces()
	_t.talents.tout_su = false
	_p = _donnees.personnage
	var arbre = _donnees.talents
	_banc.joueur.get_node("Regeneration").avancer_temps(6.0)  # au calme : en plein combat, l'arbre ne se vide pas
	arbre.vider()
	_p.gagner_niveaux(12)
	await _images(3)
	var lignes := _traces.size()
	_verifier(_combat.facon == null, "pas un point : il dort (%s)" % [_t.talents.sorts_de_l_arbre()])
	var mis: bool = arbre.mettre("tisseombre_trait_percant")
	await _images(3)
	_verifier(mis and _combat.facon == _t and "trait_du_vide" in _p.sorts.obtenir_barre() and not _p.sorts.est_pretee(),
		"un point : éveillé, le trait dans sa barre à lui, rien de prêté (%s, %s)" % [arbre.refus("tisseombre_trait_percant"), _p.sorts.obtenir_barre()])
	_verifier(_t.talents.choix("trait") == "percant", "son choix joue")
	var blocage := Catalogue.obtenir_capacite("blocage")
	_verifier(not _t.interdit(blocage) and not _t.sans_bouclier(), "éveillé par son arbre, il pare toujours")
	_facons.prendre("tisseombre")
	await _images(3)
	_verifier(_t.interdit(blocage) and _t.sans_bouclier(), "le style complet, lui, n'a pas de bouclier")
	_facons.rendre()
	await _images(3)
	_verifier(_combat.facon == _t and not _p.sorts.est_pretee() and not _t.interdit(blocage), "le style rendu, ses points l'éveillent encore, et il pare")
	arbre.mettre("tisseombre_dispersion_retour")
	await _images(3)
	_verifier("dispersion" in _p.sorts.obtenir_barre(), "un second point : Dispersion vient")
	_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] éveillé par son arbre")), "le journal le dit")
	_banc.joueur.get_node("Regeneration").avancer_temps(6.0)  # au calme : on ne change rien en plein combat
	var refus := [arbre.refus_de_reprise("tisseombre_dispersion_retour")]
	arbre.reprendre("tisseombre_dispersion_retour")
	refus.append(arbre.refus_de_reprise("tisseombre_trait_percant"))
	arbre.reprendre("tisseombre_trait_percant")
	await _images(3)
	_verifier(_combat.facon == null and not "trait_du_vide" in _p.sorts.obtenir_barre(),
		"le dernier point repris : il se rendort (%s, %s, %s, %s)" % [refus, _combat.facon, _t.talents.sorts_de_l_arbre(), _p.sorts.obtenir_barre()])
	_t.talents.tout_su = true
