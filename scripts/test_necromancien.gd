extends SceneTree
## =============================================================================
## test_necromancien.gd — Le nécromancien : ses vagues, ses deux sorts, sa mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_necromancien.gd
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Butin := preload("res://scripts/butin.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Necromancien := preload("res://scripts/necromancien.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Signes := preload("res://scripts/signes_necromancien.gd")
const Renforts := preload("res://scripts/renforts_vague.gd")
const Magie := Necromancien.Magie

var _heros: CharacterBody3D
var _personnage: Personnage
var _gere: Node      # necromanciens.gd
var _vagues: Node
var _lui: CharacterBody3D
var _debug: Node
var _journal: Node
var _fins: Array = []  # [sort, abouti]
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("necromancien") and _gere == null,
			"%s : pas de nécromancien" % Cartes.CARTES[carte]["nom"])
		_verifier(range(1, 40).all(func(n: int) -> bool: return not Renforts.de_la_vague(n).has("necromancien")),
			"%s : aucune vague n'en amène" % Cartes.CARTES[carte]["nom"])
	print("-- Carte d'essai --")
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_tester_les_vagues()
	await _tester_relever()
	await _tester_rien_a_gagner()
	await _tester_limite()
	await _tester_interrompu()
	await _tester_crane()
	await _tester_sa_mort()
	await _tester_sa_place()
	await _tester_une_vraie_vague()
	await _tester_mort_du_heros()
	_tester_le_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("geants_vague", false)  # venu au hasard, il fausserait la vague
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_heros = current_scene.get_node("Player")
	_heros.collision_mask &= ~Calques.DOME
	_gere = get_first_node_in_group("necromanciens")
	_vagues = get_first_node_in_group("vagues")
	for noeud in get_nodes_in_group("postes_ennemis"):
		noeud.set_physics_process(false)
	_retirer_tous()
	var navigation := Navigation.pour(current_scene)
	await _attendre(func() -> bool: return navigation.est_prete(), 60.0)


# L'éléphant emporte ses archers avec lui : ils sont déjà partis quand vient leur tour.
func _retirer_tous() -> void:
	for ennemi: Variant in get_nodes_in_group("ennemis"):
		if is_instance_valid(ennemi):
			ennemi.free()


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


# La place libre la plus proche de [param point], dans un rayon de 3 m.
func _hors_des_arbres(point: Vector3) -> Vector3:
	var place := PhysicsShapeQueryParameters3D.new()
	place.shape = CylinderShape3D.new()
	place.shape.radius = 0.7
	place.shape.height = 1.4
	place.collision_mask = Calques.OBSTACLES
	place.exclude = [_heros.get_rid()]
	for loin: float in [0.0, 0.8, 1.5, 2.2, 3.0]:
		for i in 8:
			var ici := point + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8.0) * loin
			place.transform.origin = ici + Vector3.UP * 1.2
			if current_scene.get_world_3d().direct_space_state.intersect_shape(place, 1).is_empty():
				return ici
	return point


func _poser(id: String, ecart: Vector3) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.set_meta("poste_bulle", true)
	# Jamais dans un arbre : tué là sans avoir marché, son relevé en serait repoussé d'un mètre.
	var ici := _hors_des_arbres(_heros.global_position + ecart)
	var sol: Variant = PlaceDeCombat.terrain(current_scene, ici + Vector3.UP * 4.0)
	ennemi.position = Vector3(ici.x, sol if sol != null else ici.y, ici.z) + Vector3.UP * 0.1
	_gere.add_child(ennemi)
	ennemi.distance_detection = 10000.0
	ennemi.distance_abandon = 0.0
	return ennemi


# Un nécromancien neuf à 12 m, et des squelettes tombés à côté de lui.
func _neuf(morts: int) -> Array:
	_vagues._retirer_les_ennemis()
	_retirer_tous()
	_personnage.restaurer_tout()
	_heros.velocity = Vector3.ZERO
	_fins.clear()
	_lui = _poser("necromancien", Vector3(0, 0, -12))
	_lui.sort_fini.connect(func(sort: int, abouti: bool) -> void: _fins.append([sort, abouti]))
	if morts > 0:
		_lui._crane_dans = 99.0  # seulement la relève : le crâne a son épreuve
	var corps: Array = []
	for i in morts:
		var squelette := _poser("squelette_guerrier", Vector3(-4 + 3 * i, 0, -8))
		squelette.subir_degats(squelette.pv_max * 3)
		corps.append(squelette)
	await _images(3)
	return corps


func _releves() -> Array:
	return _gere._debout.get(_lui, []).filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())


func _incante(sort: int) -> Callable:
	return func() -> bool:
		_personnage.restaurer_tout()
		return _lui.sort == sort


# --- Les épreuves -------------------------------------------------------------------

func _tester_les_vagues() -> void:
	print("-- Ses vagues --")
	var avec: Array = []
	var bornees := true
	var places := Catalogue.obtenir_pnj("necromancien")["poids_vague"] as int
	for numero in range(1, 100):
		var renforts := Renforts.de_la_vague(numero)
		if not renforts.has("necromancien"):
			continue
		avec.append(numero)
		var sans := renforts.duplicate()
		sans.erase("necromancien")
		var prevus := 3 + numero - 1
		bornees = bornees and renforts.count("necromancien") == 1 \
			and renforts.size() + Renforts.petits(prevus, renforts) <= sans.size() + Renforts.petits(prevus, sans)
	_verifier(avec.slice(0, 8) == [6, 10, 14, 18, 22, 26, 34, 38], "il vient aux vagues %s, seul de son espèce" % [avec])
	_verifier(avec.all(func(n: int) -> bool: return Renforts.de_la_vague(n).count("squelette_golem") < 2),
		"jamais avec deux golems")
	_verifier(bornees, "la vague n'a jamais plus de monde avec lui que sans lui")
	_verifier(places == 3 and Renforts.petits(8, ["necromancien"]) == mini(5, Renforts.petits(99, ["necromancien"])),
		"il prend la place de %d petits squelettes" % places)


func _tester_relever() -> void:
	print("-- Relever --")
	var corps := await _neuf(4)
	var avant := _personnage.obtenir_niveau()
	var attente := await _attendre(_incante(Magie.RELEVER), 10.0)
	_verifier(attente > 2.0 and attente < 6.0, "il commence à relever après %.1f s" % attente)
	_verifier(_lui.lieux.size() == 3 and _lui.get_node("Signes")._zones.size() == 3, "trois corps visés, trois endroits du sol qui bougent")
	var ici := _lui.global_position
	var duree := await _attendre(func() -> bool: return not _fins.is_empty(), 5.0)
	_verifier(absf(duree - 2.0) < 0.1 and _fins == [[Magie.RELEVER, true]], "le sort se voit venir pendant %.2f s" % duree)
	_verifier(_lui.global_position.distance_to(ici) < 0.2, "il ne bouge pas en incantant")
	var debout := _releves()
	_verifier(debout.size() == 3, "%d squelettes debout" % debout.size())
	var vie: int = debout[0].pv_max
	# Un squelette neuf d'aujourd'hui : le héros a pris des niveaux depuis, la vie les suit.
	var neuf := _poser("squelette_guerrier", Vector3(20, 0, 0))
	_verifier(absf(float(vie) / neuf.pv_max - 0.5) < 0.02, "chacun a la moitié de sa vie : %d sur %d" % [vie, neuf.pv_max])
	neuf.free()
	_verifier(corps.filter(func(c: Node) -> bool: return c.has_meta(_gere.DEJA)).size() == 3
		and _gere.a_relever(_lui.global_position, 30.0).size() == 1, "un corps ne sert qu'une fois : il en reste un")
	var yeux: Array = debout[0].modele_racine.find_children("*Eyes*", "MeshInstance3D", true, false)
	_verifier(not yeux.is_empty() and yeux.all(func(y: MeshInstance3D) -> bool:
		return y.is_visible_in_tree() and y.get_active_material(0).emission == Signes.VERT),
		"ses yeux sont verts, même si son corps est réuni en un seul maillage")
	var place: Vector3 = debout[0].global_position
	var suite: Array = []
	for i in 6:
		await _images(5)
		suite.append("%s %.2f m" % [debout[0].Etat.keys()[debout[0].etat], debout[0].global_position.distance_to(place)])
	_verifier(debout[0].global_position.distance_to(place) < 0.3, "le temps de se mettre debout, il n'attaque pas : %s" % [suite])
	await _attendre(func() -> bool:
		_personnage.restaurer_tout()
		return debout[0].global_position.distance_to(_heros.global_position) < 3.0, 6.0)
	_verifier(debout[0].global_position.distance_to(_heros.global_position) < 3.0, "puis il attaque le héros")
	_verifier(_personnage.obtenir_niveau() == avant, "rien n'est gagné quand ils se relèvent")


func _tester_rien_a_gagner() -> void:
	print("-- Un relevé ne rapporte rien --")
	await _neuf(2)
	await _attendre(func() -> bool: return _incante(Magie.AUCUN).call() and not _fins.is_empty(), 12.0)
	var quetes: Dictionary = root.get_node("Joueur").quetes.vers_dictionnaire()
	var niveau := _personnage.obtenir_niveau()
	var experience := _personnage.obtenir_experience()
	var debout := _releves()
	_verifier(debout.size() == 2, "deux relevés")
	for releve: CharacterBody3D in debout:
		releve.subir_degats(releve.pv_max * 3)
	await _images(3)
	_verifier(_personnage.obtenir_niveau() == niveau and _personnage.obtenir_experience() == experience, "ni niveau, ni expérience")
	_verifier(debout.all(func(r: Node) -> bool: return r.butin.is_empty()), "ni butin")
	_verifier(root.get_node("Joueur").quetes.vers_dictionnaire() == quetes, "ni progrès de quête")
	_verifier(_gere.a_relever(_lui.global_position, 30.0).is_empty(), "et il ne se relève pas une deuxième fois")
	# Fouillé avant : il ne sert plus.
	var corps := await _neuf(1)
	corps[0].fouille = true
	_verifier(_gere.a_relever(_lui.global_position, 30.0).is_empty(), "un corps fouillé ne se relève pas")
	var golem := _poser("squelette_golem", Vector3(4, 0, -9))
	golem.subir_degats(golem.pv_max * 3)
	await _images(3)
	_verifier(_gere.a_relever(_lui.global_position, 30.0).is_empty(), "un golem est trop lourd pour lui")


func _tester_limite() -> void:
	print("-- Jamais de foule sans fin --")
	await _neuf(0)
	var maximum: int = _lui._reglages["relever"]["maximum"]
	for tour in 6:
		for i in 3:
			var squelette := _poser("squelette_guerrier", Vector3(-3 + 3 * i, 0, -8))
			squelette.subir_degats(squelette.pv_max * 3)
		_lui._relever_dans = 0.0
		_lui._crane_dans = 99.0
		var avant: int = _lui.releves
		await _attendre(func() -> bool: return _incante(Magie.AUCUN).call() and _lui.releves > avant, 6.0)
		for releve: CharacterBody3D in _releves():
			releve.subir_degats(releve.pv_max * 3)
	_verifier(_lui.releves == maximum, "%d relevés en tout, pas un de plus" % _lui.releves)


func _tester_interrompu() -> void:
	print("-- Interrompu --")
	await _neuf(3)
	await _attendre(_incante(Magie.RELEVER), 10.0)
	await _images(30)
	_lui.subir_degats(maxi(_lui.pv_max / 20, 1))
	await _images(2)
	_verifier(_lui.sort == Magie.RELEVER, "un simple coup ne l'arrête pas")
	_lui.etourdir(0.5)
	await _images(2)
	_verifier(_lui.sort == Magie.AUCUN and _fins == [[Magie.RELEVER, false]] and _releves().is_empty(), "étourdi, son sort est coupé : personne ne se relève")
	_verifier(_lui.get_node("Signes")._zones.is_empty(), "le sol se calme")
	var titube := await _attendre(func() -> bool: return not _lui.tient(), 5.0)
	_verifier(titube > 1.3 and titube < 2.6, "il titube %.1f s" % titube)
	var encore := await _attendre(_incante(Magie.RELEVER), 12.0)
	_verifier(encore + titube >= 4.9, "pas de nouvelle relève avant %.1f s" % (encore + titube))


# Une pièce peu commune de son niveau à chaque place : celui pour qui les ennemis sont réglés.
func _equiper_de_reference() -> void:
	for place: Dictionary in Catalogue.lister_emplacements():
		var mieux := {}
		for objet: Dictionary in Catalogue.lister_objets():
			if objet["emplacement"] == place["accepte"] and (mieux.is_empty() or objet["armure"] > mieux["armure"]):
				mieux = objet
		_personnage.equipement.equiper_objet(place["id"], Butin.cle(mieux["id"], RegleDegats.rarete_de_reference("necromancien"), _personnage.obtenir_niveau()))


func _tester_crane() -> void:
	print("-- Le crâne vert --")
	var fiche: Dictionary = Catalogue.reglages_necromancien()["crane"]
	_verifier(float(fiche["degats_part"]) <= RegleDegats.part_annoncee(fiche["incante_s"]),
		"sa force ne dépasse pas la règle des dégâts : %.2f pour %.2f" % [fiche["degats_part"], RegleDegats.part_annoncee(fiche["incante_s"])])
	await _neuf(0)
	await _attendre(_incante(Magie.CRANE), 10.0)
	_verifier(_lui.lieux[0].distance_to(_heros.global_position) < 0.6, "immobile, il est visé là où il est")
	var pv := _personnage.obtenir_pv()
	await _images(60)
	_verifier(_personnage.obtenir_pv() == pv and _lui.sort == Magie.CRANE, "rien ne blesse pendant l'annonce")
	await _attendre(func() -> bool: return not _fins.is_empty(), 2.0)
	var nu := 1.0 - float(_personnage.obtenir_pv()) / _personnage.obtenir_pv_max()
	_verifier(nu > 0.3 and nu < 0.6, "resté dedans sans armure : %.0f %% de la vie, pas la mort" % (nu * 100.0))
	var portes: Dictionary = _personnage.equipement.vers_dictionnaire()
	_equiper_de_reference()
	for vague: Array in [[1.0, 0.3], [3.0, 1.0]]:  # [force, part des gros coups] : les vagues changent les autres coups, pas celui-ci
		_personnage.restaurer_tout()
		_lui.renforcer(1.0, vague[0])
		_lui.part_du_gros_coup = vague[1]
		_fins.clear()
		_lui._crane_dans = 0.0
		await _attendre(_incante(Magie.CRANE), 10.0)
		await _attendre(func() -> bool: return not _fins.is_empty(), 3.0)
		# Part de la vie du héros nu, comme les coups de tous les ennemis : la vie que porte
		# l'équipement (Endurance) n'en change pas la part. Même mesure : test_gardien_etoile.gd.
		var perdu := float(_personnage.obtenir_pv_max() - _personnage.obtenir_pv()) / _personnage.pv_max_sans_equipement()
		_verifier(perdu > 0.2 and perdu < 0.27, "resté dedans, équipé pour son niveau : %.0f %% de la vie (force et part %s)" % [perdu * 100.0, vague])
	_personnage.equipement.charger_dictionnaire(portes)
	_personnage.restaurer_tout()
	_fins.clear()
	_lui._crane_dans = 0.0
	await _attendre(_incante(Magie.CRANE), 10.0)
	pv = _personnage.obtenir_pv()
	_heros.global_position += Vector3(float(fiche["rayon_m"]) + 0.3, 0, 0)
	await _attendre(func() -> bool: return not _fins.is_empty(), 3.0)
	_verifier(_personnage.obtenir_pv() >= pv, "un pas hors du rond : rien")
	_heros.global_position -= Vector3(float(fiche["rayon_m"]) + 0.3, 0, 0)
	_heros.velocity = Vector3(10, 0, 0)
	var vise: Vector3 = _lui._la_ou_il_va() - _heros.global_position
	_heros.velocity = Vector3.ZERO
	_verifier(vise.x > 2.0 and vise.x <= 4.1, "en course, il vise %.1f m devant" % vise.x)


func _tester_sa_mort() -> void:
	print("-- Le tuer en premier --")
	await _neuf(3)
	await _attendre(func() -> bool: return _incante(Magie.AUCUN).call() and not _fins.is_empty(), 12.0)
	await _images(90)
	var debout := _releves()
	var autre := _poser("squelette_guerrier", Vector3(6, 0, -6))
	await _images(2)
	var reste := func(r: Node) -> float: return float(r.personnage.obtenir_pv()) / r.pv_max  # sa mort donne un niveau, qui change leur vie
	var avant: Array = debout.map(reste)
	_lui.subir_degats(_lui.pv_max * 3)
	await _images(3)
	var bons := debout.size() == 3
	for i in debout.size():
		bons = bons and debout[i].est_vivant() and absf(reste.call(debout[i]) / avant[i] - 0.3) < 0.05
	_verifier(bons, "les trois relevés gardent 30 %% de leur vie : %s sur %s" % [debout.map(reste), avant])
	_verifier(autre.personnage.obtenir_pv() == autre.pv_max, "un squelette qu'il n'a pas relevé ne perd rien")
	var la: Vector3 = debout[0].global_position
	await _images(60)
	_verifier(debout[0].global_position.distance_to(la) < 0.5, "et ils restent étourdis")
	var couleurs := ["rare", "epique"]
	if GainsFixes.actif():  # sans hasard : sa pièce fixe
		couleurs = [GainsFixes.reglages()["sources"]["ennemi:necromancien"]["objets"][0]["rarete"]]
	_verifier(not _lui.butin.is_empty() and _lui.butin["rarete"] in couleurs, "son corps porte : %s" % [_lui.butin])
	# À 1 point de vie, l'onde ne tue pas.
	await _neuf(1)
	await _attendre(func() -> bool: return _incante(Magie.AUCUN).call() and not _fins.is_empty(), 12.0)
	var faible: CharacterBody3D = _releves()[0]
	faible.personnage.definir_pv(1)
	_lui.subir_degats(_lui.pv_max * 3)
	await _images(2)
	_verifier(faible.est_vivant() and faible.personnage.obtenir_pv() == 1, "l'onde n'achève personne")
	# Tué en pleine incantation : rien ne se relève après lui.
	await _neuf(3)
	await _attendre(_incante(Magie.RELEVER), 10.0)
	_lui.subir_degats(_lui.pv_max * 3)
	await _images(150)
	_verifier(get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.est_vivant()).is_empty(), "tué en incantant : personne ne se relève")


func _tester_sa_place() -> void:
	print("-- Sa place --")
	await _neuf(0)
	_lui._crane_dans = 999.0
	_heros.global_position += Vector3(0, 0, -7)
	await _attendre(func() -> bool:
		_lui._crane_dans = 999.0
		return _lui.global_position.distance_to(_heros.global_position) > 9.0, 8.0)
	var ecart := _lui.global_position.distance_to(_heros.global_position)
	_verifier(ecart > 8.5 and ecart < 15.0, "approché, il reprend ses distances : %.1f m" % ecart)
	_heros.global_position += Vector3(0, 0, 7)


func _tester_une_vraie_vague() -> void:
	print("-- Une vraie vague 6 --")
	await _neuf(0)
	_lui.free()
	_vagues.lancer(6)
	await _attendre(func() -> bool:
		_personnage.restaurer_tout()
		return get_nodes_in_group("ennemis").any(func(e: Node) -> bool: return e.id_pnj == "necromancien"), 15.0)
	var tous := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.id_pnj == "necromancien")
	_verifier(tous.size() == 1, "il est entré avec la vague")
	if tous.is_empty():
		return
	_lui = tous[0]
	_verifier(_lui.tours != null, "il attend son tour pour lancer son crâne")
	# On tue ceux qui sont près de lui : il relève, et la vague attend ses relevés. Tombés trop
	# loin, dès leur arrivée, il ne pourrait en relever aucun.
	var assez_pres := float(_lui._reglages["relever"]["rayon_m"]) - 3.0
	await _attendre(func() -> bool:
		_personnage.restaurer_tout()
		for ennemi in get_nodes_in_group("ennemis"):
			if ennemi != _lui and ennemi.est_vivant() and ennemi.get_meta("origine", "") != "relevé" \
					and ennemi.global_position.distance_to(_lui.global_position) < assez_pres:
				ennemi.subir_degats(ennemi.pv_max * 3)
		return _lui.releves > 0, 25.0)
	_verifier(_lui.releves > 0 and _lui.releves <= 3, "il en relève %d" % _lui.releves)
	_lui.subir_degats(_lui.pv_max * 3)
	for ennemi in get_nodes_in_group("ennemis"):  # ceux qui étaient restés loin de lui
		if ennemi != _lui and ennemi.est_vivant() and ennemi.get_meta("origine", "") != "relevé":
			ennemi.subir_degats(ennemi.pv_max * 3)
	await _images(5)
	_verifier(_vagues.en_cours() and _vagues.numero == 6 and _vagues.restants() == _releves().size(),
		"lui mort, la vague attend encore ses %d relevés" % _vagues.restants())
	var fini := [0]
	_vagues.vague_finie.connect(func(n: int) -> void: fini[0] = n)
	for releve: CharacterBody3D in _releves():
		releve.subir_degats(releve.pv_max * 3)
	await _attendre(func() -> bool: return fini[0] == 6, 5.0)
	_verifier(fini[0] == 6, "les relevés tombés, la vague finit")
	_vagues.arreter()


func _tester_mort_du_heros() -> void:
	print("-- Le héros meurt --")
	await _neuf(3)
	await _attendre(_incante(Magie.RELEVER), 10.0)
	_personnage.modifier_pv(-999999)
	await _images(5)
	_verifier(_lui.sort == Magie.AUCUN and _releves().is_empty(), "il laisse tomber son sort")
	_personnage.restaurer_tout()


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
			["arrive", "arrive : necromancien#\\d+"],
			["incante", "necromancien#\\d+ .+ : incante : relève les morts, \\d lieu"],
			["relevé", "necromancien#\\d+ .+ : \\d squelette\\(s\\) relevé\\(s\\), \\d+ en tout"],
			["coupé", "necromancien#\\d+ .+ : coupé : relève les morts"],
			["crâne touché", "necromancien#\\d+ .+ : crâne vert : touché"],
			["crâne esquivé", "necromancien#\\d+ .+ : crâne vert : esquivé"],
			["tué", "tué : necromancien#\\d+ .+, \\d relevé\\(s\\) affaibli\\(s\\)"]]:
		var trouve := RegEx.create_from_string("\\[necromancien\\] " + cas[1]).search(texte)
		_verifier(trouve != null, "journal, %s : %s" % [cas[0], trouve.get_string() if trouve != null else "absent"])
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
