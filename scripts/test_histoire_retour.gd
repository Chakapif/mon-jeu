extends SceneTree
## =============================================================================
## test_histoire_retour.gd — « /histoire N » puis une autre : la carte revient comme avant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_retour.gd
## Sur la vraie carte d'essai. Une quête de la fin cache ses morts (Gaspard, Mélusine,
## Roland) ; revenir à la quête 1 ou 2 les remet à leur place, et Roland répond. Chaque
## quête jouée puis quittée rend la carte telle qu'elle était : ciel, nuit, pluie, décors,
## morts, vagues en cours. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PORTES := "PortailsDeMorvan"
const DES_PORTES := 12  # la quête qui les ouvre
const GENS := {"gaspard": "pnj_marchand", "melusine": "pnj_enchanteresse", "roland": "pnj_maitre_d_armes"}

var _echecs := 0
var _lignes: Array[String] = []
var _histoire: Node
var _carte: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	_carte = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_carte)
	current_scene = _carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_verifier(_histoire != null, "l'histoire est sur la carte d'essai")
	if _histoire == null:
		_finir()
		return
	get_first_node_in_group("joueur").get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	await _les_morts_reviennent()
	await _chaque_quete_rend_la_carte()
	_finir()


func _finir() -> void:
	Horloge.imposee = 0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


# Le bouton, comme le joueur : une page « à venir » se lit, puis se ferme (elle met le jeu en pause).
func _aller(numero: int) -> void:
	_histoire._commande({"numero": numero})
	await _secondes(1.0)
	for ecran: Node in _histoire.find_children("*", "", true, false):
		if is_instance_valid(ecran) and ecran.has_method("page_ouverte") and ecran.page_ouverte():  # une page fermée emporte ses morceaux
			ecran.fermer_la_page()
			await _secondes(1.0)


func _pnj(id_pnj: String) -> Node3D:
	for pnj: Node in _carte.find_children("*", "Node3D", true, false):
		if str(pnj.get("id_pnj")) == id_pnj:
			return pnj as Node3D
	return null


# Là, visible, qui vit (sa collision avec lui) et qu'on peut viser pour lui parler.
func _la(id_pnj: String) -> bool:
	var pnj := _pnj(id_pnj)
	return pnj != null and pnj.is_visible_in_tree() and pnj.can_process() and pnj.is_in_group("pnj_amicaux")


func _absents() -> Array[String]:
	var absents: Array[String] = []
	for qui: String in GENS:
		if not _la(GENS[qui]):
			absents.append(qui)
	return absents


func _les_morts_reviennent() -> void:
	print("\n-- Quête 18, puis 1, puis 2 ; et dans l'autre sens --")
	var memoire = root.get_node("Joueur").histoire
	await _aller(1)
	var places := {}
	for qui: String in GENS:
		places[qui] = _pnj(GENS[qui]).global_position if _pnj(GENS[qui]) != null else Vector3.INF
	_verifier(_absents().is_empty(), "quête 1 : Gaspard, Mélusine et Roland sont là (absents : %s)" % [_absents()])
	await _aller(18)
	var morts := GENS.keys().filter(func(qui: String) -> bool: return memoire.est_mort(qui))
	var caches := morts.filter(func(qui: String) -> bool: return not _la(GENS[qui]))
	_verifier(not morts.is_empty() and caches == morts, "quête 18 : les morts ont leur place vide (%s ; cachés : %s)" % [morts, caches])
	_lignes.clear()
	await _aller(1)
	_verifier(_absents().is_empty(), "puis quête 1 : tout le monde est là (absents : %s)" % [_absents()])
	var ailleurs := GENS.keys().filter(func(qui: String) -> bool:
		return _pnj(GENS[qui]) == null or _pnj(GENS[qui]).global_position.distance_to(places[qui]) > 0.5)
	_verifier(ailleurs.is_empty(), "chacun à sa place d'avant (ailleurs : %s)" % [ailleurs])
	var retours := _lignes.filter(func(t: String) -> bool: return t.begins_with("[histoire] de retour à sa place : "))
	_verifier(retours.size() == morts.size(), "au journal, une ligne par retour (%s)" % [retours])
	await _aller(2)
	_verifier(_absents().is_empty(), "puis quête 2 : tout le monde est là (absents : %s)" % [_absents()])
	var roland := _pnj(GENS["roland"])
	_verifier(roland != null and _histoire.reprise(roland).is_empty() and _histoire.deroulement.reprises("pnj_villageoise").is_empty(),
		"Roland répond lui-même : personne ne reprend son métier")
	# La quête 2 jusqu'au bout, sans recharger la carte : la route, les portes, la vague, puis Roland.
	var d = _histoire.deroulement
	while d.quete_en_cours().get("numero", 0) == 2 and d.etape_en_cours().get("qui", "") != "roland":
		d.finir_etape(str(d.etape_en_cours()["id"]))
	_verifier(d.etape_en_cours().get("qui", "") == "roland" and _la(GENS["roland"]), "quête 2 : Roland attend, et il est là")
	d.replique(GENS["roland"])  # lui parler
	d.finir_etape("coffre")
	await _secondes(0.5)
	_verifier(memoire.sait("fait:02_la_porte"), "quête 2 finie chez Roland, sans recharger la carte (%s)" % d.cle_de_l_etape())
	await _aller(18)
	await _aller(2)
	await _aller(18)
	caches = morts.filter(func(qui: String) -> bool: return not _la(GENS[qui]))
	_verifier(caches == morts, "dans l'autre sens, 2 puis 18 : les morts repartent (cachés : %s)" % [caches])


# Ce que la carte montre de l'histoire : les gens là, le ciel, une vague en cours, les nœuds posés.
func _etat() -> Dictionary:
	var soleil := _carte.get_node_or_null("Sun") as DirectionalLight3D
	var monde := _carte.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = monde.environment if monde != null else null
	var vague := get_nodes_in_group("vagues").any(func(v: Node) -> bool: return v.has_method("en_cours") and v.en_cours())
	var noeuds: Array[String] = []
	for enfant: Node in _carte.get_children():
		if not enfant.is_in_group("ennemis") and not enfant.is_queued_for_deletion():
			# Un nœud reposé pendant que l'ancien part prend un nom « @Node3D@… » : son groupe le dit.
			noeuds.append("ButHistoire" if enfant.is_in_group("but_histoire") else str(enfant.name).rstrip("0123456789@"))
	noeuds.sort()
	var gens: Array[String] = []
	var personnages := Recit.personnages()
	for qui: String in personnages:
		var id := str(personnages[qui].get("pnj", "")) if personnages[qui] is Dictionary else ""
		if id != "" and _la(id):
			gens.append(qui)
	return {"soleil": snappedf(soleil.light_energy, 0.01) if soleil != null else -1.0,
		"ambiance": snappedf(env.ambient_light_energy, 0.01) if env != null else -1.0,
		"lumiere": snappedf(env.adjustment_brightness, 0.01) if env != null else -1.0,
		"vague": vague, "gens": gens, "noeuds": noeuds, "etape": _histoire.deroulement.cle_de_l_etape(),
		"but": _histoire.get_node("/root/Histoire").find_children("*", "", true, false).filter(
			func(n: Node) -> bool: return n.has_method("ou_aller")).map(func(e: Node) -> String: return str(e.ou_aller()))}


func _difference(a: Dictionary, b: Dictionary) -> Array:
	var d: Array = []
	for cle: String in a:
		if cle == "noeuds":
			var en_plus: Array = b[cle].filter(func(n: String) -> bool: return n not in a[cle])
			var en_moins: Array = a[cle].filter(func(n: String) -> bool: return n not in b[cle])
			if not en_plus.is_empty() or not en_moins.is_empty():
				d.append("nœuds +%s -%s" % [en_plus, en_moins])
		elif a[cle] != b[cle]:
			d.append("%s %s → %s" % [cle, a[cle], b[cle]])
	return d


# Ce qui tient les portes de Morvan reste exprès sur la carte après la quête 12 (portes_qui_restent.gd), même quand
# aucune n'est allumée : après elle, et seulement s'il y est, la carte d'avant le compte. Rien d'autre n'est permis.
func _avec_les_portes(avant: Dictionary, numero: int) -> Dictionary:
	if numero <= DES_PORTES or not _carte.has_node(PORTES):
		return avant
	var permis := avant.duplicate(true)
	permis["noeuds"].append(PORTES)
	return permis


func _chaque_quete_rend_la_carte() -> void:
	print("\n-- Chaque quête, puis la quête 1 : la carte comme avant --")
	await _aller(1)
	await _secondes(15.0)  # la nuit se lève en douze secondes
	var avant := _etat()
	print("        la carte d'avant : étape %s, repère %s, %d nœuds" % [avant["etape"], avant["but"], avant["noeuds"].size()])
	var restes: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		var numero := int(fiche["numero"])
		if numero == 1:
			continue
		await _aller(numero)
		await _secondes(2.0)
		await _aller(1)
		# Ce qui se fond (la nuit, le ciel) a quinze secondes pour revenir.
		var d := _difference(_avec_les_portes(avant, numero), _etat())
		for i in 30:
			if d.is_empty():
				break
			await _secondes(0.5)
			d = _difference(_avec_les_portes(avant, numero), _etat())
		if not d.is_empty():
			restes.append("%d : %s (repère : %s)" % [numero, "; ".join(d), get_nodes_in_group("but_histoire").map(
				func(n: Node) -> String: return "%s, visible %s" % [n.get_path(), n.is_visible_in_tree()] if n.is_inside_tree() else "hors de l'arbre")])
	_verifier(restes.is_empty(), "après chaque quête, la quête 1 retrouve la carte d'avant (restes : %s)" % [restes])
