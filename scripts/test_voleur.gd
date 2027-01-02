extends SceneTree
## =============================================================================
## test_voleur.gd — Le gobelin voleur : ce qu'il prend, sa fuite, et ce qu'on récupère
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_voleur.gd
## Un objet volé existe toujours une fois, et une seule : _total() le compte partout où
## il peut être. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Butin := preload("res://scripts/butin.gd")
const Kill := preload("res://scripts/commande_kill.gd")
const Larcin := preload("res://scripts/larcin.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Voleur := preload("res://scripts/voleur.gd")
const PARTIE := "user://test_voleur.json"
const COINCE_PERMIS_S := 2.0
## Ses murs et 15 m autour, et 21 m devant (x, z).
const FORTERESSE := Rect2(39.0, -51.0, 102.0, 102.0)

var _heros: CharacterBody3D
var _joueur: Node
var _auto: Node
var _venue: Node      # gobelin_voleur.gd
var _debug: Node
var _journal: Node
var _fin: Array = []  # ["tue" ou autre, prise] du dernier voleur
var _echecs := 0
var _cher: String
var _moins_cher: String


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	_auto.actif = false
	_effacer()
	_ouvrir_le_journal()
	await _tester_les_autres_cartes()
	print("-- Carte d'essai --")
	await _ouvrir("essai")
	_cher = Butin.cle("cuirasse", "epique", 20, "force")
	_moins_cher = Butin.cle("casque", "rare", 20, "force")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_tester_ce_qui_se_vole()
	await _tester_les_terriers()
	await _tester_le_vol()
	await _tester_vol_manque()
	await _tester_sa_vitesse()
	await _tester_tue()
	await _tester_tue_les_mains_vides()
	await _tester_autres_morts()
	await _tester_objet_en_plus()
	await _tester_sac_plein()
	await _tester_etourdi()
	await _tester_la_fuite()
	await _tester_bloque_vers_le_dernier()
	await _tester_les_vagues()
	await _tester_l_or()
	await _tester_quitter_pendant_la_fuite()
	await _tester_mort_du_heros()
	_tester_le_journal()
	_effacer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _effacer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(PARTIE.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_heros = current_scene.get_node("Player")
	_heros.collision_mask &= ~Calques.DOME
	_venue = get_first_node_in_group("gobelin_voleur")
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var navigation := Navigation.pour(current_scene)
	await _attendre(func() -> bool: return navigation.est_prete(), 60.0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


# Les secondes passées avant que la condition soit vraie, ou -1.
func _attendre(condition: Callable, secondes: float) -> float:
	for i in int(secondes * 60.0):
		if condition.call():
			return i / 60.0
		await physics_frame
	return -1.0


# Combien de fois cet objet existe, partout où il peut être.
func _total(cle: String) -> int:
	var n: int = _joueur.inventaire.compter(cle) + _auto.coffre.compter(cle)
	for porte: String in _joueur.personnage.equipement.vers_dictionnaire().values():
		n += int(porte == cle)
	for pile: Dictionary in _auto.au_sol:
		n += int(pile["quantite"]) if pile["cle"] == cle else 0
	for vente: Dictionary in _joueur.marchand.rachats:
		n += int(vente["quantite"]) if vente["cle"] == cle else 0
	return n + (_joueur.larcin.quantite if _joueur.larcin.cle == cle else 0)


# Un sac avec juste ces objets, et un voleur neuf devant le héros.
func _neuf(objets: Array) -> CharacterBody3D:
	if is_instance_valid(_venue.voleur):
		_venue.voleur.congedier()
	for ancien in get_nodes_in_group("voleurs"):
		ancien.free()
	_joueur.larcin.perdre()
	_joueur.inventaire.vider()
	_joueur.marchand.rachats.clear()
	_joueur.personnage.restaurer_tout()
	for cle: String in objets:
		_joueur.inventaire.ramasser(cle)
	_fin = []
	# Tant que le héros est protégé (l'ouverture de la carte, retour_sur.gd), le voleur renonce.
	await _attendre(func() -> bool: return not _joueur.personnage.repit, 10.0)
	var voleur: CharacterBody3D = _venue.envoyer()
	if voleur != null:
		voleur.fini.connect(func(comment: String, prise: Dictionary) -> void: _fin = [comment, prise])
	await _images(2)
	return voleur


func _jusqu_au_vol(voleur: CharacterBody3D) -> float:
	return await _attendre(func() -> bool: return voleur.phase == Voleur.Phase.FUITE, 25.0)


# --- Les épreuves -------------------------------------------------------------------

func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("gobelin_voleur") and _venue == null
			and get_nodes_in_group("terriers").is_empty() and get_nodes_in_group("voleurs").is_empty(),
			"%s : ni voleur, ni terrier" % Cartes.CARTES[carte]["nom"])
		_verifier(not _joueur.vers_dictionnaire().has("larcin"), "%s : la sauvegarde n'a rien de plus" % Cartes.CARTES[carte]["nom"])


func _tester_ce_qui_se_vole() -> void:
	print("-- Ce qui se vole --")
	var sac: Inventaire = _joueur.inventaire
	sac.vider()
	sac.gagner_pieces(5000)
	_verifier(Larcin.le_plus_cher(_joueur, "rare") == "", "de l'or seulement : rien à voler")
	var commun := Butin.cle("cuirasse", "commun", 60)
	for cle: String in [commun, _moins_cher, _cher, "hache_bucheron", "potion_vie"]:
		sac.ramasser(cle)
	_verifier(Larcin.le_plus_cher(_joueur, "rare") == _cher, "le plus cher du sac : %s" % Larcin.le_plus_cher(_joueur, "rare"))
	sac.proteger(_cher)
	_verifier(Larcin.le_plus_cher(_joueur, "rare") == _moins_cher, "verrouillé par le cadenas : il prend le suivant")
	sac.proteger(_moins_cher)
	_verifier(Larcin.le_plus_cher(_joueur, "rare") == "", "tout verrouillé : rien, ni l'outil, ni le commun")
	sac.proteger(_cher, false)
	sac.proteger(_moins_cher, false)
	_joueur.equiper("torse", _cher)
	_verifier(Larcin.le_plus_cher(_joueur, "rare") == _moins_cher and _total(_cher) == 1, "porté sur soi : il prend le suivant")
	_joueur.larcin.prendre(_joueur, _moins_cher)
	_verifier(not _joueur.larcin.prendre(_joueur, commun) and _total(_moins_cher) == 1 and sac.possede(commun),
		"un seul larcin à la fois")
	_verifier(sac.pieces == 5000, "l'or n'est jamais touché")
	_joueur.larcin.rendre(_joueur)
	var encore: Dictionary = _joueur.larcin.rendre(_joueur)
	_verifier(encore["cle"] == "" and _total(_moins_cher) == 1, "rendu deux fois : la seconde ne donne rien")
	_joueur.desequiper("torse")


func _tester_les_terriers() -> void:
	print("-- Les terriers --")
	var navigation := Navigation.pour(current_scene)
	var tous: Array[Vector3] = _venue.terriers
	_verifier(tous.size() >= 5 and get_nodes_in_group("terriers").size() == tous.size(), "%d terriers" % tous.size())
	for terrier in tous:
		var gene := _ce_qui_gene(terrier)
		if gene == "" and not (navigation.mene_a(_heros.global_position, terrier) and navigation.mene_a(terrier, _heros.global_position)):
			gene = "aucun chemin avec le départ"
		_verifier(gene == "", "terrier en (%.0f ; %.0f) : %s" % [terrier.x, terrier.z, gene if gene != "" else "bien placé"])


# Au sec, à plat, sans rocher ni arbre, et loin de la forteresse : ses portes et les murs que
# les éléphants chargent veulent 15 m libres.
func _ce_qui_gene(ici: Vector3) -> String:
	if FORTERESSE.has_point(Vector2(ici.x, ici.z)):
		return "dans la forteresse, ou devant ses portes"
	var hauteurs: Array[float] = []
	for rayon: float in [1.0, 2.0, 3.0]:
		for i in 8:
			var bord := ici + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * rayon
			var y: Variant = PlaceDeCombat.terrain(current_scene, bord + Vector3.UP * 4.0)
			if y == null:
				return "au bord du monde"
			hauteurs.append(y)
	if hauteurs.min() < PlaceDeCombat.NIVEAU_EAU + 0.4:
		return "dans l'eau"
	if hauteurs.max() - hauteurs.min() > 1.1:  # sur 6 m ; il suit une pente douce
		return "sur une pente raide ou un rocher"
	var autour := PhysicsShapeQueryParameters3D.new()
	autour.shape = CylinderShape3D.new()
	autour.shape.radius = 3.0
	autour.transform.origin = Vector3(ici.x, hauteurs.max() + 1.2, ici.z)
	autour.collision_mask = Calques.OBSTACLES
	for touche in current_scene.get_world_3d().direct_space_state.intersect_shape(autour, 8):
		if not touche["collider"] is CharacterBody3D:
			return "contre %s" % touche["collider"].name
	return ""


func _tester_le_vol() -> void:
	print("-- Le vol --")
	var voleur := await _neuf([_moins_cher, _cher])
	_verifier(voleur != null, "il trouve où apparaître")
	var loin := voleur.global_position.distance_to(_heros.global_position)
	_verifier(loin > 12.0 and loin < 22.0, "il apparaît à %.0f m" % loin)
	var pieces: int = _joueur.inventaire.pieces
	var pv: int = _joueur.personnage.obtenir_pv()
	var ici := voleur.global_position
	await _images(120)
	_verifier(voleur.phase == Voleur.Phase.GUETTE and voleur.global_position.distance_to(ici) < 0.3, "il guette d'abord, sans bouger")
	var vol := await _jusqu_au_vol(voleur)
	_verifier(vol > 0.0 and voleur.emporte() and _joueur.larcin.cle == _cher, "il vole le plus cher : %s" % _joueur.larcin.cle)
	_verifier(not _joueur.inventaire.possede(_cher) and _joueur.inventaire.possede(_moins_cher) and _total(_cher) == 1,
		"un seul objet quitte le sac, et il n'existe qu'une fois")
	_verifier(_joueur.inventaire.pieces == pieces and _joueur.personnage.obtenir_pv() == pv, "ni or, ni blessure")
	await _images(60)
	var sac: Node = voleur.get_node("Signes")._sac
	_verifier(sac != null and sac.is_inside_tree(), "le sac est sur son dos")
	var minimap: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	var la := voleur.global_position
	voleur.global_position += Vector3(300, 0, 0)
	var siens: Array = minimap.reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "voleur")
	_verifier(siens.size() == 1 and minimap._zone_visible().has_point(siens[0]["monde"]), "la minimap le garde à son bord, même à 300 m")
	voleur.global_position = la


func _tester_vol_manque() -> void:
	print("-- Le bouclier et le dash --")
	for geste: String in ["_bouclier", "_dash_restant"]:
		var voleur := await _neuf([_cher])
		var combat: Node = _heros.get_node("CombatJoueur")
		var manque := [false]
		voleur.a_manque.connect(func() -> void: manque[0] = true)
		combat._blocage = Catalogue.obtenir_capacite("blocage")  # celle qui tient le bouclier levé
		await _attendre(func() -> bool:
			combat.set(geste, 0.5)
			_heros.velocity = Vector3.ZERO
			return voleur.phase == Voleur.Phase.FUITE, 25.0)
		combat.set(geste, 0.0)
		_verifier(manque[0] and _joueur.inventaire.possede(_cher) and not voleur.emporte(), "%s : vol manqué, rien de pris" % geste)
		var duree := await _attendre(func() -> bool: return not _fin.is_empty(), 25.0)
		_verifier(duree > 0.0 and _fin[0] == "bredouille" and _total(_cher) == 1, "il repart les mains vides après %.0f s" % duree)
		_verifier(_joueur.marchand.rachats.is_empty(), "rien chez Gaspard")


# Le héros vient au bord du corps, et le fouille comme avec la touche F.
func _fouiller(corps: CharacterBody3D) -> bool:
	var ici := _heros.global_position
	_heros.global_position = corps.global_position + Vector3(0.6, 0.1, 0.0)
	var pris: bool = current_scene.get_node("ButinJoueur").fouiller(corps)
	_heros.global_position = ici
	return pris


# Un voleur tué pendant sa fuite, avec l'objet, au corps encore plein.
func _tue_en_fuite(tuer := Callable()) -> CharacterBody3D:
	var voleur := await _neuf([_cher])
	voleur._reglages = voleur._reglages.duplicate(true)
	voleur._reglages["prime"]["objet_en_plus"] = 0.0
	await _jusqu_au_vol(voleur)
	await _images(60)
	if tuer.is_valid():
		tuer.call(voleur)
	else:
		voleur.subir_degats(voleur.pv_max * 2)
		voleur.subir_degats(voleur.pv_max * 2)
	await _images(3)
	return voleur


func _tester_sa_vitesse() -> void:
	print("-- Sa vitesse --")
	var allure: float = _heros.vitesse
	var fuite: Dictionary = Catalogue.reglages_voleur()["fuite"]
	_verifier(is_equal_approx(float(Catalogue.reglages_voleur()["approche_m_s"]), 6.3), "il approche à 6,3 m/s")
	var voleur := await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	await _images(90)
	var duree := float(fuite["duree_s"])
	_verifier(voleur.vitesse < allure * 0.6 and absf(voleur.vitesse - allure * voleur.allure(voleur.fuite_s / duree)) < 0.1,
		"au départ, il fuit à %.1f m/s, le héros court à %.1f : on le rattrape" % [voleur.vitesse, allure])
	var courbe: Array[float] = []
	for i in 21:
		courbe.append(voleur.allure(i / 20.0))
	var a_coups: Array = range(20).filter(func(i: int) -> bool: return courbe[i + 1] < courbe[i] or courbe[i + 1] - courbe[i] > 0.08)
	_verifier(is_equal_approx(courbe[0], float(fuite["vitesse_depart"])) and is_equal_approx(courbe[20], float(fuite["vitesse_fin"]))
		and a_coups.is_empty(), "sa vitesse monte sans à-coup, de %.2f à %.2f fois le héros %s" % [courbe[0], courbe[20], a_coups])
	var lent: float = voleur.intervalle_des_pas()
	voleur.fuite_s = duree * 0.95
	_verifier(voleur.intervalle_des_pas() < lent, "ses pas s'accélèrent : %.2f s entre deux au départ, %.2f à la fin" % [lent, voleur.intervalle_des_pas()])
	voleur.fuite_s = 1.5


func _tester_tue() -> void:
	print("-- Tué pendant sa fuite : on fouille son corps --")
	var bourses: int = _joueur.inventaire.pieces
	var corps := await _tue_en_fuite()
	_verifier(_fin.size() == 2 and _fin[0] == "tue" and _joueur.inventaire.compter(_cher) == 0 and _total(_cher) == 1,
		"tué deux fois : rien ne va seul dans le sac, l'objet attend sur le corps")
	_verifier(_joueur.inventaire.pieces == bourses, "sa bourse non plus")
	var signe := corps.get_node_or_null("SigneButin")
	_verifier(signe != null and signe.has_node("Nom") and signe.get_node("Nom").text == Butin.nom(_cher)
		and ("reprendre " + Butin.nom(_cher)) in signe.get_node("Invite").text, "au-dessus du corps, le nom et le niveau de l'objet volé : %s" % Butin.nom(_cher))
	var nom: Label3D = signe.get_node("Nom")
	_verifier(nom.visibility_range_end > 0.0 and nom.visibility_range_end <= 20.0
		and nom.font_size == signe.get_node("Invite").font_size, "discret : la taille de l'invite, et caché au-delà de 20 m")
	var minimap: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	_verifier(minimap.reperes().any(func(r: Dictionary) -> bool: return r["genre"] == "voleur"), "la minimap montre où il est")
	_venue._corps[corps] = 0.1
	await _images(120)
	_verifier(is_instance_valid(corps) and corps.garde_l_objet_vole(), "le corps ne disparaît pas tant que l'objet y est")
	_verifier(_venue.envoyer() == null, "pas de second voleur avant la fouille")
	_verifier(_fouiller(corps) and _joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1 and _joueur.larcin.est_vide(),
		"fouillé : l'objet revient, le même, une fois")
	var gagne: int = _joueur.inventaire.pieces - bourses
	_verifier(gagne >= 150 and gagne <= 400, "avec sa bourse : %d cuivre" % gagne)
	_verifier(not _fouiller(corps) and _total(_cher) == 1 and _joueur.inventaire.pieces == bourses + gagne, "fouillé deux fois : rien de plus")
	var numero := corps.get_instance_id()
	await _attendre(func() -> bool: return not is_instance_id_valid(numero), 15.0)
	_verifier(not is_instance_id_valid(numero), "vide, le corps s'en va")


func _tester_tue_les_mains_vides() -> void:
	print("-- Tué sans avoir rien volé --")
	for cas: String in ["avant le vol", "sac sans rien de précieux"]:
		var voleur := await _neuf([_cher] if cas == "avant le vol" else [])
		if cas != "avant le vol":
			await _jusqu_au_vol(voleur)
		voleur.subir_degats(voleur.pv_max * 2)
		await _images(3)
		var avant: int = _joueur.inventaire.pieces
		_verifier(voleur.butin.get("id", "") == Butin.MONNAIE and not voleur.garde_l_objet_vole() and voleur.has_node("SigneButin"),
			"%s : sa bourse est sur son corps" % cas)
		_verifier(_fouiller(voleur) and _joueur.inventaire.pieces - avant >= 150 and _joueur.inventaire.pieces - avant <= 400,
			"%s : fouillée, %d cuivre" % [cas, _joueur.inventaire.pieces - avant])
		_verifier(_total(_cher) == (1 if cas == "avant le vol" else 0), "%s : rien ne change dans le sac" % cas)


# Un allié et un piège passent tous par subir_degats(), sans que le héros y soit pour rien.
func _tester_autres_morts() -> void:
	print("-- Tué par /kill, ou loin du héros --")
	var kill := func(voleur: CharacterBody3D) -> void:
		_heros.global_position = voleur.global_position + Vector3(2.0, 0.1, 0.0)
		print("        /kill : ", Kill.executer(self))
	var ailleurs := func(voleur: CharacterBody3D) -> void:
		_heros.global_position += Vector3(0.0, 0.0, 30.0)
		voleur.subir_degats(voleur.personnage.obtenir_pv())
	var ici := _heros.global_position
	for cas: Array in [["/kill", kill], ["un allié ou un piège", ailleurs]]:
		var corps := await _tue_en_fuite(cas[1])
		_heros.global_position = ici
		_heros.velocity = Vector3.ZERO
		_verifier(not corps.est_vivant() and corps.garde_l_objet_vole() and _total(_cher) == 1, "%s : l'objet attend sur le corps" % cas[0])
		_verifier(_fouiller(corps) and _joueur.inventaire.compter(_cher) == 1, "%s : il se reprend" % cas[0])


func _tester_objet_en_plus() -> void:
	print("-- L'objet en plus --")
	var voleur := await _neuf([_cher])
	voleur._reglages = voleur._reglages.duplicate(true)
	voleur._reglages["prime"]["objet_en_plus"] = 1.0
	await _jusqu_au_vol(voleur)
	if GainsFixes.actif():
		_joueur.gains_fixes.clear()  # sans hasard : sa pièce revient, comme pour un nouveau héros
	voleur.subir_degats(voleur.pv_max * 2)
	await _images(3)
	if GainsFixes.actif():  # sans hasard : rien de tiré en plus, la pièce fixe du voleur
		var fixe: Array = GainsFixes.reglages()["sources"]["ennemi:" + str(voleur.donnees["id"])]["objets"]
		# Ses os viennent après, avec les métiers (equarrisseur.gd) : ils ne sont pas tirés non plus.
		var autres: Array = voleur.autres_butins.filter(func(b: Dictionary) -> bool: return not b.has("os_d_un_mort"))
		_verifier(voleur.butin.has(Larcin.VOLE) and autres.size() == fixe.size()
			and autres[0]["id"] == fixe[0]["objet"], "sans hasard : l'objet volé d'abord, puis sa pièce fixe %s" % [voleur.autres_butins])
		return
	_verifier(voleur.butin.has(Larcin.VOLE) and voleur.autres_butins.size() == 1 and voleur.autres_butins[0]["rarete"] == "epique",
		"l'objet volé d'abord, puis un objet épique en plus")
	var avant: int = _joueur.inventaire.vers_dictionnaire().size()
	_verifier(_fouiller(voleur) and _joueur.inventaire.compter(_cher) >= 1 and voleur.butin.is_empty()
		and _joueur.inventaire.vers_dictionnaire().size() > avant, "une seule fouille prend tout")


func _tester_sac_plein() -> void:
	print("-- Sac plein au moment de fouiller --")
	var corps := await _tue_en_fuite()
	while _joueur.inventaire.ramasser(Butin.cle("casque", "commun", 1)):
		pass
	var pieces: int = _joueur.inventaire.pieces
	_verifier(not _fouiller(corps) and corps.garde_l_objet_vole() and _total(_cher) == 1, "sac plein : l'objet reste sur le corps")
	_verifier(_joueur.inventaire.pieces - pieces >= 150, "sa bourse vient quand même")
	pieces = _joueur.inventaire.pieces
	_verifier(not _fouiller(corps) and _joueur.inventaire.pieces == pieces, "et une seule fois")
	_joueur.inventaire.retirer(Butin.cle("casque", "commun", 1))
	_verifier(_fouiller(corps) and _joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1, "une place libre : repris, une fois")


func _tester_etourdi() -> void:
	print("-- Étourdi --")
	var voleur := await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	await _images(60)
	Controles.de(voleur).etourdir(1.0)
	await _images(5)
	var ici := voleur.global_position
	await _images(30)
	_verifier(voleur.global_position.distance_to(ici) < 0.5, "étourdi, il s'arrête : on le rattrape")
	await _images(60)
	_verifier(voleur.global_position.distance_to(ici) > 2.0, "puis il repart")


# Le héros ne bouge pas : il va au bout de son temps, d'où qu'il parte.
func _tester_la_fuite() -> void:
	print("-- La fuite --")
	var navigation := Navigation.pour(current_scene)
	var departs: Array[Vector3] = [_heros.global_position]
	for terrier: Vector3 in _venue.terriers:
		departs.append(navigation.point_praticable(terrier + Vector3(9, 0, 5)))
	for depart in departs:
		_heros.global_position = depart + Vector3.UP * 0.1
		_heros.velocity = Vector3.ZERO
		await _images(20)
		var voleur := await _neuf([_cher])
		if voleur == null:
			print("        (%s : pas de place où apparaître)" % depart.round())
			continue
		if await _jusqu_au_vol(voleur) < 0.0 or not voleur.emporte():
			_verifier(false, "depuis %s : il n'atteint pas le héros" % depart.round())
			continue
		var duree := await _attendre(func() -> bool: return not _fin.is_empty(), 60.0)
		_verifier(duree > 15.0 and duree <= 40.5 and _fin[0] == "echappe" and voleur.coince_max_s <= COINCE_PERMIS_S,
			"depuis %s : échappé en %.0f s, coincé %.1f s au total, %.1f d'affilée" % [
				depart.round(), duree, voleur.coince_s, voleur.coince_max_s])
		var ventes: Array = _joueur.marchand.rachats
		var prix := Marchand.prix_achat(_cher)
		_verifier(ventes.size() == 1 and ventes[0]["cle"] == _cher and ventes[0]["prix"] == roundi(prix * 0.5) and _total(_cher) == 1,
			"Gaspard le revend à moitié prix, une seule fois : %s sur %d" % [ventes, prix])
		_verifier(Marchand.prix_rachat(_cher) <= ventes[0]["prix"], "le racheter puis le revendre ne rapporte rien")
	_heros.global_position = departs[0]


## Bloqué sur le chemin de son dernier terrier, il en choisit un autre : il ne disparaît pas sur
## place, avec ce qu'il a pris. Fabriqué : on lui fait croire qu'il n'avance plus.
func _tester_bloque_vers_le_dernier() -> void:
	print("\n-- Bloqué vers son dernier terrier --")
	var voleur := await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	await _images(60)
	voleur._dernier = true
	voleur._depuis_coince = Voleur.CHANGE_DE_TERRIER_S - Voleur.RELEVE_S
	voleur._releve = voleur.global_position
	voleur._releve_dans = 0.0
	await _images(3)
	_verifier(is_instance_valid(voleur) and voleur.phase == Voleur.Phase.FUITE and _fin.is_empty(),
		"bloqué vers son dernier terrier : il fuit toujours")
	_verifier(is_instance_valid(voleur) and voleur._but != Vector3.INF, "il en a choisi un autre")
	if is_instance_valid(voleur):
		voleur.congedier()
		await _images(3)


func _tester_les_vagues() -> void:
	print("-- Dans les vagues --")
	await _neuf([_cher])
	_venue.voleur.congedier()
	var vagues := get_first_node_in_group("vagues")
	_venue._reglages = _venue._reglages.duplicate(true)
	_venue._reglages["part_des_vagues"] = 1.0
	_venue._reglages["arrive_apres_s"] = [0.5, 0.5]
	vagues.numero = 3
	vagues.vague_preparee.emit(3, ["squelette_guerrier", "necromancien"])
	vagues.vague_commencee.emit(3)
	_verifier(await _attendre(func() -> bool: return _venue.voleur != null, 2.0) < 0.0, "avec le nécromancien : il ne vient pas")
	vagues.vague_preparee.emit(1, ["squelette_guerrier"])
	vagues.vague_commencee.emit(1)
	_verifier(await _attendre(func() -> bool: return _venue.voleur != null, 2.0) < 0.0, "vague 1 : trop tôt")
	vagues.vague_preparee.emit(3, ["squelette_guerrier"])
	vagues.vague_commencee.emit(3)
	_verifier(await _attendre(func() -> bool: return _venue.voleur != null, 3.0) >= 0.0, "vague 3 : il arrive")
	_verifier(not vagues._retenues.is_empty() and not _venue.voleur in vagues.ennemis_vivants(),
		"la vague l'attend pour finir, sans le compter parmi les siens")
	await _jusqu_au_vol(_venue.voleur)
	_verifier(_joueur.larcin.cle == _cher, "volé en pleine vague")
	vagues.arreter()
	await _images(3)
	_verifier(_venue.voleur == null and _joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1
		and vagues._retenues.is_empty(), "série arrêtée : il s'en va et rend l'objet")
	_joueur.inventaire.vider()
	vagues.numero = 3
	vagues.vague_preparee.emit(3, ["squelette_guerrier"])
	vagues.vague_commencee.emit(3)
	_verifier(await _attendre(func() -> bool: return _venue.voleur != null, 2.0) < 0.0, "sac sans rien de précieux : il ne vient pas")
	vagues.arreter()
	var venues := 0
	_venue._reglages["part_des_vagues"] = 0.25
	for i in 400:
		vagues.vague_commencee.emit(3)
		venues += int(_venue._arrive_dans > 0.0)
	_venue._arrive_dans = -1.0
	_verifier(venues > 70 and venues < 130, "une vague sur quatre : %d sur 400" % venues)


func _tester_l_or() -> void:
	print("-- Le réglage « or » --")
	var voleur := await _neuf([_cher])
	voleur._reglages = voleur._reglages.duplicate(true)
	voleur._reglages["prend"] = "or"
	_joueur.inventaire.pieces = 1000
	await _jusqu_au_vol(voleur)
	_verifier(_joueur.inventaire.pieces == 800 and _joueur.larcin.pieces == 200 and _joueur.inventaire.possede(_cher),
		"un cinquième de la bourse, aucun objet")
	voleur.subir_degats(voleur.pv_max * 2)
	await _images(3)
	_verifier(_joueur.inventaire.pieces == 800 and voleur.garde_l_objet_vole(), "tué : l'or attend sur son corps")
	_verifier(_fouiller(voleur) and _joueur.inventaire.pieces >= 1150 and _joueur.larcin.est_vide(), "fouillé, il le rend, avec sa bourse")


# --- Quitter pendant la fuite --------------------------------------------------------

func _tester_quitter_pendant_la_fuite() -> void:
	print("-- Quitter pendant la fuite --")
	_auto.chemin = PARTIE
	_auto.chemin_carnet = ""
	_auto.demarrer()
	await _ouvrir("essai")
	var voleur := await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	await _images(3)
	var pendant := FileAccess.get_file_as_string(PARTIE)
	var ecrit: Dictionary = JSON.parse_string(pendant)["partie"]["joueur"]
	_verifier(ecrit.get("larcin", {}).get("cle", "") == _cher and not ecrit["inventaire"].has(_cher),
		"le vol est écrit tout de suite")

	# 1. Quitté proprement, puis relancé.
	_auto.conclure()
	await _relancer()
	_verifier(_joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1 and _joueur.larcin.est_vide(),
		"quitté puis relancé : l'objet est au sac, une seule fois")
	_verifier(get_nodes_in_group("voleurs").is_empty(), "et le voleur n'est plus là")

	# 2. Quitté et relancé encore : rien ne s'ajoute.
	_auto.conclure()
	await _relancer()
	_verifier(_total(_cher) == 1, "relancé une deuxième fois : toujours un seul")

	# 3. Jeu coupé net pendant la fuite : le même fichier est relu deux fois de suite.
	for i in 2:
		_remettre(pendant)
		await _relancer()
		_verifier(_total(_cher) == 1 and _joueur.larcin.est_vide(), "coupé net, relu %d fois : un seul" % (i + 1))

	# 4. Rendu au chargement, vendu à Gaspard, puis quitté : pas de deuxième.
	_joueur.marchand.vendre(_cher, _joueur.inventaire)
	_auto.conclure()
	await _relancer()
	_verifier(_total(_cher) == 1 and not _joueur.inventaire.possede(_cher), "rendu, vendu, relancé : il est chez Gaspard et nulle part ailleurs")

	# 5. Rendu, mis au coffre, quitté : pas de deuxième.
	_remettre(pendant)
	await _relancer()
	_joueur.inventaire.retirer(_cher)
	_auto.coffre.ramasser(_cher)
	_auto.conclure()
	await _relancer()
	_verifier(_auto.coffre.compter(_cher) == 1 and _total(_cher) == 1, "rendu, mis au coffre, relancé : un seul, au coffre")
	_auto.coffre.retirer(_cher)

	# 6. Échappé, puis quitté : à racheter, et pas rendu en plus.
	voleur = await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	voleur._disparaitre()
	await _images(3)
	_auto.conclure()
	await _relancer()
	_verifier(_joueur.marchand.rachats.size() == 1 and not _joueur.inventaire.possede(_cher) and _total(_cher) == 1,
		"échappé puis relancé : à racheter chez Gaspard, pas rendu en plus")

	# 7. Volé, le reste du sac rempli, puis quitté : rien ne se perd.
	voleur = await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	while _joueur.inventaire.ramasser(Butin.cle("casque", "commun", 1)):
		pass
	_auto.conclure()
	await _relancer()
	_verifier(_total(_cher) == 1 and _joueur.marchand.rachats.any(func(v: Dictionary) -> bool:
		return v["cle"] == _cher and v["prix"] == 0), "sac plein au chargement : gratuit chez Gaspard, un seul")

	# 8. Tué, pas encore fouillé, puis quitté : l'objet et la bourse reviennent, une fois.
	voleur = await _tue_en_fuite()
	var bourse: int = _joueur.larcin.pieces
	var avant: int = _joueur.inventaire.pieces
	_auto.conclure()
	await _relancer()
	_verifier(_joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1 and _joueur.larcin.est_vide()
		and _joueur.inventaire.pieces == avant + bourse and bourse >= 150,
		"tué mais pas fouillé, quitté puis relancé : l'objet au sac et %d cuivre" % bourse)

	# 9. Fouillé, puis quitté : rien de plus.
	voleur = await _tue_en_fuite()
	_fouiller(voleur)
	_auto.conclure()
	await _relancer()
	_verifier(_total(_cher) == 1, "fouillé puis relancé : un seul")

	# 10. Tué, puis le héros meurt et perd tout : ce qui attendait sur le corps lui reste.
	voleur = await _tue_en_fuite()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_verifier(_auto.perdre_la_partie(Vector3.UP), "la partie est perdue")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _relancer()
	_verifier(_joueur.inventaire.compter(_cher) == 1 and _total(_cher) == 1, "mort avant la fouille : l'objet l'attend dans son sac")

	# 11. Une note abîmée ne multiplie rien.
	var abimee: Dictionary = JSON.parse_string(pendant)
	abimee["partie"]["joueur"]["larcin"]["quantite"] = 99
	_remettre(JSON.stringify(abimee))
	await _relancer()
	_verifier(_total(_cher) == 1, "une quantité trafiquée dans le fichier : un seul")
	_auto.actif = false


func _remettre(contenu: String) -> void:
	var fichier := FileAccess.open(PARTIE, FileAccess.WRITE)
	fichier.store_string(contenu)
	fichier.close()


# Comme un nouveau lancement : plus rien en mémoire, puis le fichier relu.
func _relancer() -> void:
	_auto.actif = false  # la scène qui se ferme n'écrit pas par-dessus
	_joueur.reinitialiser()
	_auto.au_sol = []
	_auto.demarrer()
	await _ouvrir("essai")


func _tester_mort_du_heros() -> void:
	print("-- Le héros meurt pendant la fuite --")
	var voleur := await _neuf([_cher])
	await _jusqu_au_vol(voleur)
	_joueur.personnage.modifier_pv(-999999)
	await _images(3)
	_verifier(_joueur.larcin.est_vide() and _total(_cher) == 0, "ce qu'il emportait est perdu")
	var corps := await _tue_en_fuite()
	_joueur.personnage.modifier_pv(-999999)
	await _images(3)
	_verifier(corps.garde_l_objet_vole() and _total(_cher) == 1, "le voleur déjà tué : l'objet attend toujours sur son corps")
	_joueur.personnage.restaurer_tout()


# --- Le journal ----------------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_le_journal() -> void:
	print("-- Le journal --")
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for cas: Array in [
			["arrive", "\\[voleur\\] arrive : gobelin_voleur#\\d+"],
			["vole", "\\[butin\\] volé : \\S+ \\(.+\\) ×1, par gobelin_voleur#\\d+"],
			["manqué", "\\[voleur\\] .+ : vol manqué : bouclier ou dash"],
			["tué", "\\[voleur\\] .+ : tué après [\\d.]+ s de fuite"],
			["rendu", "\\[butin\\] rendu : .+ sur gobelin_voleur#\\d+"],
			["sur le corps", "\\[voleur\\] .+ : son corps porte : volé cuirasse ×1"],
			["bourse", "\\[butin\\] bourse du voleur : .+ sur gobelin_voleur#\\d+"],
			["sac plein", "\\[butin\\] sac plein : cuirasse\\S* reste"],
			["échappé", "\\[voleur\\] .+ : échappé après [\\d.]+ s de fuite"],
			["vendu", "\\[butin\\] vendu : .+ au marchand par le voleur"],
			["perdu", "\\[butin\\] perdu : .+ mort pendant la fuite"]]:
		var trouve := RegEx.create_from_string(cas[1]).search(texte)
		_verifier(trouve != null, "journal, %s : %s" % [cas[0], trouve.get_string() if trouve != null else "absent"])
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
