extends SceneTree
## =============================================================================
## test_mine_du_siege.gd — Les porteurs de la mine : on les abat, la brèche vient quand même
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mine_du_siege.gd
## Trois nuits depuis le moment « mine » : personne ne tire, un porteur sur deux abattu, tous
## abattus. La brèche arrive dans les trois cas, de plus en plus tard, avant le seigneur des morts.
## Puis une charge lâchée qui saute et blesse un des leurs. Chaque chose est cherchée au journal.
## Sans échelles ni bélier (debout_max à 0) : la mine seule. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Mission := preload("res://scripts/mission.gd")
const VITE := 8.0  # la nuit passe huit fois plus vite : les porteurs vont du même pas

var _echecs := 0
var _nuit: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _a_dit(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_nuit.reglages["debout_max"] = 0  # ni échelles ni bélier : la mine seule
	banc.heros.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	var p: Dictionary = _nuit.reglages["suite"]["mine"]
	_mesurer(p["porteurs"])
	var personne := await _une_nuit("personne ne tire", func(_k: int) -> bool: return false)
	var moyen := await _une_nuit("un porteur sur deux abattu", func(k: int) -> bool: return k % 2 == 0)
	var tous := await _une_nuit("tous abattus", func(_k: int) -> bool: return true)
	var seigneur: float = _nuit.suite.aube_s() - float(_nuit.reglages["suite"]["seigneur"]["avant_l_aube_s"])
	_verifier(personne > 0.0 and moyen > 0.0 and tous > 0.0, "la brèche arrive dans les trois cas")
	_verifier(absf(personne - float(p["chute_s"])) < 3.0, "personne ne tire : à l'heure d'avant, %s" % _en_clair(personne))
	_verifier(moyen > personne + 20.0 and tous > moyen + 10.0, "plus on en abat, plus elle tarde : %s, %s, %s" % [_en_clair(personne), _en_clair(moyen), _en_clair(tous)])
	_verifier(tous <= float(p["au_plus_tard_s"]) + 2.0 and tous < seigneur, "même tous abattus, elle vient avant %s, et avant le seigneur des morts (%s)" % [_en_clair(float(p["au_plus_tard_s"])), _en_clair(seigneur)])
	print("BRÈCHE : personne ne tire %s ; un sur deux abattu %s ; tous abattus %s" % [_en_clair(personne), _en_clair(moyen), _en_clair(tous)])
	await _la_charge_lachee()
	Engine.time_scale = 1.0
	print("MINE DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Le sol a changé (le glacis) : les hauteurs mesurées, et le temps qu'on a pour tirer.
func _mesurer(r: Dictionary) -> void:
	print("-- Le terrain des porteurs --")
	var x := float(r["pied"][0])
	var z_pied := float(r["pied"][1])
	var depart: float = _nuit.hauteur(x, -float(r["depart_m"]))
	var pied: float = _nuit.hauteur(x, z_pied)
	var contre_le_mur: float = _nuit.hauteur(x, -2.3)
	print("   hauteurs : départ (z %.0f) %.2f m, pied (z %.1f) %.2f m, contre le mur %.2f m, chemin de ronde 9 m" % [-float(r["depart_m"]), depart, z_pied, pied, contre_le_mur])
	_verifier(9.0 - pied > 6.0 and pied >= contre_le_mur - 1.0, "du rempart, on domine le pied du pan de %.1f m, et le pied est au sol, devant le mur" % (9.0 - pied))
	var course: float = _nuit.suite.mine._course_s()
	_verifier(course >= 9.0, "un porteur met %.1f s du départ au pied : le temps de tirer" % course)


## L'heure de la brèche, ou -1. [param tirer] : abattre le k-ième porteur sorti ?
func _une_nuit(nom: String, tirer: Callable) -> float:
	print("-- %s --" % nom)
	_lignes.clear()
	_nuit.reglages["suite"]["mine"]["porteurs"]["lachee"]["saute_part"] = 0.0
	_nuit.aller_au_moment(PackedStringArray(["mine"]))
	_nuit.reglages["debout_max"] = 0
	var mine: Node3D = _nuit.suite.mine
	var vus := {}  # porteur -> son rang
	var repere_vu := false
	var fissures_vues := 0
	var plus_de_porteurs := 0
	var chute := -1.0
	Engine.time_scale = VITE
	for i in 60 * 400:
		await _images(1)
		_nuit.suite.cible_salle.pv = _nuit.suite.cible_salle.pv_max
		var en_course: Array = mine.porteurs()
		plus_de_porteurs = maxi(plus_de_porteurs, en_course.size())
		for porteur: CharacterBody3D in en_course:
			if not vus.has(porteur):
				vus[porteur] = vus.size()
				if vus.size() == 1:
					var lueurs := porteur.find_children("*", "OmniLight3D", true, false).size()
					_verifier(lueurs > 0, "sa charge a une lueur, on le voit venir dans la nuit")
					print("   premier porteur : x %.1f y %.2f z %.1f, le sol sous lui %.2f m" % [porteur.global_position.x, porteur.global_position.y, porteur.global_position.z, _nuit.hauteur(porteur.global_position.x, porteur.global_position.z)])
			# à mi-chemin, à portée d'arc du rempart
			if porteur.global_position.z > -22.0 and tirer.call(vus[porteur]):
				Mission.blesser(porteur, 100000000, "essai", "une flèche d'essai")
		repere_vu = repere_vu or get_nodes_in_group("but_histoire").any(func(n: Node) -> bool: return n.name == "RepereDeLaMine")
		fissures_vues = maxi(fissures_vues, mine._fissures.filter(func(f: Decal) -> bool: return f.visible).size())
		if _nuit.suite.mur_tombe:
			chute = _nuit.heure
			break
	Engine.time_scale = 1.0
	await _images(2)
	_verifier(chute > 0.0, "le mur tombe à %s" % _en_clair(chute))
	_verifier(_a_dit("cri des défenseurs : « La mine ! Tirez sur les porteurs ! »") == 1, "les défenseurs crient, une fois")
	_verifier(repere_vu, "un repère sur la minimap, au pied du pan")
	_verifier(_a_dit("un porteur de la mine sort") == mine.sortis and mine.sortis > 0, "chaque porteur sorti est au journal (%d)" % mine.sortis)
	_verifier(_a_dit("un porteur arrive au pied du pan") == mine.arrives, "chaque porteur arrivé aussi (%d)" % mine.arrives)
	_verifier(_a_dit("un porteur tué") == mine.tues, "chaque porteur tué aussi, avec son retard (%d, %.0f s)" % [mine.tues, mine.retard_gagne])
	_verifier(_a_dit("la brèche s'ouvre à") == 1 and _a_dit("le mur tombe : ") == 1, "l'heure de la brèche est écrite, et pourquoi")
	for l in _lignes.filter(func(x: String) -> bool: return "le mur tombe : " in x):
		print("   ", l)
	_verifier(fissures_vues == mini(mine.charges, mine._fissures.size()), "chaque charge posée fend le mur (%d fissure(s))" % fissures_vues)
	_verifier(plus_de_porteurs >= 2 or mine.vagues <= 1, "il en vient de plus en plus : jusqu'à %d à la fois, %d vague(s)" % [plus_de_porteurs, mine.vagues])
	_verifier(mine.porteurs().is_empty(), "le mur tombé, plus personne ne court")
	for l in _lignes.filter(func(x: String) -> bool: return "mine :" in x and ("vague" in x or "brèche s'ouvre" in x)):
		print("   ", l)
	return chute


# Un porteur abattu à côté d'un des leurs : sa charge saute et le blesse.
func _la_charge_lachee() -> void:
	print("-- La charge lâchée --")
	_lignes.clear()
	var lachee: Dictionary = _nuit.reglages["suite"]["mine"]["porteurs"]["lachee"]
	lachee["saute_part"] = 1.0
	_nuit.aller_au_moment(PackedStringArray(["mine"]))
	_nuit.reglages["debout_max"] = 0
	var mine: Node3D = _nuit.suite.mine
	var porteur: CharacterBody3D = null
	for i in 60 * 20:
		await _images(1)
		if not mine.porteurs().is_empty():
			porteur = mine.porteurs()[0]
			if porteur.global_position.z > -30.0:
				break
	_verifier(porteur != null, "un porteur court")
	if porteur == null:
		return
	var voisin: CharacterBody3D = _nuit.creer_un_soldat(porteur.global_position + Vector3(1.5, 0, 0), "essai, à côté du porteur")
	voisin.set_physics_process(false)
	var avant: int = voisin.personnage.obtenir_pv()
	Mission.blesser(porteur, 100000000, "essai", "une flèche d'essai")
	await _images(60 * 5)
	_verifier(_a_dit("charge lâchée, la mèche brûle encore") == 1 and _a_dit("une charge lâchée saute") == 1, "sa charge tombe, puis saute")
	_verifier(not is_instance_valid(voisin) or voisin.personnage.obtenir_pv() < avant, "elle blesse un des leurs")
	lachee["saute_part"] = 0.6


func _en_clair(h: float) -> String:
	return "-" if h < 0.0 else "%d:%02d" % [int(h) / 60, int(h) % 60]
