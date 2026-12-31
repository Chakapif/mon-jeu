extends SceneTree
## =============================================================================
## test_duel_dragons.gd — Cethiel et Vorndrak ensemble, sur la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_duel_dragons.gd
##   … -- seulement=combats                 une partie (voir PARTIES)
##   … -- seulement=combats graines=5       plus de combats
##   … -- seulement=archer tours_a_l_arc=3  les trois tours à l'arc
##   … -- seulement=un_moment moment=4      un seul de ses moments, au pilote : court
##   … -- seulement=combats sans=dragonnets un système allumé, éteint pour comparer
##   … -- seulement=en_vol arme=arc vol_max_s=120 bavard   le duel en vol, à l'arc, ses deux premières minutes
##
## Le héros est conduit par les touches (duel_dragons/pilote_dragons.gd). La durée
## mesurée est celle de Cethiel, debout à tombée, à chacun des trois tours : ni la
## montée aux îles, ni leurs gardiens, ni le vol.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Pilote := preload("res://scripts/duel_dragons/pilote_dragons.gd")
const Espace := preload("res://scripts/duel_dragons/espace_libre.gd")
const Juge := preload("res://scripts/duel_dragons/juge_dragons.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Butin := preload("res://scripts/butin.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Calques := preload("res://scripts/calques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Tornades := preload("res://scripts/duel_dragons/tornades.gd")
const PARTIES := ["cartes", "regles", "commande", "calcul", "gue", "place", "muret", "feu_avant", "fuite", "parade", "runes_en_vol", "moments", "montee", "arret", "pose", "vol", "en_vol", "essai_tornades", "en_route", "sur_lui_", "rage", "rochers", "sans_cadeau", "lac", "cache", "eau", "couvee", "immortel", "journal", "un_moment", "combats", "moyen", "archer", "moyen_arc", "maladroit", "bourrin", "immobile"]
const PAS := 1.0 / 60.0
const NIVEAU := 20
const LIMITE_S := 600.0
const LIMITE_EN_VOL_S := 1500.0   # un duel en vol qui n'en finit pas s'arrête là, perdu
const ULTIME_S := 12.0
# Un moment plus court est escamoté. Les deux petits de la couvée tiennent 11 et 8 s : abattus
# sans perdre un coup, elle dure un peu plus de 20 s.
const MOMENT_MIN_S := 20.0
const PIECES := ["casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]


var _nb := 0
var _echecs := 0
var _graines := 2
var _premiere := 0             # la première graine jouée : « premiere=7 graines=1 » rejoue la partie 7
var _bavard := false
var _tours_a_l_arc := 1
var _vie_au_vol := 1.0
var _vol_max_s := INF   # « vol_max_s=120 » : le duel en vol s'arrête là, pour mesurer un début
var _les_deux := false  # le pilote frappe aussi Vorndrak posé
var _moment := 0        # « _partie » ne joue que celui-là ; 0 : tous
var _guide := true      # « sans_guide » : il n'attire jamais Cethiel contre un rocher
var _sur_lui := false   # l'archer ne vise que Vorndrak tant qu'il est là
var _ultime := false    # en vol, un coup ultime par vol, valant « ULTIME_S » secondes de ses coups
var _avec := PackedStringArray()   # systèmes allumés en plus
var _sans := PackedStringArray()    # et ceux qu'on éteint
var _arme := "epee"
var _tornades := false  # « tornades » : le duel en vol par « /dragons tornades » (l'essai d'À tester)
var _remonte_m := 0.0   # « remonte_m=30 » : le pilote remonte dès qu'il est plus bas que ça
var _ennemis := false
var _poste: Variant = null    # pilote_dragons.gd, « poste »
var _scene: Node
var _heros: CharacterBody3D
var _evenement: Node
var _boss: Node3D
var _duel: Node
var _attaques: Node
var _heure := 0.0
var _releve := {}   # ce qui s'est passé pendant le tour


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Cethiel et Vorndrak ensemble ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
		elif argument.begins_with("graines="):
			_graines = int(argument.trim_prefix("graines="))
		elif argument.begins_with("premiere="):
			_premiere = int(argument.trim_prefix("premiere="))
		elif argument.begins_with("tours_a_l_arc="):
			_tours_a_l_arc = int(argument.trim_prefix("tours_a_l_arc="))
		elif argument.begins_with("moment="):
			_moment = int(argument.trim_prefix("moment="))
		elif argument.begins_with("vie_au_vol="):
			_vie_au_vol = float(argument.trim_prefix("vie_au_vol="))
		elif argument.begins_with("arme="):  # « arme=arc » : le duel en vol avec cette arme
			_arme = argument.trim_prefix("arme=")
		elif argument.begins_with("remonte_m="):
			_remonte_m = float(argument.trim_prefix("remonte_m="))
		elif argument.begins_with("vol_max_s="):
			_vol_max_s = float(argument.trim_prefix("vol_max_s="))
		elif argument.begins_with("avec="):
			_avec = argument.trim_prefix("avec=").split(",")
		elif argument.begins_with("sans="):
			_sans = argument.trim_prefix("sans=").split(",")
		_bavard = _bavard or argument == "bavard"
		_tornades = _tornades or argument == "tornades"
		_les_deux = _les_deux or argument == "les_deux"
		_ultime = _ultime or argument == "ultime"
		_guide = _guide and argument != "sans_guide"
		_ennemis = _ennemis or argument == "ennemis"  # la vraie partie : ceux de la carte aussi
	if _bavard:
		root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
			if "[duel]" in ligne:
				_dire(ligne.get_slice("[duel] ", 1)))
	for partie: String in choix:
		print("--- ", partie)
		await call("_" + partie)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


# --- Outils ---------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


## La carte d'essai, Cethiel et Vorndrak en liberté, le héros équipé comme on l'attend
## contre un dragon.
func _ouvrir() -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_scene):
		_scene.free()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("degats_de_chute", false)
	for systeme in _avec:
		Catalogue.forcer_systeme(systeme, true)
	for systeme in _sans:
		Catalogue.forcer_systeme(systeme, false)
	_equiper()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	_evenement = _scene.find_child("EvenementManche", true, false)
	_evenement.reprise_imposee = true
	_evenement._rendre("boss")
	_evenement._rendre("dragon_volant")
	if not _ennemis:
		for nom in ["Ennemis", "BulleEnnemis"]:
			_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	await _images(10)
	_heros = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	_boss.retenir_mort = true
	_duel = get_first_node_in_group("duel_dragons")
	_attaques = get_first_node_in_group("dragon_attaques")
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(_attaques)
	var limite := Time.get_ticks_msec() + 180000
	while not (navigation.est_prete() and _boss._navigation.est_prete()) and Time.get_ticks_msec() < limite:
		await physics_frame


func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	_personnage().gagner_niveaux(NIVEAU - 1)
	for id: String in [_arme] + PIECES:
		var objet: String = Butin.cle(id, "rare", NIVEAU)
		joueur.inventaire.ajouter(objet, 1)
		if not joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			print("     sans : ", id)
	_personnage().restaurer_tout()


## Le héros à [param metres] devant Cethiel, sur du terrain libre.
func _placer(metres: float, cote := 0) -> void:
	for i in range(cote, cote + 16):
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var point: Vector3 = _attaques._sol(_boss.global_position + sens * metres + Vector3.UP * 3.0)
		if point.y > 0.0 and absf(point.y - _boss.global_position.y) < 1.5:
			_heros.global_position = point + Vector3.UP * 0.1
			break
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _images(3)


# --- Ce qui ne change pas ailleurs -------------------------------------------------

## Le système n'existe que sur la carte d'essai : ailleurs, aucun duel, et les deux
## dragons gardent les réglages de leurs fichiers.
func _cartes() -> void:
	for couches: String in ["", "essai+jeanzantest", "essai"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Catalogue.systeme_actif("duel_dragons") == (couches == "essai"),
			"réglages « %s » : duel %s" % [couches, "allumé" if couches == "essai" else "éteint"])
	for chemin: String in ["res://scenes/jeanzantest.tscn", "res://scenes/main.tscn"]:
		var scene: Node = load(chemin).instantiate()
		root.add_child(scene)
		current_scene = scene
		await _images(20)
		var dragons := get_nodes_in_group("dragon_attaques")
		_verifier(get_nodes_in_group("duel_dragons").is_empty() and dragons.all(func(d: Node) -> bool:
			return d.duel == null and d.reglages == JSON.parse_string(FileAccess.get_file_as_string(d.CHEMIN_REGLAGES))),
			"%s : aucun duel, %d dragon volant aux réglages d'origine" % [chemin.get_file(), dragons.size()])
		_verifier(get_nodes_in_group("boss").all(func(b: Node) -> bool: return b.get("duel") == null),
			"%s : Cethiel seule" % chemin.get_file())
		scene.free()
		await _images(2)


# --- Les règles ----------------------------------------------------------------------

func _regles() -> void:
	await _ouvrir()
	_verifier(_duel != null and _duel.cethiel == _boss, "carte d'essai : le duel tient les deux dragons")
	await _placer(9.0)
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_boss.traquer()
	await _images(30)
	_verifier(_duel.mene(), "les deux vivants, à l'étape du boss : ils se battent ensemble")
	_duel.set_physics_process(false)
	_boss.set_physics_process(false)
	await _images(2)

	# Ce que coûte chaque attaque.
	var stats: Node = _heros.get_node("StatsVitales")
	for attaque: String in _duel.reglages["attaques"]:
		_personnage().restaurer_tout()
		Etourdissement.lever(_heros)
		_duel.coups._touches.clear()
		_duel.coups.toucher_le_joueur("cethiel", attaque)
		var part: float = 1.0 - float(stats.pv_courants) / stats.pv_max
		_verifier(absf(part - 0.15) < 0.01 or absf(part - 0.25) < 0.01,
			"%s : %.0f %% de la vie, jamais la mort d'un coup" % [attaque, part * 100.0])
		_verifier(Etourdissement.est_etourdi(_heros) == (attaque == "piqué"), "%s : étourdit %s" % [attaque,
			"" if attaque == "piqué" else "jamais par ici"])
	Etourdissement.lever(_heros)
	_personnage().restaurer_tout()

	_duel.moments.rang = 1  # le moment où le piqué ouvre sa roche
	# La même zone juge le joueur et le dragon.
	var pv: int = _boss.personnage.obtenir_pv()
	_attaques.zone_centre = _boss.global_position
	_duel.coups.frapper("vorndrak", "piqué", _attaques._sous_le_pique)
	_verifier(_boss.personnage.obtenir_pv() < pv and _boss.phase == _boss.Phase.SONNEE and _duel.est_ouverte(),
		"le piqué sur Cethiel : blessée, étourdie, roche ouverte")
	_verifier(stats.pv_courants == stats.pv_max, "le joueur, hors du rond, n'a rien")
	_attaques.zone_centre = _boss.global_position + Vector3(60, 0, 0)
	pv = _boss.personnage.obtenir_pv()
	_duel.coups.frapper("vorndrak", "piqué", _attaques._sous_le_pique)
	_verifier(_boss.personnage.obtenir_pv() == pv, "un piqué ailleurs ne la touche pas")

	# La roche.
	pv = _boss.personnage.obtenir_pv()
	_boss.subir_degats(100)
	_verifier(pv - _boss.personnage.obtenir_pv() == 100, "roche ouverte : le coup passe en entier")
	_duel._ouverte = 0.0
	pv = _boss.personnage.obtenir_pv()
	_boss.subir_degats(100)
	_verifier(pv - _boss.personnage.obtenir_pv() == 25, "roche fermée : un quart passe")

	# Aucun mot au-dessus d'eux quand un contrôle ne prend pas : des étincelles.
	var mots := [0]
	var gerbes := [0]
	var ecouter := func(n: Node) -> void:
		mots[0] += int(n.is_in_group("textes_de_combat"))
		gerbes[0] += int(String(n.name).begins_with("Effet_parade"))
	node_added.connect(ecouter)
	var controles: Node = Controles.de(_boss)
	controles._depuis_refus = 1000.0
	controles.montrer_resiste()
	node_added.disconnect(ecouter)
	_verifier(mots[0] == 0 and gerbes[0] == 1, "un contrôle refusé par Cethiel : aucun mot (%d), une gerbe d'étincelles (%d)" % [mots[0], gerbes[0]])
	_verifier(Controles.de(_duel.combat.cible) == null, "Vorndrak n'a pas de contrôles : rien ne peut s'écrire")

	# Une zone de plus ne ferme pas la dernière sortie (les runes demandent avant de partir).
	var ici := _heros.global_position
	_duel.espace.mesurer_tout(_heros, [], _attaques._horloge)
	_boss._annuler_attaque()
	_verifier(_duel.laisse_une_issue(func(p: Vector3) -> bool: return p.distance_to(ici) < 3.5, 1.0), "un rond de runes laisse une issue")
	_verifier(not _duel.laisse_une_issue(func(_p: Vector3) -> bool: return true, 1.0), "une zone partout n'en laisse pas : elle attend")
	_attaques.genre = "pique"
	_attaques.phase = _attaques.Phase.ANNONCE
	_attaques._temps = 0.5
	_attaques.zone_centre = ici
	_verifier(_duel.laisse_une_issue(func(p: Vector3) -> bool: return p.distance_to(ici) < 1.0, 1.0), "un piqué sur lui et une petite zone : il reste une issue")
	_verifier(not _duel.laisse_une_issue(func(p: Vector3) -> bool: return p.distance_to(ici) > 2.0, 1.8), "ce qui entoure le piqué annoncé attend")
	_attaques._finir()

	# La brèche.
	_duel.fermeture = _duel.espace.sens(0)
	var pose: bool = _attaques.lancer_mur()
	_duel.fermeture = Vector3.ZERO
	_verifier(pose, "un mur se pose")
	if pose:
		var arc: Node3D = _attaques.arcs.filter(func(a: Node3D) -> bool: return not a.libre())[0]
		var avant: int = arc.points.size()
		var fin: float = arc.fin
		_verifier(fin - arc.entier > 25.0, "il dure %.0f s" % (fin - arc.entier))
		arc.percer(arc.points[avant / 2], 5.0)
		_verifier(arc.points.size() < avant and arc.points.size() > 0 and arc.fin == fin and arc._coupures.size() >= 1,
			"brèche : %d points au lieu de %d, le reste brûle jusqu'à la même heure" % [arc.points.size(), avant])
		arc.retirer()


## /dragons N : le combat tout de suite, au tour voulu, et une trace au journal.
func _commande() -> void:
	await _ouvrir()
	var lignes := []
	var ecouter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	_evenement.reprise_imposee = false  # comme en jeu : il recrée les deux dragons à chaque fois
	for tour: int in [5, 3, 1]:
		lignes.clear()
		var dit: String = Commandes.executer("/dragons %d" % tour)
		await _images(90)
		_retrouver()
		var vie: float = float(_boss.personnage.obtenir_pv()) / _boss.pv_max
		_verifier(_duel.mene() and _duel.moments.rang == tour - 1,
			"/dragons %d : « %s », ils se battent ensemble" % [tour, dit])
		_verifier(_boss.distance_bord(_heros.global_position) < 20.0 and _boss.est_vivant(),
			"le héros est devant Cethiel (%.0f m)" % _boss.distance_bord(_heros.global_position))
		_verifier(absf(vie - _duel.moments.debut(tour - 1)) < 0.05, "Cethiel a %.0f %% de sa vie" % (vie * 100.0))
		_verifier(lignes.any(func(l: String) -> bool: return "[duel] combat lancé au moment %d" % tour in l),
			"une trace au journal")
		_personnage().restaurer_tout()
	_verifier(Commandes.executer("/dragons 7").begins_with("Usage"), "un moment qui n'existe pas est refusé")
	root.get_node("Debug").ligne_notee.disconnect(ecouter)


## Tout le terrain autour du lac, sans aucun feu : là où un joueur tient debout, la mesure
## de la place ne doit pas dire « rien de libre » s'il peut partir.
func _place() -> void:
	await _ouvrir()
	await _images(5)
	var espace: Espace = _duel.espace
	var monde := _heros.get_world_3d().direct_space_state
	var forme: CollisionShape3D = _heros.find_children("*", "CollisionShape3D", true, false)[0]
	var corps := PhysicsShapeQueryParameters3D.new()
	corps.shape = forme.shape
	corps.collision_mask = Calques.OBSTACLES
	corps.exclude = [_heros.get_rid()]
	var debout := 0
	var fausses := []
	var coinces := []
	for x in range(10, 191, 2):
		for z in range(-196, -35, 2):  # au nord du château
			var haut := 12.0
			for etage in 4:
				var bas := monde.intersect_ray(PhysicsRayQueryParameters3D.create(
						Vector3(x, haut, z), Vector3(x, -30.0, z), Calques.DECOR, [_heros.get_rid()]))
				if bas.is_empty():
					break
				haut = bas["position"].y - 0.3
				if bas["normal"].y < Espace.MARCHABLE:
					continue
				var ici: Vector3 = bas["position"] + Vector3.UP * 0.08
				corps.transform = Transform3D(Basis(), ici) * forme.transform
				if not monde.intersect_shape(corps, 1).is_empty():
					continue
				debout += 1
				_heros.global_position = ici
				espace.mesurer_tout(_heros, [], 0.0)
				if Array(espace.decor).max() >= 5.0:
					continue
				# Peut-il faire 3 m, au besoin en passant une petite marche ou en sautant bas ?
				var sort := false
				for i in 16:
					var leve := Transform3D(_heros.global_basis, ici + Vector3.UP * 0.4)
					sort = sort or not _heros.test_move(leve, espace.sens(i) * 3.0)
				var texte := "(%d, %.1f, %d) %s, %.1f à %.1f m" % [x, ici.y, z, str((bas["collider"] as Node).get_path()).right(45),
						Array(espace.decor).min(), Array(espace.decor).max()]
				(fausses if sort else coinces).append(texte)
	for texte: String in fausses.slice(0, 60):
		print("     mesure fausse : ", texte)
	for texte: String in coinces.slice(0, 30):
		print("     vraiment coincé : ", texte)
	_verifier(debout > 1000 and fausses.is_empty(), "la place, sur %d endroits où l'on tient debout : %d où la mesure dit « rien de libre » à tort, %d où l'on est coincé" % [
		debout, fausses.size(), coinces.size()])


## La salve de runes suit le héros : un dash ou une parade pendant l'or plein, sinon touché.
func _parade() -> void:
	await _ouvrir()
	await _placer(9.0)
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_evenement._regler_la_vie(_boss)
	_boss.traquer()
	await _images(10)
	_verifier(_duel.mene(), "à deux")
	for noeud: Node in [_boss, _boss.get_node("Griffes"), _duel, _attaques, _duel.combat]:
		noeud.set_physics_process(false)
	for feu in _duel._feux():
		feu.retirer()
	_boss._annuler_attaque()
	_duel.moments.rang = 2  # le moment où les runes parées ouvrent sa roche
	var runes: Node = _boss.get_node("Runes")
	var combat: Node = _heros.get_node("CombatJoueur")
	_verifier(is_equal_approx(Catalogue.obtenir_capacite("dash")["delai_recharge"], 2.0), "réglages de la carte d'essai : le dash revient en 2 s")
	# [ce qu'il fait, à combien de m d'elle, le geste, secondes avant l'impact, vie perdue, renvoyée]
	for cas: Array in [["parade, à 5 m", 5.0, "blocage", 0.18, 0.0, true], ["parade, à 15 m", 15.0, "blocage", 0.18, 0.0, true],
			["parade, à 30 m", 30.0, "blocage", 0.18, 0.0, true], ["dash", 12.0, "dash", 0.18, 0.0, false],
			["parade au début de l'or plein", 12.0, "blocage", 0.33, 0.0, true], ["bouclier levé trop tôt", 12.0, "blocage", 0.6, 0.25, false],
			["dash trop tôt", 12.0, "dash", 0.55, 0.25, false], ["bouclier trop tard", 12.0, "blocage", -0.05, 0.25, false],
			["dash trop tard", 12.0, "dash", -0.05, 0.25, false], ["immobile", 12.0, "", 0.0, 0.25, false],
			["en course", 12.0, "avancer", 1.2, 0.25, false], ["en sautant", 12.0, "sauter", 0.3, 0.25, false], ["derrière un rocher", 9.0, "rocher", 0.0, 0.25, false]]:
		var vu := await _une_salve(runes, cas)
		_verifier(absf(vu["perte"] - float(cas[4])) < 0.02 and vu["renvoyee"] == cas[5] and (_duel.est_ouverte() and _duel.coups.compte == 1) == cas[5],
			"%s (%.1f m) : %.0f %% de vie perdue, %s" % [cas[0], vu["loin"], vu["perte"] * 100.0, "renvoyée, roche ouverte" if vu["renvoyee"] else "rien de renvoyé"])
	await _eventail_au_contact(runes)
	await _regles_de_la_salve(runes, combat)


# À [param metres] du bord de son corps, dans la direction [param vers], où qu'elle regarde : son
# corps est long, compter depuis son milieu mettait le héros trop près quand elle lui fait face.
func _a_distance(vers: Vector3, metres: float) -> Vector3:
	var loin: float = _boss.rayon_corps
	while _boss.distance_bord(_boss.global_position + vers * loin) < metres and loin < 80.0:
		loin += 0.1
	return _boss.global_position + vers * loin


# Une salve, et ce que le héros y répond. Le temps est compté sur le vrai décompte.
func _une_salve(runes: Node, cas: Array) -> Dictionary:
	var combat: Node = _heros.get_node("CombatJoueur")
	var stats: Node = _heros.get_node("StatsVitales")
	Pilote.tout_relacher()
	_personnage().restaurer_tout()
	combat._recharges.clear()
	combat._bouclier = 0.0
	combat._dash_restant = 0.0
	_duel._ouverte = 0.0
	_duel.coups.compte = 0
	_duel.coups.tout_oublier()
	var vers := Vector3.BACK.rotated(Vector3.UP, 0.6)
	var ou := _a_distance(vers, cas[1])
	if cas[2] == "rocher":
		var rocher: Node3D = _scene.find_child("RocherAbri05", true, false)
		_boss.global_position = _attaques._sol(rocher.global_position + Vector3(9.0, 12.0, 0.0))
		ou = rocher.global_position + Vector3(-5.0, 0.0, 0.0)
	_heros.global_position = _attaques._sol(ou + Vector3.UP * 12.0) + Vector3.UP * 0.05
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _images(20)
	for autres: Node in get_nodes_in_group("runes_boss"):
		if autres.doree != null:
			autres.doree.depuis = INF
			autres.doree.eteindre()
	runes._montrees = 10.0
	runes.allumees = 5
	runes._annoncer(_heros)
	var loin: float = runes.distance(_heros)
	if not runes.salve_en_cours():
		print("     la salve n'est pas partie : ", cas[0])
	var recu := [false]
	var ecouter := func() -> void: recu[0] = true
	runes.salve_renvoyee.connect(ecouter)
	var avant: int = stats.pv_courants
	var fait := false
	var apres := 0.0
	for i in 60 * 4:
		if runes.salve_en_cours():
			if not fait and cas[2] != "" and cas[2] != "rocher" and cas[3] >= 0.0 and runes._salve_dans <= cas[3]:
				fait = true
				if cas[2] in ["avancer", "sauter"]:
					Input.action_press(cas[2])
				else:
					combat.lancer(cas[2])
		else:
			apres += PAS
			if not fait and cas[3] < 0.0 and apres >= -float(cas[3]):
				fait = true
				combat.lancer(cas[2])
			if apres > 1.2:
				break
		await physics_frame
	Pilote.tout_relacher()
	runes.salve_renvoyee.disconnect(ecouter)
	return {"perte": float(avant - int(stats.pv_courants)) / float(stats.pv_max), "renvoyee": recu[0], "loin": loin}


# Collé à elle ou à 2 m, face à elle ou dos à elle, qu'elle lui montre la tête ou le flanc : les runes
# attendent hors de son corps, à l'écran.
func _eventail_au_contact(runes: Node) -> void:
	var vers := Vector3.BACK.rotated(Vector3.UP, 0.6)
	for de_flanc in [false, true]:
		_boss._tourner_vers(vers.cross(Vector3.UP) if de_flanc else vers)
		for de_dos in [false, true]:
			for loin: float in [0.4, 2.0, 14.0]:
				_heros.global_position = _attaques._sol(_a_distance(vers, loin) + Vector3.UP * 12.0) + Vector3.UP * 0.05
				_heros.velocity = Vector3.ZERO
				_heros.reset_physics_interpolation()
				var regard := vers if de_dos else -vers
				_heros.camera_rig.rotation.y = atan2(-regard.x, -regard.z)
				await _images(40)
				var camera := root.get_camera_3d()
				var postes: Array = runes.doree.eventail(_heros)
				var dedans := postes.filter(func(p: Vector3) -> bool: return _boss.distance_bord(p) < 0.3)
				var hors_champ := postes.filter(func(p: Vector3) -> bool: return not camera.is_position_in_frustum(p))
				_verifier(dedans.is_empty() and hors_champ.is_empty(), "à %.0f m de %s, %s : les runes hors de son corps (%d dedans) et à l'écran (%d hors champ)" % [
					runes.distance(_heros), "son flanc" if de_flanc else "sa tête", "dos à elle" if de_dos else "face à elle", dedans.size(), hors_champ.size()])


# Elle ne part que si on peut y répondre.
func _regles_de_la_salve(runes: Node, combat: Node) -> void:
	var doree: Node = runes.doree
	var remettre := func() -> void:
		_personnage().restaurer_tout()
		combat._recharges.clear()
		combat._bouclier = 0.0
		for autres: Node in get_nodes_in_group("runes_boss"):
			if autres.doree != null:
				autres.doree.depuis = INF
	remettre.call()
	_verifier(doree.peut_partir(_heros), "tout est prêt : elle peut partir")
	combat._recharges["blocage"] = 5.0
	_verifier(doree.peut_partir(_heros), "bouclier en recharge, dash prêt : elle part")
	combat._recharges["dash"] = 2.0
	_verifier(not doree.peut_partir(_heros), "ni l'un ni l'autre : elle attend")
	combat._recharges["dash"] = 0.7
	_verifier(doree.peut_partir(_heros), "le dash revient à temps : elle part")
	remettre.call()
	doree.depuis = 4.0
	_verifier(not doree.peut_partir(_heros), "jamais deux salves à moins de 6 s")
	remettre.call()
	# Une autre attaque en même temps : un coup de pied annoncé, le héros dessous.
	_heros.global_position = _attaques._sol(_boss.global_position + _boss.avant() * 1.0 + Vector3.UP * 12.0)
	await _images(3)
	_boss.preparer_coup_de_pied()
	var menaces: Array = _duel.menaces_a_venir()
	_verifier(not menaces.is_empty(), "le coup de pied est vu d'avance : %s" % [menaces])
	combat._recharges["blocage"] = 5.0
	_verifier(not doree.peut_partir(_heros), "un coup de pied tombe avec elle, sans bouclier : elle attend")
	combat._recharges.clear()
	_verifier(doree.peut_partir(_heros), "avec le bouclier et le dash : elle part")
	_boss._annuler_attaque()
	# Vorndrak et le feu comptent aussi.
	remettre.call()
	_attaques.reglages["pique"] = _duel._pique_du_duel
	_attaques.lancer_pique()
	menaces = _duel.menaces_a_venir()
	_verifier(menaces.size() == 1 and absf(menaces[0][0] - 2.2) < 0.1, "le piqué de Vorndrak est vu d'avance : %s" % [menaces])
	combat._recharges["blocage"] = 5.0
	_verifier(not doree.peut_partir(_heros), "un piqué tombe une seconde après elle, sans bouclier : elle attend")
	remettre.call()
	_verifier(doree.peut_partir(_heros), "avec le bouclier : elle part")
	_attaques.annuler()
	_attaques.zone_centre = _heros.global_position
	_attaques._allumer_la_flaque()
	menaces = _duel.menaces_a_venir()
	_verifier(menaces.any(func(m: Array) -> bool: return m[1]) and not doree.peut_partir(_heros), "des flammes vont s'allumer sous lui : elle attend %s" % [menaces])
	for feu in _duel._feux():
		feu.retirer()
	# Le dash seul, sans une direction libre de feu.
	combat._recharges["blocage"] = 5.0
	var libre: PackedFloat32Array = _duel.espace.libre.duplicate()
	_duel.espace.libre.fill(3.0)
	_verifier(not doree.peut_partir(_heros), "du feu à 3 m partout et pas de bouclier : elle attend")
	_duel.espace.libre = libre


## En vol, contre Vorndrak : la même salve. Le dash n'y répond que s'il marche en vol.
func _runes_en_vol() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons vol")
	await _images(90)
	_retrouver()
	var volant: Node = _duel.combat
	var vol: Node = _heros.get_node("VolPlane")
	var combat: Node = _heros.get_node("CombatJoueur")
	var stats: Node = _heros.get_node("StatsVitales")
	var gestes := ["blocage", ""]
	if vol.has_method("dash_permis"):
		gestes.append("dash")
	else:
		print("     le dash en vol n'est pas dans cette version : pas essayé")
	for geste: String in gestes:
		if not vol.actif():
			vol.decoller(_duel.vol.reglages_du_vol(), true, "test")
		for i in 60 * 12:
			if volant.en_vol_de_combat() and volant._transit >= 1.0:
				break
			await physics_frame
		_duel.vol.arreter()
		_duel.vol._avant_la_suivante = 60.0
		_personnage().restaurer_tout()
		combat._recharges.clear()
		var runes: Node = volant.cible.get_node("Runes")
		await _images(10)
		runes._montrees = 10.0
		runes.allumees = 5
		for i in 60 * 10:
			_duel.vol._avant_la_suivante = 60.0
			if runes.salve_en_cours():
				break
			runes.allumees = 5  # si près de lui, elles s'éteindraient une à une en attendant
			await physics_frame
		var part: bool = runes.salve_en_cours()
		_verifier(part, "en vol, %s : la salve part (dernière il y a %.0f s, %d allumées, vol %s, à %.0f m)" % [geste if geste != "" else "sans réponse", runes.doree.depuis if runes.doree != null else -1.0, runes.allumees, vol.en_vol_de_combat(), runes.distance(_heros)])
		var verdicts := []
		var juger := func(touche: bool) -> void: verdicts.append([touche, runes.doree.raconter(), combat.intouchable, _personnage().invulnerable, vol.en_vol_de_combat()])
		runes.salve_jugee.connect(juger)
		var avant: int = stats.pv_courants
		var pv: int = volant.cible.personnage.obtenir_pv()
		for i in 60 * 3:
			_duel.vol._avant_la_suivante = 60.0
			if geste != "" and runes.salve_en_cours() and runes._salve_dans <= 0.18 and not combat.bouclier_leve() and not combat.en_dash():
				combat.lancer(geste)
			await physics_frame
		runes.salve_jugee.disconnect(juger)
		var perte := float(avant - int(stats.pv_courants)) / float(stats.pv_max)
		var rendu: float = float(pv - volant.cible.personnage.obtenir_pv()) / volant.cible.personnage.obtenir_pv_max()
		_verifier(part and absf(perte - (0.25 if geste == "" else 0.0)) < 0.03 and (rendu > 0.02) == (geste == "blocage"),
			"en vol, %s : %.0f %% de vie perdue, Vorndrak en perd %.1f %% %s" % [geste if geste != "" else "sans réponse", perte * 100.0, rendu * 100.0, verdicts])


# Dix coups du sol, puis dix en volant, par le vrai chemin des coups : tous comptent, et en vol
# six fois plus, à l'écran aussi. À 5 % de sa vie, il meurt en l'air.
func _dix_coups(volant: Node) -> void:
	var cible: Node3D = volant.cible
	var montres := []
	var ecouter := func(_c: Node3D, _s: String, _v: int, pris: int, _e: String, _k: bool) -> void: montres.append(pris)
	root.get_node("Joueur").coup_donne.connect(ecouter)
	var totaux := []
	for en_vol in [false, true]:
		if en_vol:
			_heros.get_node("VolPlane").decoller(_duel.vol.reglages_du_vol(), true, "test")
			for i in 60 * 10:
				if volant.en_vol_de_combat():
					break
				await physics_frame
			await _images(3)
		var avant: int = cible.personnage.obtenir_pv()
		for coup in 10:
			CoupDonne.porter(cible, 700, false)
			await physics_frame
		totaux.append(avant - cible.personnage.obtenir_pv())
	root.get_node("Joueur").coup_donne.disconnect(ecouter)
	_verifier(totaux[0] == 7000 and totaux[1] == 10 * roundi(700 * _duel.vol.reglage("en_vol_fois")), "dix coups du sol : %d ; dix en vol : %d" % totaux)
	_verifier(montres.size() == 20 and not 0 in montres, "les vingt sont montrés, aucun à zéro : %s" % [montres])
	var chiffres: Node = root.find_child("ChiffresDegats", true, false)
	_verifier(chiffres != null and chiffres._actifs.any(func(c: RefCounted) -> bool: return c.sorte == "en_vol"), "les chiffres du vol ont leur métal")
	_heros.get_node("VolPlane").arreter("test")
	await _images(60)


## Seul, sur le chemin du lac et d'île en île : son piqué tombe où va le joueur. Celui qui
## continue tout droit est touché, sans mourir ; celui qui s'arrête ne l'est pas.
func _en_route() -> void:
	for tout_droit in [true, false]:
		await _ouvrir()
		_verifier(not _duel.mene(), "Vorndrak est seul")
		_personnage().restaurer_tout()
		var touches := []
		_duel.coups.joueur_touche.connect(func(_q: String, a: String) -> void: touches.append(a))
		var stats: Node = _heros.get_node("StatsVitales")
		var ici := _heros.global_position
		for i in 60:
			ici.x += 10.0 * PAS
			_heros.global_position = _attaques._sol(ici)
			await physics_frame
		_attaques.lancer_pique()
		var devant: float = _attaques.zone_centre.x - ici.x
		_verifier(_attaques.genre == "pique" and absf(devant - 20.0) < 3.0, "le rond se pose %.0f m devant" % devant)
		var pv: int = stats.pv_courants
		var secondes := 0.0
		while _attaques.phase != _attaques.Phase.AU_SOL and secondes < 8.0:
			if tout_droit and secondes < 2.2:
				ici.x += 10.0 * PAS
			_heros.global_position = _attaques._sol(ici)
			await physics_frame
			secondes += PAS
		_verifier(("piqué" in touches) == tout_droit and stats.pv_courants > 0, "%s : %s en %.1f s, vie %d sur %d" % [
			"tout droit" if tout_droit else "il s'arrête", touches, secondes, stats.pv_courants, pv])


## L'histoire garde le duel en vol sans tornades ; « Vorndrak, avec les tornades » (À tester,
## /dragons tornades) lance l'autre, héros en pleine vie et déjà en l'air, et le rend à la fin
## tel qu'il était : vie, mana, sac.
func _essai_tornades() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons vol")
	await _images(90)
	_retrouver()
	_verifier(_duel.tornades == null and not Tornades.essai_force, "/dragons vol, comme l'histoire : aucune tornade")
	await _ouvrir()
	_evenement.reprise_imposee = false
	var perso := _personnage()
	perso.definir_pv(roundi(perso.obtenir_pv_max() * 0.4))
	perso.definir_mana(77)
	var avant := [perso.obtenir_pv(), perso.obtenir_mana(), root.get_node("Joueur").inventaire.cases()]
	var dit: String = Commandes.executer("/dragons tornades")
	await _images(240)
	_retrouver()
	var vol: Node = _heros.get_node("VolPlane")
	_verifier(_duel.tornades != null and _duel.vol_aux_tornades() and vol.actif() and perso.obtenir_pv() > avant[0],
		"« %s » : en l'air, en pleine vie, les tornades sont là" % dit)
	_duel.arreter("test")
	# Tout de suite : ensuite la mana remonte d'elle-même.
	_verifier([perso.obtenir_pv(), perso.obtenir_mana(), root.get_node("Joueur").inventaire.cases()] == avant
		and not Tornades.essai_force, "l'essai fini, il est rendu tel qu'il était : vie %d, mana %d, sac" % [perso.obtenir_pv(), perso.obtenir_mana()])


## Cinq duels en vol (« graines ») : toutes ses attaques, à quel rythme, le plus long moment
## sans rien, la durée, les victoires.
func _en_vol() -> void:
	var bilans := []
	for graine in range(_premiere, _premiere + _graines):
		await _ouvrir()
		_evenement.reprise_imposee = false
		Commandes.executer("/dragons tornades" if _tornades else "/dragons vol")
		await _images(90)
		_retrouver()
		_personnage().filet = Callable()  # le pilote peut perdre : on compte ses défaites
		bilans.append(await _se_battre_en_vol(graine))
	var gagnes: int = bilans.filter(func(b: Dictionary) -> bool: return b["gagne"]).size()
	var noms := {}
	for b: Dictionary in bilans:
		for nom: String in b["attaques"]:
			noms[nom] = noms.get(nom, 0) + b["attaques"][nom]
	var vide: float = bilans.map(func(b: Dictionary) -> float: return b["vide"]).max()
	var rythme: float = bilans.map(func(b: Dictionary) -> float: return b["par_minute"]).reduce(func(a: float, b: float) -> float: return a + b, 0.0) / bilans.size()
	var durees: Array = bilans.map(func(b: Dictionary) -> int: return roundi(b["s"]))
	print("     BILAN EN VOL, arrivé à %d %% de vie%s : %.1f attaques par minute, plus long vide %.1f s, gagnés %d sur %d, durées %s, vie du héros au plus bas %s, attaques %s" % [
		roundi(_vie_au_vol * 100.0), ", un coup ultime par vol" if _ultime else "", rythme, vide, gagnes, bilans.size(), durees,
		bilans.map(func(b: Dictionary) -> int: return roundi(b["bas"] * 100.0)), noms])
	_verifier(vide <= 4.2, "jamais plus de 4 s environ sans rien (%.1f s)" % vide)
	_verifier(rythme >= 10.0, "%.1f attaques par minute" % rythme)
	_verifier(bilans.all(func(b: Dictionary) -> bool: return b["repetees"] == 0), "jamais deux fois de suite la même")
	_verifier(noms.size() >= 4, "toutes ses attaques : %s" % [noms])


# Le pilote contre Vorndrak en vol, jusqu'à la mort de l'un ou de l'autre, cinq vols au plus.
func _se_battre_en_vol(graine: int) -> Dictionary:
	seed(graine)
	var volant: Node = _duel.combat
	var vol: Node = _heros.get_node("VolPlane")
	var stats: Node = _heros.get_node("StatsVitales")
	var vie: Personnage = volant.cible.personnage
	var pilote := Pilote.new(_heros, _duel)
	pilote.hasard.seed = graine
	if _remonte_m > 0.0:
		pilote.bas_m = _remonte_m
	_duel.vol.tirage.seed = graine
	vie.definir_pv(roundi(vie.obtenir_pv_max() * _vie_au_vol))
	var au_depart: int = vie.obtenir_pv()
	var b := {"s": 0.0, "bas": 1.0, "vide": 0.0, "attaques": {}, "repetees": 0, "haut": 0.0, "gagne": false, "pris": {}}
	var active := ""
	var derniere := ""
	var vide := 0.0
	var ultime_a := INF
	var sans_ultime := 0.0  # vie retirée par ses coups ordinaires
	_duel.coups.joueur_touche.connect(func(_q: String, a: String) -> void: b["pris"][a] = b["pris"].get(a, 0) + 1)
	# Aux tornades, chaque coup reçu : l'instant, la place, ce qu'il faisait (pilote-combats-c).
	if _tornades:
		_duel.coups.joueur_touche.connect(func(_q: String, a: String) -> void:
			var ici := _heros.global_position
			var porteuse: Variant = _duel.tornades.qui_porte(_heros) if _duel.tornades != null else null
			var envol: Node = _heros.get_node("VolPlane")
			print("     touché à %.1f s par « %s » : héros en %s, à %.0f m du sol, %s (vol %s, physique %s, posé %s, jeté %s), Vorndrak à %.0f m (%+.0f m en hauteur), son geste « %s »" % [
				b["s"], a, ici.snappedf(1.0), ici.y - _attaques._hauteur_du_sol(ici.x, ici.z),
				"dans une tornade" if porteuse != null else "en vol" if envol.actif() else "pas en vol",
				envol.Etat.keys()[envol.etat], _heros.is_physics_processing(), _heros.is_on_floor(),
				_duel.tornades.jete(_heros) if _duel.tornades != null else false,
				ici.distance_to(volant.cible.global_position), volant.cible.global_position.y - ici.y, volant._geste]))
	# Où part le temps : à portée d'arme, à moins de « pres_m », plus loin ; ce que font ses coups.
	var combat: Node = _heros.get_node("CombatJoueur")
	var portee := {"arme": 0.0, "pres": 0.0, "loin": 0.0}
	var auto := [0, 0]   # coups, dégâts
	var sorts := {}
	var pres: float = float(_duel.reglages["duel_en_vol"]["pres_m"])
	var sur_auto := func(_c: Node, degats: int) -> void:
		auto[0] += 1
		auto[1] += degats
	var sur_sort := func(capacite: Dictionary) -> void:
		sorts[capacite.get("id", "")] = sorts.get(capacite.get("id", ""), 0) + 1
	combat.get_node("CoupAutomatique").frappe.connect(sur_auto)
	combat.capacite_lancee.connect(sur_sort)
	var vols := 0
	var aux_tornades := false
	b["sol"] = 0.0
	b["tornades"] = 0
	b["jetes"] = 0
	b["souffles"] = 0
	# Ce que le pilote rate : hauteur, tornades visées mais manquées, piqués et crachats vus.
	b["hauteur"] = 0.0
	b["manquees"] = 0
	b["piques_vus"] = 0
	b["crachats_vus"] = 0
	var visait := false
	var pique_avant := false
	var boules_vues := {}
	var portee_par := false
	var jete_avant := false
	var volait := true
	while volant.cible != null and volant.cible.est_vivant() and stats.pv_courants > 0 and b["s"] < _vol_max_s \
			and b["s"] < LIMITE_EN_VOL_S:
		aux_tornades = aux_tornades or _duel.vol_aux_tornades()
		if aux_tornades:
			# Aux tornades, retombé, il redécolle sur un souffle chaud : pas de nouveau tremplin.
			var porte: bool = _duel.tornades.qui_porte(_heros) != null
			b["tornades"] += int(porte and not portee_par)
			portee_par = porte
			var jete: bool = _duel.tornades.jete(_heros)
			b["jetes"] += int(jete and not jete_avant)
			jete_avant = jete
			# Reparti en vol sans tornade : un souffle chaud.
			b["souffles"] += int(vol.actif() and not volait and not porte)
			volait = vol.actif() or porte
			if not vol.actif() and not porte and _heros.is_on_floor():
				b["sol"] += PAS
			b["hauteur"] += PAS * (_heros.global_position.y - _attaques._hauteur_du_sol(_heros.global_position.x, _heros.global_position.z))
			# Parti vers une tornade, retombé au sol sans y être entré : manquée.
			if visait and not porte and not vol.actif() and _heros.is_on_floor():
				b["manquees"] += 1
			visait = pilote._remonte and vol.actif() or visait and not porte and vol.actif()
			var pique: bool = _attaques.genre == "pique" and _attaques.phase == _attaques.Phase.ANNONCE
			b["piques_vus"] += int(pique and not pique_avant)
			pique_avant = pique
			for boule: Variant in volant._boules:
				if is_instance_valid(boule) and not boules_vues.has(boule):
					boules_vues[boule] = true
					b["crachats_vus"] += 1
		elif not vol.actif():
			if vols >= 5:
				break
			vols += 1
			_personnage().restaurer_tout()
			ultime_a = b["s"] + 15.0 if _ultime else INF
			var tremplin: Node3D = _duel.vol._tremplin
			vol.decoller(tremplin.reglages_propres if is_instance_valid(tremplin) else _duel.vol.reglages_du_vol(), true, "test")
		pilote.voler(PAS)
		var avant: int = vie.obtenir_pv()
		await physics_frame
		sans_ultime += maxi(avant - vie.obtenir_pv(), 0)
		b["bas"] = minf(b["bas"], float(stats.pv_courants) / stats.pv_max)
		# Plus de sol à moins de 80 m : il est au moins à 80 m (_sol rendrait sa propre place, donc 0).
		var ou_il_est: Vector3 = volant._dragon.corps().global_position
		var sous_lui: Variant = _attaques.sol_sous(ou_il_est)
		b["haut"] = ou_il_est.y - (sous_lui as Vector3).y if sous_lui != null else 80.0
		if not vol.en_vol_de_combat() and not aux_tornades:
			vide = 0.0
			active = ""
			continue
		b["s"] += PAS
		if volant.cible != null:
			var loin: float = _heros.global_position.distance_to(volant.cible.global_position)
			portee["arme" if combat._a_portee(volant.cible, Catalogue.obtenir_capacite("coup_puissant")["portee"]) \
				else "pres" if loin < pres else "loin"] += PAS
			if _bavard and int(b["s"] / 2.0) != int((b["s"] - PAS) / 2.0):
				var ecart: Vector3 = volant.cible.global_position - _heros.global_position
				var sous_lui: Vector3 = _attaques._sol(volant.cible.global_position)
				_dire("à %.0f s : cible à %.1f m à plat, %+.1f m en hauteur ; héros à %.0f m du sol, lui %s ; pas %s, palier %d, vie %d %%" % [b["s"],
					Vector2(ecart.x, ecart.z).length(), ecart.y, _heros.global_position.y - _attaques._sol(_heros.global_position).y,
					"sans sol dessous" if sous_lui == volant.cible.global_position else "à %.0f m du sol" % (volant.cible.global_position.y - sous_lui.y),
					_duel.vol.Pas.keys()[_duel.vol.pas], _duel.vol.palier(), roundi(100.0 * vie.obtenir_pv() / vie.obtenir_pv_max())])
		if b["s"] >= ultime_a and volant.cible != null and volant.cible.est_vivant():
			ultime_a = INF
			var fois: float = volant.cible.get("fois") if volant.cible.get("fois") != null else 1.0
			CoupDonne.porter(volant.cible, roundi(ULTIME_S * sans_ultime / b["s"] / fois), false)
		# Ce qu'il fait en ce moment, sur l'ancien vol comme sur le nouveau.
		var fait: String = "crachat" if volant._geste == "" and int(_duel.vol._boules) > 0 else volant._geste
		if _duel.vol.occupe():
			fait = "charge en vol"
		if fait != "" and "_derniere" in _duel.vol:
			fait = _duel.vol._derniere
		if fait == "":
			vide += PAS
			b["vide"] = maxf(b["vide"], vide)
		else:
			vide = 0.0
			if fait != active:
				b["attaques"][fait] = b["attaques"].get(fait, 0) + 1
				b["repetees"] += int(fait == derniere)
				derniere = fait
		active = fait
	Pilote.tout_relacher()
	combat.get_node("CoupAutomatique").frappe.disconnect(sur_auto)
	combat.capacite_lancee.disconnect(sur_sort)
	if aux_tornades:
		print("     aux tornades : %d fois dans une tornade, %d fois jeté à pied, %d envols sur un souffle chaud, %.0f s au sol" % [
			b["tornades"], b["jetes"], b["souffles"], b["sol"]])
		print("     le pilote : %.0f m du sol en moyenne ; %d tornades visées puis manquées ; piqués : %d vus, %d reçus ; crachats : %d vus, %d reçus ; coups reçus %s" % [
			b["hauteur"] / maxf(b["s"], 1.0), b["manquees"], b["piques_vus"], b["pris"].get("piqué", 0),
			b["crachats_vus"], b["pris"].get("crachat", 0), b["pris"]])
	print("     temps : à portée d'arme %d %%, à moins de %.0f m %d %%, plus loin %d %% ; %d par s ; %d coups automatiques (%d), sorts %s" % [
		roundi(100.0 * portee["arme"] / maxf(b["s"], 1.0)), pres, roundi(100.0 * portee["pres"] / maxf(b["s"], 1.0)),
		roundi(100.0 * portee["loin"] / maxf(b["s"], 1.0)), roundi((au_depart - vie.obtenir_pv()) / maxf(b["s"], 1.0)), auto[0], auto[1], sorts])
	b["gagne"] = volant.cible == null or not volant.cible.est_vivant()
	b["vols"] = vols
	b["par_minute"] = b["attaques"].values().reduce(func(x: int, y: int) -> int: return x + y, 0) * 60.0 / maxf(b["s"], 1.0)
	print("     duel en vol %d : %s en %.0f s, %d vol(s), %.1f attaques par minute %s, plus long vide %.1f s, reçues %s, vie au plus bas %d %%, %d points de vie retirés sur %d, dont %d par ses coups" % [graine,
		"gagné" if b["gagne"] else "perdu", b["s"], vols, b["par_minute"], b["attaques"], b["vide"], b["pris"], roundi(b["bas"] * 100.0),
		au_depart - vie.obtenir_pv(), vie.obtenir_pv_max(), roundi(sans_ultime)])
	return b
## Un enchaînement serré : quatre murs et un piqué en quinze secondes,
## le joueur qui court entre eux. Chaque mur le suit jusqu'à se figer. Sans le calcul
## d'avance, des feux s'éteignent après coup ; avec lui, presque jamais, et le feu qui brûle
## ne prend pas plus de 60 % du terrain.
const COURSE := [[0.0, 44.0, -101.0], [2.8, 33.0, -85.0], [5.7, 40.6, -81.1], [6.7, 42.5, -81.3], [7.7, 38.2, -75.9],
	[8.7, 34.2, -77.4], [9.7, 33.4, -76.7], [10.8, 29.0, -75.4], [11.8, 25.1, -83.6], [12.8, 19.7, -85.1],
	[13.9, 16.8, -90.0], [14.9, 16.8, -92.8], [15.9, 22.7, -99.2], [18.0, 30.0, -99.0]]
const MURS := [[0.0, 113.0], [2.8, -157.0], [10.7, -135.0], [13.5, -157.0]]  # secondes, degrés
const PIQUE_A := [9.4, 33.0, -86.0]

func _feu_avant() -> void:
	var bilan := {}
	for prevoir: bool in [false, true]:
		await _ouvrir()
		_duel.reglages["fermer"]["prevoir"] = prevoir
		await _placer(12.0)
		_attaques.etape = 1
		_attaques.reprendre(0.0)
		_boss.traquer()
		await _images(20)
		_boss.set_physics_process(false)
		_duel.set_physics_process(false)  # c'est le test qui pose les murs
		for feu in _duel._feux():
			feu.retirer()
		_duel.corrections = 0
		var pire := 0.0
		var trop := 0.0
		var murs := 0
		var pique := false
		var heure := 0.0
		_heros.set_physics_process(false)
		while heure < 18.0:
			var k := 0
			while k < COURSE.size() - 2 and COURSE[k + 1][0] <= heure:
				k += 1
			var part: float = clampf((heure - COURSE[k][0]) / (COURSE[k + 1][0] - COURSE[k][0]), 0.0, 1.0)
			var ou := Vector3(lerpf(COURSE[k][1], COURSE[k + 1][1], part), 12.0, lerpf(COURSE[k][2], COURSE[k + 1][2], part))
			_heros.global_position = _attaques._sol(ou) + Vector3.UP * 0.05
			if murs < MURS.size() and heure >= MURS[murs][0]:
				var angle := deg_to_rad(MURS[murs][1])
				_duel.fermeture = Vector3(sin(angle), 0.0, cos(angle))
				_attaques.lancer_mur()
				_duel.fermeture = Vector3.ZERO
				murs += 1
			if not pique and heure >= PIQUE_A[0]:
				pique = true
				_attaques.zone_centre = _attaques._sol(Vector3(PIQUE_A[1], 12.0, PIQUE_A[2]))
				_attaques._allumer_la_flaque()
			await physics_frame
			_duel.espace.mesurer_tout(_heros, _duel._feux(), _attaques._horloge)
			_duel._tenir_la_limite(PAS)
			var brulent: Array = _duel._feux().filter(func(a: Node3D) -> bool: return a.debut <= _attaques._horloge)
			_duel.espace.mesurer_tout(_heros, brulent, _attaques._horloge)
			var feu: float = _duel.espace.part_brulee()
			pire = maxf(pire, feu)
			trop += PAS if feu > 0.6 else 0.0
			heure += PAS
		_heros.set_physics_process(true)
		bilan[prevoir] = [_duel.corrections, pire, trop]
		print("     %s : %d correction(s) après coup, feu %d %% au pire, %.2f s au-dessus de 60 %%, %d feux à la fin" % [
			"calcul d'avance" if prevoir else "sans calcul d'avance", _duel.corrections, roundi(pire * 100.0), trop, _duel._feux().size()])
	_verifier(bilan[false][0] > 0, "sans le calcul d'avance, le défaut est là : %d feux éteints après coup" % bilan[false][0])
	_verifier(bilan[true][0] <= 1 and bilan[true][0] < bilan[false][0], "avec lui, %d" % bilan[true][0])
	_verifier(bilan[true][2] <= 0.15, "le feu qui brûle ne dépasse pas 60 %% (%.2f s)" % bilan[true][2])


# Les deux dragons et leur duel, après une commande qui les a recréés.
func _retrouver() -> void:
	_boss = _evenement._corps_du_boss()
	_duel = get_first_node_in_group("duel_dragons")
	_attaques = get_first_node_in_group("dragon_attaques")


## Chaque moment n'ouvre sa roche que par ce qu'il demande ; un gros coup ne saute aucun
## moment ; elle ne tire que ses attaques et ses coups à deux ; elle ne se relève pas.
func _moments() -> void:
	await _ouvrir()
	await _placer(9.0)
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_evenement._regler_la_vie(_boss)
	_boss.traquer()
	await _images(10)
	_verifier(_duel.mene() and _duel.moments.rang == 0, "pleine vie : premier moment")
	var tous: Array = _duel.moments.tous()
	var connues := ["charge dans un mur", "charge dans le feu", "piqué de Vorndrak", "runes renvoyées", "dispute"]
	for noeud: Node in [_boss, _duel, _attaques]:
		noeud.set_physics_process(false)
	for i in tous.size():
		_verifier(_duel.moments.rang == i, "moment %d : %s" % [i + 1, tous[i]["nom"]])
		for evenement: String in connues:
			_duel._ouverte = 0.0
			_duel.ouvrir_la_roche(2.0, evenement)
			_verifier(_duel.est_ouverte() == (evenement in tous[i]["ouvre"]), "« %s » : %s" % [evenement,
				"ouvre sa roche" if _duel.est_ouverte() else "ne l'ouvre pas"])
		_duel._ouverte = 0.0
		var tires := {}
		for k in 60:
			tires[_duel.moments.coup_a_deux(tous[i]["ensemble"], "")] = true
			for nom: String in _duel.moments.garder(["charge", "souffle long", "météorites", "coup de pied"]):
				if not nom in tous[i]["attaques"]:
					tires["interdit : " + nom] = true
		_verifier(tires.keys().all(func(n: String) -> bool: return n in tous[i]["ensemble"]) and tires.size() == tous[i]["ensemble"].size(),
			"ses coups à deux varient : %s" % [tires.keys()])
		if i == tous.size() - 1:
			break
		_duel._ouverte = 10.0
		_boss.subir_degats(_boss.pv_max * 2)
		_verifier(_boss.est_vivant() and absf(float(_boss.personnage.obtenir_pv()) / _boss.pv_max - float(tous[i]["jusqu_a"])) < 0.01,
			"un coup énorme s'arrête au seuil : %.0f %% de vie" % (100.0 * _boss.personnage.obtenir_pv() / _boss.pv_max))
		_duel.moments.suivre()
	var fentes: int = _duel.moments._fentes.size()
	_verifier(fentes == tous.size() - 1, "%d fentes de braise dans son dos au dernier moment" % fentes)
	_duel._ouverte = 10.0
	for noeud: Node in [_boss, _duel, _attaques]:
		noeud.set_physics_process(true)
	_boss.subir_degats(_boss.pv_max * 2)
	await _images(30)
	_verifier(not _boss.est_vivant(), "au dernier moment, elle meurt")


## /dragons montee : Cethiel est morte, le héros est au pied de l'escalier, le chemin est
## ouvert, et la première île appelle son gardien quand on y pose le pied.
func _montee() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons montee")
	await _images(90)
	_retrouver()
	var pied := get_first_node_in_group("pied_escalier_iles") as Node3D
	_verifier(_evenement._boss_vaincu() and pied != null and not _evenement._barriere.fermee, "Cethiel vaincue, l'escalier est ouvert")
	var loin := Vector2(_heros.global_position.x - pied.global_position.x, _heros.global_position.z - pied.global_position.z).length()
	_verifier(loin < 10.0 and _heros.global_position.y < 6.0, "le héros est au pied de l'escalier (%.0f m)" % loin)
	var gardiens: Node = get_first_node_in_group("gardiens_iles")
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	_verifier(gardiens.en_garde and gardiens.gagnees.is_empty() and gardiens.barrieres.size() == 6, "%d îles gardées, aucune gagnée" % gardiens.barrieres.size())
	_heros.get_node("CombatJoueur").intouchable = true
	_heros.global_position = iles.to_global(iles.centre(0)) + Vector3.UP * 0.3
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	for i in 600:
		await physics_frame
		if is_instance_valid(gardiens.gardien):
			break
	_verifier(is_instance_valid(gardiens.gardien), "sur la première île, son gardien arrive")
	if is_instance_valid(gardiens.gardien):
		gardiens.gardien._mourir()
	await _images(60)
	_verifier(gardiens.gagnees.size() == 1, "vaincu, l'île est gagnée et le pont s'ouvre")
	_heros.get_node("CombatJoueur").intouchable = false


## arreter() : un essai de /dragons finit dans l'image, au lac comme en vol, sans rien coûter
## au héros. Une vraie vague n'est jamais « en essai ».
func _arret() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	var groupe := &"essai_en_cours"
	_verifier(get_nodes_in_group(groupe).is_empty(), "sans /dragons, aucun essai en cours")
	_duel.arreter("pour rien")
	_verifier(_duel.is_inside_tree(), "hors essai, arreter() ne fait rien")
	var place: Vector3 = _heros.global_position
	var bulle: Node = get_first_node_in_group("postes_ennemis")
	for ou: String in ["1", "vol", "1"]:
		Commandes.executer("/dragons " + ou)
		await _images(240)
		_retrouver()
		_verifier(get_nodes_in_group(groupe) == [_duel], "/dragons %s : un essai est en cours" % ou)
		var vol: Node = _heros.get_node("VolPlane")
		if ou == "vol":
			vol.decoller({"duree_combat": 45.0}, true, "test")
			await _images(200)
			_verifier(vol.actif(), "le héros vole")
		_personnage().restaurer_tout()
		_personnage().modifier_pv(-roundi(_personnage().obtenir_pv_max() * 0.4))
		_personnage().immortel = true
		var pv: int = _personnage().obtenir_pv()
		var ancien := _duel
		_duel.arreter("test")
		_verifier(get_nodes_in_group(groupe).is_empty() and not vol.actif(), "arrêté dans l'image, le héros ne vole plus")
		_verifier(_personnage().obtenir_pv() == pv and _personnage().immortel, "sa vie (%d) et /immortel sont gardés" % pv)
		_verifier(_heros.global_position.distance_to(place) < 3.0 or get_first_node_in_group("retour_sur") != null, "il est revenu là où il était")
		if is_instance_valid(ancien) and ancien.is_inside_tree():
			ancien.arreter("encore")
		if ou == "vol":  # relancé dans la même image, comme /dragons pendant un essai
			_verifier(Commandes.executer("/dragons 2").begins_with("Cethiel"), "/dragons repart dans l'image où l'essai s'arrête")
			await _images(90)
			_retrouver()
			_verifier(get_nodes_in_group(groupe) == [_duel] and _duel.moments.rang == 1, "et le nouvel essai est au moment 2")
			_duel.arreter("test")
		await _images(30)
		_retrouver()
		_verifier(not _evenement.est_la_manche() and not _duel.mene(), "l'évènement est refermé, les dragons ne se battent plus")
		_verifier(_duel._feux().is_empty() and not _evenement._acteur("dragon_volant").visible and not _evenement._acteur("boss").visible,
			"ni feu ni dragon en vue")
		_verifier(bulle._postes.all(func(p) -> bool: return not p.fuit), "les squelettes du lac peuvent revenir")
		_personnage().immortel = false


## Ses deux créatures : une seule fois, au bon moment. Le gardien vivant, rien n'ouvre sa roche ;
## le voleur abattu près d'elle, chargé, l'ouvre ; loin d'elle, non. Le moment passé, ils partent.
## Des infernaux, sortis des cratères de ses météorites ; et ses petits dragons, encore permis.
func _couvee() -> void:
	for cas: Array in [["infernaux", false], ["infernaux", true], ["petits", false]]:
		var corps: String = cas[0]
		var loin: bool = cas[1]
		print("     ", corps, ", loin d'elle" if loin else "")
		await _ouvrir()
		_duel.reglages["dragonnets"]["corps"] = corps
		var crateres: Array[Vector3] = []
		_evenement.reprise_imposee = false
		var rang: int = _duel.moments.tous().find_custom(func(m: Dictionary) -> bool: return m.get("couvee", false))
		if not loin:
			_verifier(rang == 3 and _duel.moments.tous().size() == 6, "la couvée est le quatrième moment, sur six")
			Commandes.executer("/dragons 1")
			await _images(240)
			_retrouver()
			_verifier(_duel.couvee.vivants().is_empty(), "au premier moment : aucun petit")
		Commandes.executer("/dragons %d" % (rang + 1))
		await _images(150)
		_retrouver()
		_boss._salve.tombee.connect(func(_rang: int, centre: Vector3) -> void: crateres.append(centre))
		_heros.get_node("CombatJoueur").intouchable = true
		for i in 1800:
			if _duel.couvee.vivants().size() == 2:
				break
			await physics_frame
		var petits: Array = _duel.couvee.vivants()
		_verifier(petits.size() == 2 and petits[0].role == 0 and petits[1].role == 1, "deux %s, un gardien et un voleur (%d)" % [corps, petits.size()])
		if petits.size() != 2:
			continue
		if corps == "infernaux":
			var ouverts := _scene.find_children("Meteorite*", "", true, false).filter(func(c: Node) -> bool: return "etape" in c)
			_verifier(ouverts.size() == 2 and petits.all(func(p: Node3D) -> bool:
				return ouverts.any(func(c: Node3D) -> bool: return Vector2(c.global_position.x - p.global_position.x, c.global_position.z - p.global_position.z).length() < 1.0)),
				"chacun sort d'un cratère (%d)" % ouverts.size())
			print("     %d boules de sa salve sont tombées" % crateres.size())
			_verifier(not petits[1].est_sorti(), "il sort encore de terre : on le voit monter")
		_duel.ouvrir_la_roche(5.0, "runes volées")
		_verifier(_duel.couvee.protege() and not _duel.est_ouverte(), "le gardien vivant, sa roche reste fermée")
		var annonces := 0
		var portees := 0
		for i in 60 * 16:
			await physics_frame
			annonces += int(not _duel.couvee.menaces().is_empty())
			portees = maxi(portees, petits[1].portees)
		_verifier(portees >= 1, "le voleur a pris %d rune(s)" % portees)
		_verifier(annonces > 30, "le gardien annonce ses plongeons (%d images de braise)" % annonces)
		_verifier(petits.all(func(p: Node3D) -> bool:
			var haut: float = p.global_position.y - _attaques._sol(p.global_position + Vector3.UP * 4.0).y
			return haut > 0.0 if corps == "petits" else absf(haut) < 0.6), "ils volent au-dessus du sol" if corps == "petits" else "ils marchent sur le sol")
		petits[0].subir_degats(100000000)
		await _images(5)
		_verifier(not _duel.couvee.protege() and not _duel.est_ouverte(), "le gardien tombé, sa roche peut s'ouvrir")
		petits[1].portees = 3
		petits[1].set_physics_process(false)
		petits[1].global_position = _attaques._sol(_boss.global_position + _boss.avant() * (40.0 if loin else 9.0) + Vector3.UP * 6.0) + Vector3.UP * 1.4
		var vie: int = _boss.personnage.obtenir_pv()
		petits[1].subir_degats(100000000)
		await _images(3)
		_verifier(_duel.est_ouverte() != loin and (_boss.personnage.obtenir_pv() < vie) != loin, "le voleur tombe %s : sa roche %s" % [
			"loin d'elle" if loin else "près d'elle, avec trois runes", "reste fermée" if loin else "s'ouvre, et elle perd de la vie"])
		if loin:
			continue
		_duel.moments.rang = rang + 1
		_duel.moments.passe.emit(rang + 1, "la dispute")
		await _images(120)
		_verifier(_duel.couvee.vivants().is_empty(), "le moment passé, plus aucun petit")


## /immortel dans le vrai combat : un héros qui ne fait rien, à chaque moment puis en vol, et
## chaque attaque de la fiche sur un héros à 2 points de vie. Chaque dragon seul : test_immortel.gd.
func _immortel() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	var releve := {"morts": 0, "bas": 999999, "arretes": {}}
	var suivre := func(pv: int, _maximum: int) -> void:
		releve["bas"] = mini(releve["bas"], pv)
		releve["morts"] += int(pv <= 0)
	_personnage().pv_change.connect(suivre)
	var dit: String = Commandes.executer("/immortel")
	_verifier(_personnage().immortel and _duel != null, "à deux : « %s »" % dit)
	for moment in range(1, _duel.moments.tous().size() + 1):
		Commandes.executer("/dragons %d" % moment)
		await _images(150)
		_retrouver()
		await _encaisser(40.0, releve["arretes"])
	Commandes.executer("/dragons vol")
	await _images(90)
	_retrouver()
	_heros.get_node("VolPlane").decoller(_duel.vol.reglages_du_vol(), true, "test")
	await _encaisser(40.0, releve["arretes"])
	_verifier(releve["morts"] == 0 and releve["arretes"].size() >= 3,
		"à chaque moment et en vol : aucune mort, coups arrêtés à 1 point de vie : %s" % releve["arretes"])
	for attaque: String in _duel.reglages["attaques"]:
		_duel.coups.tout_oublier()
		_personnage().definir_pv(2)
		await _images(2)
		_duel.coups.toucher_le_joueur(_auteur(attaque), attaque)
		_verifier(_personnage().obtenir_pv() == 1, "« %s » sur 2 points de vie : il en reste %d" % [attaque, _personnage().obtenir_pv()])
		await _images(5)
	_verifier(releve["morts"] == 0 and releve["bas"] == 1, "la vie n'est jamais passée sous 1 (au plus bas : %d)" % releve["bas"])
	_personnage().pv_change.disconnect(suivre)
	Commandes.executer("/immortel")
	_verifier(not _personnage().immortel, "/immortel s'éteint")


# Il ne bouge pas ; à 1 point de vie, on note le coup et on lui rend sa vie.
func _encaisser(secondes: float, arretes: Dictionary) -> void:
	var combat: Node = _heros.get_node("CombatJoueur")
	for i in int(secondes * 60.0):
		await physics_frame
		if _personnage().obtenir_pv() <= 1:
			arretes[combat.derniere_attaque] = arretes.get(combat.derniere_attaque, 0) + 1
			_personnage().restaurer_tout()


func _auteur(attaque: String) -> String:
	return "cethiel" if attaque in ["coup de pied", "souffle", "charge", "griffes", "météorite"] else "vorndrak"


## Au journal de combat, chaque attaque à deux porte le nom de son dragon, le sien et sa part
## de vie. Chaque dragon seul : test_journal_combat.gd.
func _journal() -> void:
	await _ouvrir()
	_attaques.reglages["actives"] = false
	_boss.process_mode = Node.PROCESS_MODE_DISABLED
	var debug: Node = root.get_node("Debug")
	var avant: Dictionary = debug._modules.duplicate()
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	journal.verbosite = "minimal"
	root.add_child(journal)
	debug._modules["log"] = journal
	var module: Node = load("res://scripts/debug_combat.gd").new()
	root.add_child(module)
	debug._modules["combat"] = module
	var lignes: Array[String] = []
	var ecouter := func(ligne: String) -> void:
		if "[DEGATS]" in ligne and "-> joueur" in ligne:
			lignes.append(ligne)
	debug.ligne_notee.connect(ecouter)
	await _images(5)
	for attaque: String in _duel.reglages["attaques"]:
		_duel.coups.tout_oublier()
		_personnage().restaurer_tout()
		await _images(30)
		module.tout_ecrire()
		lignes.clear()
		_duel.coups.toucher_le_joueur(_auteur(attaque), attaque)
		module.tout_ecrire()
		var debut := "[DEGATS] %s -> joueur : %s " % [debug.id_de(_duel.corps(_auteur(attaque))), attaque]
		var pris := ", pris %d," % roundi(_personnage().obtenir_pv_max() * _duel.coups.prix(attaque))
		_verifier(lignes.size() == 1 and lignes[0].begins_with(debut) and pris in lignes[0] and not "MORT" in lignes[0],
			"au journal, %s : %s" % [attaque, lignes])
	debug.ligne_notee.disconnect(ecouter)
	var fichiers: Array = [journal._chemin_fichier, module.chemin]
	debug._modules = avant
	module.free()
	journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)


## Vorndrak posé, à chaque moment : chaque coup du joueur lui retire de la vie. À
## « envol_part », il s'arrache du sol ; il n'y meurt jamais, et meurt en l'air.
func _pose() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	var messages := []
	var passages := 0
	for rang: int in _duel.moments.tous().size():
		Commandes.executer("/dragons %d" % (rang + 1))
		await _images(100)
		_retrouver()
		_heros.get_node("CombatJoueur").intouchable = true
		var volant: Node = _duel.combat
		var cible: Node3D = volant.cible
		cible.coup_dans_le_vide.connect(func() -> void:
			if not _duel.retire():
				messages.append(rang))
		await _poser_vorndrak()
		var pertes := []
		for coup in 4:
			var avant: int = cible.personnage.obtenir_pv()
			CoupDonne.porter(cible, 700, false)
			pertes.append(avant - cible.personnage.obtenir_pv())
			await physics_frame
		_verifier(_attaques.phase == _attaques.Phase.AU_SOL and pertes == [700, 700, 700, 700], "moment %d, posé : chaque coup compte %s" % [rang + 1, pertes])
		# Remonté : un tir depuis le sol compte aussi, une fois.
		_attaques._temps = 99.0
		for i in 60 * 8:
			if not _attaques.phase in [_attaques.Phase.AU_SOL, _attaques.Phase.REMONTEE]:
				break
			await physics_frame
		await physics_frame
		var en_l_air: int = cible.personnage.obtenir_pv()
		CoupDonne.porter(cible, 700, false)
		_verifier(not cible.au_sol and en_l_air - cible.personnage.obtenir_pv() == 700, "moment %d, en l'air, frappé du sol : %d" % [rang + 1, en_l_air - cible.personnage.obtenir_pv()])
		# À 5 % : il s'arrache du sol.
		await _poser_vorndrak()
		cible.personnage.definir_pv(roundi(cible.personnage.obtenir_pv_max() * 0.06))
		cible.subir_degats(roundi(cible.personnage.obtenir_pv_max() * 0.02))
		await _images(6)
		_verifier(_attaques.phase != _attaques.Phase.AU_SOL and cible.est_vivant(), "moment %d : à %d %% de vie, il s'arrache du sol" % [
			rang + 1, roundi(100.0 * cible.personnage.obtenir_pv() / cible.personnage.obtenir_pv_max())])
		# Avant Cethiel : il se retire, elle continue seule, il revient à sa mort.
		var reste: int = cible.personnage.obtenir_pv()
		var part_restante: float = float(reste) / cible.personnage.obtenir_pv_max()
		# Il part en rasant le héros, s'il a le ciel libre ; jamais d'un bond. Mesuré depuis là où
		# était le héros à cet instant : Cethiel peut le bousculer de quelques mètres entre-temps.
		var place := _heros.global_position
		var pres := Vector2(INF, 0.0)
		var bond := 0.0
		var libre: bool = not _duel._passage.is_empty()
		var avant_lui: Vector3 = _duel.combat._dragon.corps().global_position
		for i in 60 * 7:
			await physics_frame
			var lui: Vector3 = _duel.combat._dragon.corps().global_position
			var a_plat := Vector2(lui.x - place.x, lui.z - place.z).length()
			if a_plat < pres.x:
				pres = Vector2(a_plat, lui.y - place.y)
			bond = maxf(bond, lui.distance_to(avant_lui) * 60.0)
			avant_lui = lui
		passages += int(libre)
		_verifier(bond < 90.0 and (not libre or pres.x < 2.0 and pres.y > 8.0 and pres.y < 22.0), "moment %d : il part %s (au plus près : %.1f m à plat, %.0f m plus haut), %.0f m/s au plus" % [
			rang + 1, "en passant au-dessus du héros" if libre else "sans passage, le ciel est pris", pres.x, pres.y, bond])
		var loin: float = cible.global_position.distance_to(_heros.global_position)
		_verifier(_duel.retire() and not _duel.mene() and _boss.enerve and loin > 60.0 and _attaques.phase == _attaques.Phase.REPOS,
			"moment %d : il s'est retiré à %.0f m, Cethiel est seule et énervée" % [rang + 1, loin])
		var choisies := []
		_duel.attaque_choisie.connect(func(a: String) -> void: choisies.append(a))
		# Il reste visible : aucun décor devant lui, la plupart du temps.
		var vu := 0
		for i in 25:
			await _images(20)
			var ligne := PhysicsRayQueryParameters3D.create(_heros.global_position + Vector3.UP * 2.0, volant._dragon.corps().global_position, Calques.OBSTACLES, [_heros.get_rid()])
			vu += int(_heros.get_world_3d().direct_space_state.intersect_ray(ligne).is_empty())
		_verifier(vu >= 18, "retiré, on le voit %d fois sur 25" % vu)
		_verifier(cible.hors_d_atteinte() and _heros.get_node("Ciblage").cible_actuelle() != cible, "on ne le vise plus")
		var raisons := []
		var ecouter := func(_c: Node3D, _s: String, _v: int, _p: int, evite: String, _k: bool) -> void: raisons.append(evite)
		root.get_node("Joueur").coup_donne.connect(ecouter)
		CoupDonne.porter(cible, 700, false)
		root.get_node("Joueur").coup_donne.disconnect(ecouter)
		_verifier(raisons == ["s'envole"] and cible.personnage.obtenir_pv() == reste, "un coup perdu au loin ne lui fait rien et n'écrit rien")
		await _images(60 * 12)
		_verifier(choisies.size() >= 2 and _duel.retire(), "elle attaque seule : %s" % [choisies])
		if rang in [1, 4]:
			_boss.retenir_mort = false
			_boss.personnage.definir_pv(1)
			_duel._ouverte = 5.0
			_boss.subir_degats(5000)
			await _images(60 * 8)
			_verifier(not _boss.est_vivant() and not _duel.retire() and cible.toujours_ciblable,
				"elle tombe : il revient")
			# Sa vie suit le niveau du héros, qui vient d'en gagner : c'est la part qui reste.
			var part: float = float(cible.personnage.obtenir_pv()) / cible.personnage.obtenir_pv_max()
			_verifier(absf(part - part_restante) < 0.005, "avec la vie qui lui restait : %.1f %% contre %.1f" % [part * 100.0, part_restante * 100.0])
			loin = cible.global_position.distance_to(_heros.global_position)
			_verifier(loin < 75.0, "il est de retour, à %.0f m" % loin)
	# Mort avant elle (/kill) : le combat ne reste pas bloqué, sa mort à elle est la victoire.
	Commandes.executer("/dragons 2")
	await _images(100)
	_retrouver()
	_duel.combat.cible.plancher = 0
	_duel.combat.cible.subir_degats(100000000)
	await _images(120)
	_verifier(not _duel.combat.cible.est_vivant() and _duel.seule() and "charge dans un mur" in _duel.moments.fiche()["ouvre"], "Vorndrak mort d'abord : elle se bat seule, et sa roche peut encore s'ouvrir")
	_boss.personnage.definir_pv(1)
	_boss.subir_degats(5000)
	await _images(120)
	_verifier(_evenement.memoire.etat.get("cycle_fini", false), "elle tombe : c'est la victoire")
	# Un coup énorme, posé : il n'y meurt pas.
	Commandes.executer("/dragons 2")
	await _images(100)
	_retrouver()
	await _poser_vorndrak()
	var lui: Node3D = _duel.combat.cible
	lui.subir_degats(100000000)
	_verifier(lui.est_vivant() and lui.personnage.obtenir_pv() == 1, "un coup énorme au sol : il lui reste %d point de vie" % lui.personnage.obtenir_pv())
	_verifier(messages.is_empty(), "aucun coup annulé, aucun « Il faut l'attaquer en vol » (%d)" % messages.size())
	_verifier(passages >= 3, "il a trouvé le ciel libre %d fois sur %d" % [passages, _duel.moments.tous().size()])


# Un piqué de Vorndrak à dix mètres du joueur, jusqu'à ce qu'il soit posé.
func _poser_vorndrak() -> void:
	for essai in 40:
		if _duel._piquer(_attaques._sol(_heros.global_position + Vector3(10.0, 3.0, 0.0))):
			break
		await _images(15)
	for i in 600:
		if _attaques.phase == _attaques.Phase.AU_SOL:
			break
		await physics_frame
	await physics_frame


## Après elle : le chemin s'ouvre, le tremplin s'allume, le vol dure assez, Vorndrak
## charge, meurt en l'air et tombe. Un premier vol raté garde sa vie et allume un tremplin
## au bord du lac.
func _vol() -> void:
	# Le vol de combat sans fin et ses tremplins : la carte de jeu, sans les tornades (celles-ci :
	# en_vol, et test_tornades.gd).
	var sans_avant := _sans
	_sans = _sans.duplicate()
	_sans.append("tornades_vorndrak")
	await _vol_sans_tornades()
	_sans = sans_avant
	Catalogue.forcer_systeme("tornades_vorndrak", not ("tornades_vorndrak" in _sans))


func _vol_sans_tornades() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	var dit: String = Commandes.executer("/dragons vol")
	await _images(90)
	_retrouver()
	_verifier(_evenement._boss_vaincu(), "« %s » : Cethiel est vaincue, le chemin est ouvert" % dit)
	_verifier(is_instance_valid(_evenement._barriere) and not _evenement._barriere.fermee, "la barrière de l'escalier est ouverte")
	var volant: Node = _duel.combat
	var pv_max: int = volant.cible.personnage.obtenir_pv_max()
	var tremplin: Node3D = get_nodes_in_group("tremplin").filter(func(t: Node) -> bool: return t.vol_de_combat and not t.eteint).front()
	_verifier(tremplin != null, "un tremplin de combat est allumé")
	if tremplin == null:
		return
	# Un vol où il ne fait rien.
	var gagnees: int = get_first_node_in_group("gardiens_iles").gagnees.size()
	_heros.get_node("CombatJoueur").intouchable = true
	var vol: Node = _heros.get_node("VolPlane")
	vol.decoller(tremplin.reglages_propres, true, "test")
	var tenu := 0.0
	var paliers := 0
	for i in 60 * 90:
		await physics_frame
		tenu += PAS if vol.en_vol_de_combat() else 0.0
		paliers = maxi(paliers, _duel.vol.palier())
	_verifier(tenu > 80.0 and vol.en_vol_de_combat() and vol.sans_fin, "le combat engagé, rien ne coupe le vol : %.0f s, il dure encore" % tenu)
	_verifier(paliers >= 2 and _duel.vol._presse() < 0.9, "et Vorndrak s'enrage : palier %d, attentes × %.2f" % [paliers, _duel.vol._presse()])
	# Touchable, et Vorndrak presque mort : ses coups font mal, le vol continue quand même.
	_heros.get_node("CombatJoueur").intouchable = false
	_personnage().restaurer_tout()
	volant.cible.personnage.definir_pv(roundi(pv_max * 0.03))
	var recus := []
	var compter := func(_qui: String, attaque: String) -> void: recus.append(attaque)
	_duel.coups.joueur_touche.connect(compter)
	var coupe := 0
	for i in 60 * 60:
		await physics_frame
		if _personnage().obtenir_pv() < _personnage().obtenir_pv_max() * 0.7:
			_personnage().restaurer_tout()
		coupe += int(not vol.en_vol_de_combat())
	_duel.coups.joueur_touche.disconnect(compter)
	volant.cible.personnage.definir_pv(pv_max)
	_verifier(recus.size() >= 4 and coupe == 0 and vol.sans_fin, "à 3 %% de sa vie, %d coups reçus en une minute : le vol continue" % recus.size())
	# Il touche le sol : là seulement, il se pose.
	_heros.get_node("CombatJoueur").intouchable = true
	_heros.global_position = _attaques._sol(Vector3(128.0, 5.0, -78.0)) + Vector3.UP * 0.3
	_heros.velocity = Vector3.DOWN * 2.0
	_heros.reset_physics_interpolation()
	Input.action_press("descendre")
	for i in 60 * 40:
		await physics_frame
		if not vol.actif():
			break
	Input.action_release("descendre")
	await _images(30)
	var second: Node3D = _duel.vol._tremplin
	_verifier(is_instance_valid(second), "posé sans l'avoir tué : un tremplin s'allume au bord du lac")
	_verifier(volant.cible.est_vivant() and not _boss.est_vivant(), "Vorndrak vit encore, Cethiel ne se relève pas")
	_verifier(get_first_node_in_group("gardiens_iles").gagnees.size() == gagnees and gagnees >= 6, "les %d gardiens vaincus ne reviennent pas" % gagnees)
	_heros.get_node("CombatJoueur").intouchable = false
	await _dix_coups(volant)
	# Un vol où il se bat. « vie_au_vol=0.5 » : il y arrive déjà blessé.
	var bilan := await _se_battre_en_vol(0)
	_verifier(volant.situation != volant.Situation.VIVANT and bilan["haut"] > 6.0, "il meurt en l'air, à %.0f m de haut" % bilan["haut"])
	for i in 60 * 90:
		await physics_frame
		if not vol.actif() and volant.situation != volant.Situation.CHUTE:
			break
	# La victoire se dit quand il touche terre : la voile fermée, il peut encore tomber de haut.
	var tombe := 0.0
	while tombe < 20.0 and not _evenement.memoire.etat.get("cycle_fini", false):
		if fmod(tombe, 2.0) < PAS:
			print("     après le vol, %.0f s : à %.1f m du sol, au sol %s, vol actif %s, phase %s, scène en cours %s, vie %d, en %s" % [tombe,
				_heros.global_position.y - _attaques._sol(_heros.global_position).y, _heros.is_on_floor(), vol.actif(),
				_evenement.memoire.etat.get("phase", "combat"), _evenement._en_cours, _personnage().obtenir_pv(), _heros.global_position.snappedf(0.1)])
		await physics_frame
		tombe += PAS
	_verifier(_evenement.memoire.etat.get("cycle_fini", false), "posé : c'est la victoire, une seule boucle (%.1f s après le vol)" % tombe)
	_verifier(pv_max == 0 or volant.cible == null or volant.cible.global_position.y < 14.0 or not Catalogue.systeme_actif("chute_au_sol"), "son corps est au sol")


## Les squelettes postés au bord du lac fuient quand le combat commence, à la vue du joueur,
## sans rien lui donner, et reviennent après, jamais sur lui.
func _fuite() -> void:
	var avant := _ennemis
	_ennemis = true
	await _ouvrir()
	_ennemis = avant
	var bulle: Node = get_first_node_in_group("postes_ennemis")
	var centre := Vector3(100.0, 0.0, -105.0)
	var rayon: float = _duel.reglages["alentours"]["rayon_m"]
	var plats := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()
	var du_lac: Array = bulle._postes.filter(func(p) -> bool: return plats.call(p.transforme.origin, centre) < rayon)
	_heros.global_position = _attaques._sol(Vector3(128.0, 5.0, -78.0)) + Vector3.UP * 0.1
	_heros.reset_physics_interpolation()
	for i in 240:
		_personnage().restaurer_tout()
		await physics_frame
	var la: Array = du_lac.filter(func(p) -> bool: return is_instance_valid(p.noeud))
	_verifier(du_lac.size() >= 3 and la.size() >= 3, "%d squelettes postés au bord du lac, %d en vue" % [du_lac.size(), la.size()])
	var joueur := root.get_node("Joueur")
	var experience: Variant = [joueur.personnage.obtenir_niveau(), joueur.personnage.obtenir_experience(), joueur.inventaire.pieces]
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_evenement._regler_la_vie(_boss)
	_boss.traquer()
	var disparus_pres := 0
	var suivis := {}
	for i in 1500:
		_personnage().restaurer_tout()
		for p in la:
			if is_instance_valid(p.noeud):
				suivis[p.nom] = plats.call(p.noeud.global_position, _heros.global_position)
			elif suivis.has(p.nom):
				disparus_pres += int(suivis[p.nom] < float(_duel.reglages["alentours"]["loin_des_yeux_m"]) - 1.0)
				suivis.erase(p.nom)
		await physics_frame
	var restent: Array = du_lac.filter(func(p) -> bool: return is_instance_valid(p.noeud) and plats.call(p.noeud.global_position, centre) < rayon)
	_verifier(_duel.mene() and restent.is_empty(), "25 s après, plus aucun squelette à moins de %d m du lac (%d)" % [rayon, restent.size()])
	_verifier(disparus_pres == 0, "aucun n'a disparu sous les yeux du joueur (%d)" % disparus_pres)
	_verifier(du_lac.all(func(p) -> bool: return p.vivant), "aucun n'est compté comme mort")
	_verifier(experience == [joueur.personnage.obtenir_niveau(), joueur.personnage.obtenir_experience(), joueur.inventaire.pieces], "ils ne laissent ni expérience ni argent")
	# Le combat s'arrête : ils reviennent, mais pas sur le joueur.
	_duel.moments.rang = _duel.moments.tous().size() - 1  # au dernier moment, elle peut mourir
	_duel._ouverte = 10.0
	_boss.subir_degats(100000000)
	_heros.global_position = la[0].transforme.origin + Vector3.UP * 0.2
	_heros.reset_physics_interpolation()
	await _images(240)
	var sur_lui: Array = du_lac.filter(func(p) -> bool: return is_instance_valid(p.noeud) and plats.call(p.transforme.origin, _heros.global_position) < 24.0)
	_verifier(not du_lac.any(func(p) -> bool: return p.fuit) and sur_lui.is_empty(), "le combat fini, aucun ne réapparaît sur lui (%d)" % sur_lui.size())
	_heros.global_position = _attaques._sol(Vector3(128.0, 5.0, -60.0)) + Vector3.UP * 0.1
	await _images(300)
	var revenus: int = du_lac.filter(func(p) -> bool: return is_instance_valid(p.noeud)).size()
	_verifier(revenus >= 3, "il s'éloigne : %d sont revenus à leur poste" % revenus)


## Un coin de mur contre son flanc : elle voit le joueur à côté, mais ne charge pas sur place.
## Sinon elle s'assommait encore et encore, et sa roche s'ouvrait sans rien risquer.
func _muret() -> void:
	await _ouvrir()
	await _placer(18.0)
	_boss.traquer()
	_boss.set_physics_process(false)
	_duel.set_physics_process(false)
	await _images(3)
	var vers: Vector3 = ((_heros.global_position - _boss.global_position) * Vector3(1, 0, 1)).normalized()
	_verifier(_duel._couloir_de_charge(), "terrain nu, à %.0f m : elle peut charger" % _boss.distance_bord(_heros.global_position))
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = Vector3(1.4, 4.0, 1.4)
	mur.add_child(forme)
	_scene.add_child(mur)
	var flanc: Vector3 = vers.cross(Vector3.UP).normalized() * _boss.rayon_corps * 0.8
	mur.global_position = _boss.global_position + vers * (_boss._avant_du_corps() + 2.0) + flanc + Vector3.UP * 2.0
	await _images(3)
	_verifier(_boss._voit_le_joueur(), "un coin de mur contre son flanc : elle le voit encore")
	_verifier(not _duel._couloir_de_charge(), "mais elle ne charge pas sur place")
	mur.free()


## Le héros tombe au fond du lac en plein combat : il peut en sortir, et ça n'éteint pas
## les feux de Vorndrak.
func _lac() -> void:
	await _ouvrir()
	await _placer(12.0)
	var pilote := Pilote.new(_heros, _duel)
	var juge := Juge.new(pilote, _duel)
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_evenement._regler_la_vie(_boss)
	_boss.traquer()
	for i in 1500:  # le temps que des feux s'allument
		_personnage().restaurer_tout()
		pilote.jouer(PAS)
		await physics_frame
	Pilote.tout_relacher()
	_heros.global_position = _attaques._sol(Vector3(121.7, 1.0, -94.7)) + Vector3.UP * 0.1  # vu dans une partie perdue
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _images(20)
	var fond := _heros.global_position
	var feux: int = _duel._feux().size()
	print("     au fond du lac, à %.1f m : %d %% fermé, %d feux" % [fond.y, roundi(_duel.espace.part_brulee() * 100.0), feux])
	_verifier(_duel.mene(), "au fond du lac : ils se battent toujours ensemble")
	var eteints := [0]
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: eteints[0] += int("trop de feu" in l))
	juge.commencer()
	for i in 300:  # il y reste cinq secondes
		_personnage().restaurer_tout()
		juge.regarder(PAS)
		await physics_frame
	_verifier(juge.sans_sortie < 0.6 and juge.ferme_max < 0.95, "au fond du lac, la place se voit : aucune sortie pendant %.1f s sur 5, %d %% fermé au plus %s" % [
		juge.sans_sortie, roundi(juge.ferme_max * 100.0), juge.sans_sortie_quand.slice(0, 1)])
	_verifier(eteints[0] <= 2, "y rester n'éteint pas les feux de Vorndrak : %d sur %d en 5 s" % [eteints[0], feux])
	var sorti := -1.0
	for i in 600:
		_personnage().restaurer_tout()
		pilote.jouer(PAS)
		await physics_frame
		if _heros.global_position.y > _boss.reglages["niveau_eau"]:
			sorti = i * PAS
			break
	Pilote.tout_relacher()
	_verifier(sorti >= 0.0, "il en ressort seul en %.1f s (-1 : jamais)" % sorti)


## Se cacher au fond du lac n'est pas un abri : on y est visé comme ailleurs, avec les mêmes
## annonces. [au milieu, puis près du bord], une minute chacun, sans bouger.
func _cache() -> void:
	for ou: Vector3 in [Vector3(100.0, 1.0, -105.0), Vector3(121.7, 1.0, -94.7)]:
		await _ouvrir()
		await _placer(12.0)
		_attaques.etape = 1
		_attaques.reprendre(0.0)
		_evenement._regler_la_vie(_boss)
		_boss.traquer()
		await _images(300)
		_heros.global_position = _attaques._sol(ou) + Vector3.UP * 0.1
		_heros.velocity = Vector3.ZERO
		_heros.reset_physics_interpolation()
		var pilote := Pilote.new(_heros, _duel)
		var juge := Juge.new(pilote, _duel)
		var recus := {}
		var injustes := []
		var choisies := {}
		_duel.coups.joueur_touche.connect(func(_q: String, a: String) -> void:
			recus[a] = recus.get(a, 0) + 1
			var avis: Dictionary = juge.expliquer(a)
			if not avis["juste"] and not avis["suite"]:
				injustes.append("%s (%s)" % [a, avis["texte"]]))
		_duel.attaque_choisie.connect(func(a: String) -> void: choisies[a] = choisies.get(a, 0) + 1)
		juge.commencer()
		var a_deux := 0.0
		for i in 3600:
			_personnage().restaurer_tout()
			juge.regarder(PAS)
			await physics_frame
			a_deux += PAS if _duel.mene() else 0.0
		var total: int = recus.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
		print("     caché en %s (fond à %.1f m), Cethiel à %.0f m, ensemble %.0f s sur 60" % [ou, _heros.global_position.y,
			_boss.distance_bord(_heros.global_position), a_deux])
		print("        reçus : ", recus, " ; choisies : ", choisies)
		print("        sans menace : %.1f s de suite au plus, %.0f %% du temps ; injustes : %s" % [juge.calme_max, 100.0 * juge.calme / 60.0, injustes])
		_verifier(juge.visees >= 10 and total >= 5, "caché dans le lac sans bouger : visé %d fois, touché %d fois en une minute" % [juge.visees, total])
		_verifier(injustes.is_empty(), "caché dans le lac : chaque coup avait une annonce et une sortie")


## Ce que le combat à deux ajoute au calcul de chaque image, sans le pilote ni le juge.
func _calcul() -> void:
	await _ouvrir()
	await _placer(12.0)
	_attaques.etape = 1
	_attaques.reprendre(0.0)
	_boss.traquer()
	await _images(600)
	_duel.set_physics_process(false)
	var total := 0
	var pire := 0
	for i in 600:
		_personnage().restaurer_tout()
		var debut := Time.get_ticks_usec()
		_duel._physics_process(PAS)
		var duree := Time.get_ticks_usec() - debut
		total += duree
		pire = maxi(pire, duree)
		await physics_frame
	_duel.set_physics_process(true)
	_verifier(total / 600.0 < 1500.0, "le duel : %.2f ms par image en moyenne, %.2f au plus, avec %d feux" % [
		total / 600000.0, pire / 1000.0, _duel._feux().size()])


## Une petite rivière d'essai : peu profonde en haut, profonde comme le lac en bas. On
## la passe et on s'y bat là où elle est peu profonde, et le feu n'y tient pas.
func _gue() -> void:
	await _ouvrir()
	var sec := Vector3(_boss.global_position.x, 1.0, _boss.global_position.z)
	print("     avant le combat, étape « %s » : zone du lac %s, zone sûre %s" % [
		_attaques.etape_courante(), _attaques.arrive(sec), _attaques.en_zone_sure(sec)])
	_attaques.etape = 1  # avant, tout le tour du lac est sans feu
	_verifier(_attaques._peut_bruler(sec), "le feu tient au sec, là où est Cethiel")
	_verifier(not _attaques._peut_bruler(Vector3(sec.x, -1.0, sec.z)), "jamais sur l'eau peu profonde")
	_verifier(is_equal_approx(_boss.reglages["niveau_eau"], -1.25), "Cethiel descend jusqu'à %.2f m" % _boss.reglages["niveau_eau"])
	_scene.free()

	var monde := Node3D.new()
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var relief := HeightMapShape3D.new()
	relief.map_width = 101
	relief.map_depth = 101
	var hauteurs := PackedFloat32Array()
	for z in range(-50, 51):
		for x in range(-50, 51):
			hauteurs.append(lerpf(-1.0 if z < 10 else -3.0, 0.5, clampf((absf(x) - 3.0) / 4.0, 0.0, 1.0)))
	relief.map_data = hauteurs
	forme.shape = relief
	sol.add_child(forme)
	monde.add_child(sol)
	var passant := CharacterBody3D.new()
	monde.add_child(passant)
	root.add_child(monde)
	_scene = monde
	var fiche: Dictionary = _duel_lu()
	var limite := Espace.fond_praticable(-0.55)
	var espace := Espace.new(fiche["espace"], limite)
	await _images(3)
	passant.global_position = Vector3(-15.0, 0.5, -20.0)
	espace.mesurer_tout(passant, [], 0.0)
	_verifier(espace.longueur_vers(Vector3.RIGHT) >= 30.0, "la place compte l'autre rive du gué (%.0f m)" % espace.longueur_vers(Vector3.RIGHT))
	passant.global_position = Vector3(-15.0, 0.5, 35.0)
	espace.mesurer_tout(passant, [], 0.0)
	_verifier(espace.longueur_vers(Vector3.RIGHT) < 15.0, "elle s'arrête au bord de l'eau profonde (%.0f m)" % espace.longueur_vers(Vector3.RIGHT))
	var chemins: Node = load("res://scripts/navigation_ennemis.gd").pour_un_gros(passant, 3.0, 4.0, limite)
	var fin := Time.get_ticks_msec() + 60000
	while not chemins.est_prete() and Time.get_ticks_msec() < fin:
		await physics_frame
	for z: float in [-20.0, 35.0]:
		var route: PackedVector3Array = chemins.chemin(Vector3(-20.0, 0.5, z), Vector3(20.0, 0.5, z))
		var gue := not route.is_empty() and route[-1].distance_to(Vector3(20.0, 0.5, z)) < 4.0
		var plus_haut := 1.0e9
		for point in route:
			plus_haut = minf(plus_haut, point.z)
		_verifier(gue and (z < 0.0 or plus_haut < 12.0), "Cethiel passe la rivière, %s" % ("tout droit par le gué" if z < 0.0
			else "en remontant jusqu'au gué (z %.0f)" % plus_haut))


func _duel_lu() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/duel_dragons.json"))


# --- Les combats --------------------------------------------------------------------------

## Cethiel, de sa pleine vie à sa mort. [param joue] faux : le héros ne fait rien. Rend une
## seule ligne : {"s", "gagne", "moments" : secondes passées dans chacun, …}.
func _partie(nom: String, graine: int, reaction: float, rate: float, tours := 1, joue := true) -> Array:
	seed(graine)
	await _ouvrir()
	await _placer(12.0, graine * 5)  # chaque partie commence d'un autre côté d'elle
	var pilote := Pilote.new(_heros, _duel)
	pilote.reaction = reaction
	pilote.rate = rate
	pilote.a_l_arc = _arme == "arc"
	pilote.poste = _poste
	pilote.frappe_les_deux = _les_deux
	pilote.vise_vorndrak = _sur_lui
	pilote.guide_la_rage = _guide
	pilote.pare_les_runes = Catalogue.systeme_actif("runes_a_parer")
	pilote.hasard.seed = graine
	_boss._salve.tirage.seed = graine
	_duel.moments.tirage.seed = graine
	_duel.moments.passe.connect(func(rang: int, moment: String) -> void:
		_releve["passages"].append([rang, _heure])
		_dire("MOMENT %d : %s" % [rang + 1, moment]))
	var juge := Juge.new(pilote, _duel)
	var lignes := []
	var tentees := 0
	_duel.attaque_choisie.connect(func(a: String) -> void:
		_compter("choix", a)
		_dire("choix : " + a))
	_duel.coups.joueur_touche.connect(func(_q: String, a: String) -> void:
		_compter("pris", a)
		var avis: Dictionary = juge.expliquer(a)
		_dire("PRIS : %s, à %.1f m d'elle, %s" % [a, _boss.distance_bord(_heros.global_position), avis["texte"]])
		if not avis["juste"]:
			_releve["suivis" if avis["suite"] else "injustes"].append("%s à %.1f s (%s)" % [a, _heure, avis["texte"]]))
	# Toute vie perdue sans que coups_dragons.gd l'ait dit : qui, et où. Le combat ne doit pas
	# avoir un autre coup que ceux qu'on juge.
	var connue := [0]
	_duel.coups.joueur_touche.connect(func(_q: String, _a: String) -> void: connue[0] = _heros.get_node("StatsVitales").pv_courants)
	_heros.get_node("StatsVitales").blesse.connect(func(montant: int) -> void:
		await physics_frame
		if not is_instance_valid(_heros):
			return
		var stats: Node = _heros.get_node("StatsVitales")
		if absi(connue[0] - stats.pv_courants) < stats.pv_max * 0.02:  # il peut avoir repris un peu de vie
			return
		var texte := "%d de vie à %.1f s par « %s », en %s" % [montant, _heure,
			_heros.get_node("CombatJoueur").derniere_attaque, _heros.global_position.snapped(Vector3.ONE * 0.1)]
		_dire("AUTRE PERTE : " + texte)
		if _releve.has("autres"):
			_releve["autres"].append(texte))
	_attaques.attaque_annoncee.connect(func(a: String) -> void: _dire("Vorndrak annonce %s" % a))
	_duel.coups.entre_eux.connect(func(v: String, _q: String, a: String) -> void: _compter("entre eux", a + " sur " + v))
	_duel.roche_ouverte.connect(func(p: String) -> void:
		_compter("ouvertures", p)
		_dire("roche ouverte : " + p))
	_duel.coups.dispute.connect(func() -> void: _compter("ouvertures", "disputes"))
	var runes: Node = _boss.get_node_or_null("Runes")
	if runes != null:
		runes.change.connect(func(n: int) -> void: _releve["runes_max"] = maxi(_releve.get("runes_max", 0), n))
		runes.salve_jugee.connect(func(touche: bool) -> void:
			_compter("salves de runes", "reçue" if touche else "évitée"))
		runes.salve_renvoyee.connect(func() -> void:
			_compter("salves de runes", "renvoyée")
			_dire("RUNES RENVOYÉES"))
	for tour in tours:
		_personnage().restaurer_tout()
		_heros.get_node("CombatJoueur")._recharges.clear()
		Etourdissement.lever(_heros)
		_attaques.etape = 1
		_attaques.reprendre()
		var volant: Node = _duel.combat
		volant.reprendre_vie(-1, 0)
		if _sur_lui:
			volant.cible.personnage.definir_pv(roundi(volant.cible.personnage.obtenir_pv_max() * _vie_au_vol))
		_evenement._regler_la_vie(_boss)
		if _moment > 0:
			_boss.personnage.definir_pv(roundi(_boss.pv_max * _duel.moments.debut(_moment - 1)))
		_heure = 0.0
		_releve = {"passages": [], "autres": [], "choix": {}, "pris": {}, "entre eux": {}, "ouvertures": {}, "salves de runes": {},
			"petits": 0, "calcul": 0.0, "calcul_max": 0.0, "ouverte": 0.0, "place": 0.0, "etourdi": 0.0, "traque": 0.0,
			"injustes": [], "suivis": [], "suites": []}
		_duel.corrections = 0
		_boss.traquer()
		juge.commencer()
		var secondes := 0.0
		_heure = 0.0
		var etait_ouverte := false
		var stats: Node = _heros.get_node("StatsVitales")
		var bas: float = 1.0
		var retire_a := -1.0
		var reste: float = 1.0  # la vie de Cethiel : elle se soigne à la mort du héros
		while _boss.est_vivant() and stats.pv_courants > 0 and secondes < LIMITE_S * (1.5 if _sur_lui else 1.0) \
				and (_moment == 0 or _duel.moments.rang < _moment):
			juge.regarder(PAS)
			if joue:
				pilote.jouer(PAS)
			reste = float(_boss.personnage.obtenir_pv()) / _boss.pv_max
			await physics_frame
			secondes += PAS
			_heure = secondes
			if retire_a < 0.0 and _duel.retire():
				retire_a = secondes
			var calcul: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			_releve["calcul"] += calcul * PAS
			if secondes < 4.0:
				calcul = 0.0  # l'ouverture de la carte pèse encore sur cette mesure
			if calcul > 100.0 and calcul > _releve["calcul_max"]:
				_dire("À-COUP de %.0f ms" % calcul)
			_releve["calcul_max"] = maxf(_releve["calcul_max"], calcul)
			if _duel.est_ouverte():
				_releve["ouverte"] += PAS
				if not etait_ouverte:
					_releve["suites"].append(0.0)
				_releve["suites"][-1] += PAS
			etait_ouverte = _duel.est_ouverte()
			_releve["traque"] += PAS if _duel.traque() else 0.0
			_releve["etourdi"] += PAS if Etourdissement.est_etourdi(_heros) else 0.0
			_releve["place"] += _duel.espace.part() * PAS
			_releve["petits"] = maxi(_releve["petits"], get_nodes_in_group("dragonnets").filter(
				func(d: Node) -> bool: return d.est_vivant()).size())
			bas = minf(bas, float(stats.pv_courants) / stats.pv_max)
		Pilote.tout_relacher()
		var gagne: bool = not _boss.est_vivant()
		if gagne:
			reste = 0.0
		var par_moment := []
		for i in _releve["passages"].size():
			var fin: float = _releve["passages"][i + 1][1] if i + 1 < _releve["passages"].size() else secondes
			par_moment.append(roundi(fin - _releve["passages"][i][1]))
		print("     durée de chaque moment (s) : ", par_moment)
		var lui: Personnage = _duel.combat.cible.personnage
		print("     Vorndrak à l'envol final : %d %% de sa vie, %d points perdus au lac" % [
			roundi(100.0 * lui.obtenir_pv() / lui.obtenir_pv_max()), lui.obtenir_pv_max() - lui.obtenir_pv()])
		if retire_a >= 0.0:
			print("     Vorndrak s'est retiré à %.0f s ; Cethiel, seule, a tenu %.0f s de plus" % [retire_a, secondes - retire_a])
		print("     feux éteints après coup : %d, soit %.1f par minute" % [_duel.corrections, _duel.corrections * 60.0 / secondes])
		lignes.append({"retire_a": retire_a, "moments": par_moment, "s": secondes, "gagne": gagne, "bas": bas, "etourdi": _releve["etourdi"] / secondes,
			"ouvertures": _releve["suites"].size(), "zones_max": juge.zones_max, "injustes": _releve["injustes"].size(),
			"traque": _releve["traque"] / secondes, "trop_ferme": juge.trop_ferme,
			"sorties": juge.sorties_min, "ferme": juge.fermes.reduce(func(a: int, b: int) -> int: return a + b, 0) / maxf(juge.fermes.size(), 1.0),
			"visees": juge.visees * 60.0 / secondes, "coups": _releve["pris"].values().reduce(func(a: int, b: int) -> int: return a + b, 0),
			"salves": _releve["salves de runes"].values().reduce(func(a: int, b: int) -> int: return a + b, 0)})
		print("     %s %d, tour %d : %s en %.0f s, vie de Cethiel %d %%, vie du héros au plus bas %d %%" % [nom, graine, tour + 1,
			"gagné" if gagne else ("perdu" if stats.pv_courants <= 0 else "trop long"), secondes,
			roundi(100.0 * reste), roundi(bas * 100.0)])
		print("        roche ouverte %d %% du temps, étourdi %d %%, place libre %d %% en moyenne" % [
			roundi(100.0 * _releve["ouverte"] / secondes), roundi(100.0 * _releve["etourdi"] / secondes),
			roundi(100.0 * _releve["place"] / secondes)])
		print("        %d ouvertures, en secondes : %s" % [_releve["suites"].size(),
			_releve["suites"].map(func(d: float) -> String: return "%.1f" % d)])
		print("        zones annoncées ou qui frappent en même temps : %.1f en moyenne, %d au plus ; feux allumés : %.1f en moyenne, %d au plus" % [
			juge.zones_somme / secondes, juge.zones_max, juge.feux_somme / secondes, juge.feux_max])
		print("        zones parues sous ses pieds : %d, soit %.1f par minute ; traqué %.0f %% du temps" % [
			juge.visees, juge.visees * 60.0 / secondes, 100.0 * _releve["traque"] / secondes])
		print("        sans aucune menace, hors dispute : %.1f s de suite au plus, %.0f %% du temps, plus d'une seconde %.1f fois par minute ; en la frappant : %.1f s de suite au plus" % [
			juge.calme_max, 100.0 * juge.calme / secondes, juge.calmes * 60.0 / secondes, juge.frappe_max])
		print("        toutes les 5 s, terrain fermé par le feu (%%) : %s ; moyenne %.0f %%" % [juge.fermes,
			juge.fermes.reduce(func(a: int, b: int) -> int: return a + b, 0) / maxf(juge.fermes.size(), 1.0)])
		print("        toutes les 5 s, mètres parcourus : %s ; %.0f m en tout, dans un rectangle de %.0f m sur %.0f" % [juge.parcours,
			juge.chemin, juge.coin_max.x - juge.coin_min.x, juge.coin_max.y - juge.coin_min.y])
		print("        sorties libres d'où l'on voit Cethiel : %d au moins, aucune pendant %.1f s %s" % [juge.sorties_min, juge.sans_sortie, juge.sans_sortie_quand])
		print("        terrain fermé par le feu : %d %% au plus, %.1f s au-dessus de la limite ; avec un mur seulement annoncé : %d %%" % [
			roundi(juge.ferme_max * 100.0), juge.trop_ferme, roundi(juge.annonce_max * 100.0)])
		print("        coups sans annonce ou sans sortie : ", _releve["injustes"])
		print("        coups reçus encore étourdi du précédent : ", _releve["suivis"])
		print("        vie perdue autrement que par les dragons : ", _releve["autres"])
		print("        calcul du jeu par image : %.1f ms en moyenne, %.1f au plus (16,7 disponibles)" % [
			_releve["calcul"] / secondes, _releve["calcul_max"]])
		print("        dragonnets en vie : %d au plus ; runes allumées : %d au plus" % [_releve["petits"], _releve.get("runes_max", 0)])
		print("        parades de runes : %d tentées, %d réussies" % [pilote.tentees - tentees, _releve["salves de runes"].get("renvoyée", 0)])
		tentees = pilote.tentees
		for cle: String in ["choix", "pris", "entre eux", "ouvertures", "salves de runes"]:
			print("        %s : %s" % [cle, _releve[cle]])
		if not gagne:
			break
		await _images(60)
	return lignes


func _dire(message: String) -> void:
	if _bavard:
		print("          %5.1f s  %s" % [_heure, message])


func _compter(quoi: String, nom: String) -> void:
	if _releve.has(quoi):
		_releve[quoi][nom] = _releve[quoi].get(nom, 0) + 1


## Un seul moment, au pilote : sa durée, et des coups toujours annoncés. « combats » les enchaîne.
func _un_moment() -> void:
	var voulu := _moment
	_moment = voulu if voulu > 0 else 4
	for graine in range(_premiere, _premiere + _graines):
		var ligne: Dictionary = (await _partie("appliqué", graine, 0.35, 0.0))[0]
		_verifier(_heros.get_node("StatsVitales").pv_courants > 0 and ligne["s"] >= MOMENT_MIN_S and ligne["s"] <= 120.0,
			"moment %d, « %s » : %.0f s (de %.0f à 120)" % [_moment, _duel.moments.tous()[_moment - 1]["nom"], ligne["s"], MOMENT_MIN_S])
		_verifier(ligne["injustes"] == 0, "chaque coup reçu avait une annonce et une sortie (%d sans)" % ligne["injustes"])
	_moment = voulu


## Un joueur appliqué, à l'épée : 5 minutes pour Cethiel, et aucun moment escamoté.
func _combats() -> void:
	var durees := []
	var ouvertures := []
	var injustes := 0
	var traque := []
	var trop_ferme := 0.0
	var moments := []
	for graine in range(_premiere, _premiere + _graines):
		var ligne: Dictionary = (await _partie("appliqué", graine, 0.35, 0.0))[0]
		injustes += ligne["injustes"]
		traque.append(ligne["traque"])
		trop_ferme = maxf(trop_ferme, ligne["trop_ferme"])
		if ligne["gagne"]:
			durees.append(ligne["s"])
			ouvertures.append(ligne["ouvertures"])
			moments.append(ligne["moments"])
	var but: float = _duel.reglages["duree_s"]
	var moyenne: float = durees.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(durees.size(), 1.0)
	_verifier(durees.size() == _graines and absf(moyenne - but) <= but * 0.15,
		"gagné %d fois sur %d, Cethiel tombe en %.0f s (viser %.0f) %s, ouvertures %s" % [durees.size(), _graines,
			moyenne, but, durees.map(func(d: float) -> int: return roundi(d)), ouvertures])
	_verifier(not moments.is_empty() and moments.all(func(m: Array) -> bool: return m.size() == _duel.moments.tous().size() and m.min() >= MOMENT_MIN_S and m.max() <= 120),
		"les moments durent chacun de %.0f à 120 s : %s" % [MOMENT_MIN_S, moments])
	var part: float = traque.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / traque.size()
	# Quitter Cethiel plus de 4 s mérite d'être visé, même à l'épée. Sur trente tours mesurés
	# (la première limite, 5 % par tour, venait de trois) : 0,7 % du temps, 10 % dans le pire.
	_verifier(part < 0.05 and traque.max() < 0.15, "à l'épée, il n'est presque jamais traqué : %.1f %% du temps, %.0f %% au plus dans une partie" % [
		part * 100.0, traque.max() * 100.0])
	_verifier(trop_ferme < 0.5, "le feu ne ferme jamais plus de %d %% du terrain (%.1f s de trop au plus dans un tour)" % [
		roundi(float(_duel.reglages["fermer"]["brule_max"]) * 100.0), trop_ferme])
	_verifier(injustes == 0, "chaque coup reçu avait une annonce et une sortie (%d sans)" % injustes)


## Il esquive une fois sur deux.
func _moyen(nom := "moyen") -> void:
	var injustes := 0
	var fins := []
	for graine in range(_premiere, _premiere + _graines):
		var lignes := await _partie(nom, graine, 0.5, 0.5)
		injustes += lignes.reduce(func(n: int, l: Dictionary) -> int: return n + l["injustes"], 0)
		fins.append("%d tours gagnés, fin en %.0f s" % [lignes.filter(func(l: Dictionary) -> bool: return l["gagne"]).size(), lignes[-1]["s"]])
	_verifier(injustes == 0, "joueur %s : chaque coup reçu avait une annonce et une sortie ; %s" % [nom, fins])


## Un mur au-dessus du lac : l'eau bout, y entrer coûte autant que le feu, et il reste des
## issues. Éteint, rien ne se pose sur l'eau.
func _eau() -> void:
	for allume: bool in [true, false]:
		await _ouvrir()
		Catalogue.forcer_systeme("eau_qui_bout", allume)
		await _placer(12.0)
		_attaques.etape = 1
		_attaques.reprendre(0.0)
		_evenement._regler_la_vie(_boss)
		_boss.traquer()
		await _images(60)
		for feu in _duel._feux():
			feu.retirer()
		_heros.global_position = _attaques._sol(Vector3(100.0, 1.0, -105.0)) + Vector3.UP * 0.1
		_heros.velocity = Vector3.ZERO
		_heros.reset_physics_interpolation()
		await _images(20)
		_duel.espace.mesurer_tout(_heros, [], _attaques._horloge)
		var pose: bool = _duel.fermer()
		var sur_l_eau := []
		for arc in _attaques.arcs:
			if not arc.libre():
				for p: Vector3 in arc.points:
					if _attaques._hauteur_du_sol(p.x, p.z) < _boss.reglages["niveau_eau"]:
						sur_l_eau.append(p)
		if not allume:
			_verifier(sur_l_eau.is_empty(), "éteint : aucun feu sur le lac (%d)" % sur_l_eau.size())
			continue
		_verifier(pose and sur_l_eau.size() >= 3, "un mur se pose au-dessus du lac : l'eau bout en %d endroits" % sur_l_eau.size())
		if sur_l_eau.is_empty():
			continue
		await _images(5)
		_verifier(_duel.espace.part_brulee() <= 0.61 and _duel.espace.sorties(14.0) >= 2,
			"il reste de la place : %d %% fermé, %d sorties" % [roundi(_duel.espace.part_brulee() * 100.0), _duel.espace.sorties(14.0)])
		_boss.process_mode = Node.PROCESS_MODE_DISABLED  # seule l'eau peut le blesser
		_duel.set_physics_process(false)
		await _images(240)  # l'annonce passe
		_personnage().restaurer_tout()
		var stats: Node = _heros.get_node("StatsVitales")
		var avant: int = stats.pv_courants
		var ou: Vector3 = sur_l_eau[sur_l_eau.size() / 2]
		_heros.global_position = _attaques._sol(ou + Vector3.UP) + Vector3.UP * 0.1
		await _images(10)
		var perte: float = float(avant - stats.pv_courants) / stats.pv_max
		_verifier(absf(perte - 0.15) < 0.02, "entrer dans l'eau qui bout coûte %.0f %% de la vie" % (perte * 100.0))
	Catalogue.forcer_systeme("eau_qui_bout", true)


## Un archer posté au milieu du lac, où aucun feu ne tient, comparé au même à terre. Hors de la liste
## de tous les jours : seulement=archer_au_lac graines=4.
func _archer_au_lac() -> void:
	_arme = "arc"
	var bilans := {}
	for ou: String in ["à terre", "au lac"]:
		var durees := []
		var vies := []
		var gagnes := 0
		var lignes := []
		_poste = _milieu_du_lac() if ou == "au lac" else null
		for graine in range(_premiere, _premiere + _graines):
			var ligne: Dictionary = (await _partie("archer " + ou, graine, 0.35, 0.0, 1))[0]
			durees.append(ligne["s"])
			vies.append(ligne["bas"])
			gagnes += int(ligne["gagne"])
			lignes.append(ligne)
		_poste = null
		var somme := func(a: float, b: float) -> float: return a + b
		var moyenne := func(cle: String) -> float: return lignes.map(func(l: Dictionary) -> float: return l[cle]).reduce(somme, 0.0) / lignes.size()
		bilans[ou] = [durees.reduce(somme, 0.0) / durees.size(), vies.reduce(somme, 0.0) / vies.size()]
		bilans[ou + " ferme"] = moyenne.call("ferme")
		bilans[ou + " coups"] = moyenne.call("coups")
		bilans[ou + " pires"] = [lignes.map(func(l: Dictionary) -> int: return l["sorties"]).min(), lignes.map(func(l: Dictionary) -> float: return l["trop_ferme"]).max(),
			lignes.map(func(l: Dictionary) -> int: return l["injustes"]).max()]
		print("     archer %s : terrain fermé %.0f %% en moyenne, visé %.1f fois par minute, %.1f coups reçus par tour, %d sorties au moins, %.1f s de feu de trop, %d coups injustes" % [
			ou, bilans[ou + " ferme"], moyenne.call("visees"), bilans[ou + " coups"], bilans[ou + " pires"][0], bilans[ou + " pires"][1], bilans[ou + " pires"][2]])
		print("     archer %s : %d gagnés sur %d, %.0f s en moyenne, vie au plus bas %.0f %% en moyenne %s" % [ou, gagnes, durees.size(),
			bilans[ou][0], bilans[ou][1] * 100.0, vies.map(func(v: float) -> int: return roundi(v * 100.0))])
	_arme = "epee"
	# Sans l'eau qui bout (29/12) : deux fois plus lent qu'à terre, mais jamais touché en quatre
	# parties. Le lac doit se fermer comme le reste, avec les mêmes garanties.
	_verifier(bilans["au lac"][0] >= bilans["à terre"][0], "posté au milieu du lac, un archer gagne moins vite qu'à terre")
	_verifier(bilans["au lac ferme"] >= bilans["à terre ferme"] * 0.6, "Vorndrak y ferme la place comme à terre : %.0f %% contre %.0f %%" % [
		bilans["au lac ferme"], bilans["à terre ferme"]])
	_verifier(bilans["au lac coups"] > 0.0, "il y est touché : %.1f coups par tour, contre %.1f à terre" % [bilans["au lac coups"], bilans["à terre coups"]])
	_verifier(bilans["au lac pires"][0] >= 2 and bilans["au lac pires"][1] < 0.5 and bilans["au lac pires"][2] == 0,
		"avec les mêmes garanties : %d sorties au moins, %.1f s de feu de trop, %d coup injuste" % bilans["au lac pires"])


func _milieu_du_lac() -> Vector3:
	return Vector3(100.0, -3.0, -105.0)


## /dragons ne donne rien : le héros est le même avant et après, quel que soit le moment.
func _sans_cadeau() -> void:
	for ou: String in ["vol", "montee", "2", "3"]:
		await _ouvrir()
		_evenement.reprise_imposee = false
		var avant := _avoirs()
		Commandes.executer("/dragons " + ou)
		await _images(240)
		var apres := _avoirs()
		_verifier(avant == apres, "/dragons %s : ni argent, ni objet, ni niveau, ni quête%s" % [ou, "" if avant == apres else " : %s puis %s" % [avant, apres]])
	# La vraie mort de Vorndrak, elle, paie.
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons vol")
	await _images(120)
	_retrouver()
	var pieces: int = root.get_node("Joueur").inventaire.pieces
	var cible: Node3D = _duel.combat.cible
	cible.plancher = 0
	cible.subir_degats(cible.personnage.obtenir_pv())
	await _images(60 * 12)
	_verifier(root.get_node("Joueur").inventaire.pieces > pieces, "Vorndrak vaincu : sa récompense arrive")


# Ce que le héros possède, sans sa vie ni sa place.
func _avoirs() -> Dictionary:
	var joueur := root.get_node("Joueur")
	return {"sac": joueur.inventaire.vers_dictionnaire(), "niveau": _personnage().obtenir_niveau(),
		"experience": _personnage().obtenir_experience(), "quetes": str(joueur.quetes.vers_dictionnaire()) if joueur.quetes.has_method("vers_dictionnaire") else ""}


## Cethiel seule charge de rage : contre un rocher, contre la rive, dans le vide.
func _rage() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons 1")
	await _images(100)
	_retrouver()
	_heros.get_node("CombatJoueur").intouchable = true
	var lui: Personnage = _duel.combat.cible.personnage
	lui.definir_pv(roundi(lui.obtenir_pv_max() * 0.04))
	for i in 60 * 12:
		await physics_frame
		if _duel.seule() and _attaques.phase == _attaques.Phase.REPOS:
			break
	_duel.rochers.tout_retirer()
	_duel.rochers.set_physics_process(false)  # ceux qu'elle fait sortir ont leur partie
	await _images(120)
	_verifier(_duel.seule(), "elle est seule")
	var rocher: StaticBody3D = _scene.find_child("RocherAbri05", true, false)
	var mineur: Node = get_first_node_in_group("mineur")
	_verifier(rocher != null and mineur != null, "le grand rocher du lac, et ce qui sait le briser")
	for cas: String in ["rocher", "rive", "vide"]:
		var place := await _placer_pour_la_rage(cas, rocher)
		if not place:
			_verifier(false, "aucune place pour le cas « %s »" % cas)
			continue
		var signe: Node = _boss.get_node_or_null(load("res://scripts/signe_etourdi.gd").NOM)  # le vertige du choc d'avant
		if signe != null:
			_boss.remove_child(signe)
			signe.queue_free()
		_duel._ouverte = 0.0
		_boss.personnage.restaurer_tout()
		_duel._charger_de_rage()
		var ouverte := 0.0
		var plus_bas := 1.0
		var titube := false
		var choc := false
		for i in 60 * 8:
			await physics_frame
			plus_bas = minf(plus_bas, float(_boss.personnage.obtenir_pv()) / _boss.pv_max)
			titube = titube or load("res://scripts/signe_etourdi.gd").de(_boss) != null
			choc = choc or _duel._choc
			ouverte = maxf(ouverte, _duel._ouverte)
			if i > 60 and not _duel._rage:
				break
		var ouvre: bool = ouverte >= _duel.reglages["rage"]["ouvre_s"] * 0.9
		_verifier(ouvre == (cas != "vide") and choc == ouvre, "contre « %s » : roche ouverte %.1f s" % [cas, ouverte])
		_verifier(absf(1.0 - plus_bas - (float(_duel.reglages["rage"]["blesse_part"]) if ouvre else 0.0)) < 0.003 and titube == ouvre, "elle y perd %.1f %% de sa vie, %s" % [(1.0 - plus_bas) * 100.0, "et titube" if titube else "sans tituber"])
		if cas == "rocher":
			await _images(20)
			var libre := PhysicsRayQueryParameters3D.create(_heros.global_position + Vector3.UP, rocher.global_position + Vector3.UP, 0xFFFFFFFF, [_heros.get_rid(), _boss.get_rid()])
			var touche := _heros.get_world_3d().direct_space_state.intersect_ray(libre)
			_verifier(not load("res://scripts/arbres.gd").est_debout(rocher) and (touche.is_empty() or touche["collider"] != rocher), "le rocher est brisé, on passe à travers")
			_verifier(mineur._coupes.has(rocher) and mineur._coupes[rocher]["reste"] == INF, "il ne revient pas pendant ce combat")
	_heros.global_position = _attaques._sol(Vector3(60.0, 12.0, -85.0))
	Commandes.executer("/dragons 1")
	await _images(260)
	_retrouver()
	_verifier(load("res://scripts/arbres.gd").est_debout(rocher), "au combat suivant, le rocher est revenu")


## Les rochers qu'elle fait sortir : combien, où, ce qu'ils arrêtent, et quand ils s'en vont.
func _rochers() -> void:
	for fin: String in ["victoire", "mort", "fuite"]:
		await _ouvrir()
		_evenement.reprise_imposee = false
		Commandes.executer("/dragons 2")
		await _images(100)
		_retrouver()
		_heros.get_node("CombatJoueur").intouchable = true
		var gravats := _scene.find_children("Gravats*", "", true, false).size()  # ceux du décor
		_verifier(_duel.rochers.debout().is_empty() and _duel.rochers._annonces.is_empty(), "à deux : aucun rocher")
		var lui: Personnage = _duel.combat.cible.personnage
		lui.definir_pv(roundi(lui.obtenir_pv_max() * 0.04))
		for i in 60 * 15:
			await physics_frame
			if _duel.rochers.debout().size() >= 4:
				break
		var sortis: Array = _duel.rochers.debout()
		_verifier(sortis.size() == 4, "%s : %d rochers sont sortis" % [fin, sortis.size()])
		if sortis.is_empty():
			continue
		var fiche: Dictionary = _duel.reglages["rochers"]
		var sec: float = _boss.donnees["boss"]["niveau_eau"]
		_verifier(sortis.all(func(r: Node3D) -> bool: return r.global_position.y > sec and not _attaques._sur_la_montee(r.global_position, fiche["rayon_m"], false) and Bulle.distance_a_plat(r.global_position, _heros.global_position) > fiche["rayon_m"]), "ni dans l'eau, ni sur la montée, ni sur le joueur")
		if fin == "victoire":
			await _refus_et_souffle(sortis)
			# Le dernier brisé, elle en refait sortir deux.
			for rocher: StaticBody3D in _duel.rochers.debout():
				_duel._butoir = rocher
				_duel._briser_le_rocher()
			for i in 60 * 8:
				_duel._ouverte = 0.0
				await physics_frame
				if _duel.rochers.debout().size() >= 2:
					break
			_verifier(_duel.rochers.debout().size() == 2, "tous brisés : %d de plus" % _duel.rochers.debout().size())
		match fin:
			"victoire":
				_boss.personnage.definir_pv(1)
				_boss.subir_degats(5000)
			"mort":
				_heros.get_node("CombatJoueur").intouchable = false
				_heros.get_node("CombatJoueur").tuer(true, "test")
			"fuite":
				_boss.traque = false
				_boss.oublier_joueur()
				_heros.global_position = _attaques._sol(Vector3(0.0, 12.0, 60.0))
		await _images(60 * 4)
		var restent := _scene.find_children("Rocher_rage_*", "StaticBody3D", true, false).size() if is_instance_valid(_scene) else 0
		_verifier(restent == 0 and _scene.find_children("Gravats*", "", true, false).size() == gravats, "après la %s, tout a disparu (%d)" % [fin, restent])


# Là où aucun rocher ne sort ; et le souffle, arrêté par un rocher entier seulement.
func _refus_et_souffle(sortis: Array) -> void:
	var ou := {"sous le joueur": _heros.global_position, "dans le lac": _milieu_du_lac(), "contre un rocher": sortis[0].global_position}
	var pied := get_first_node_in_group("pied_escalier_iles") as Node3D
	if pied != null:
		ou["au pied de l'escalier"] = pied.global_position
	for batiment: Node3D in get_nodes_in_group("batiments_ouverts"):
		if batiment.find_children("*", "StaticBody3D", true, false).is_empty():
			continue  # une maison pas encore bâtie
		ou["sur « %s »" % batiment.name] = batiment.get_meta("milieu", batiment.global_position)  # une maison posée : son nœud reste à l'origine
	for nom: String in ou:
		_verifier(_duel.rochers.place_possible(ou[nom]) == null, "jamais %s" % nom)
	var rocher: StaticBody3D = sortis[0]
	var vers: Vector3 = ((rocher.global_position - _boss.global_position) * Vector3(1, 0, 1)).normalized()
	_boss._annuler_attaque()
	_boss._entrer(_boss.Phase.SONNEE, 30.0)
	_boss.global_position = _attaques._sol(rocher.global_position - vers * 9.0 + Vector3.UP * 5.0)
	_boss._tourner_vers(vers)
	_heros.global_position = _attaques._sol(rocher.global_position + vers * 5.0 + Vector3.UP * 5.0)
	await _images(4)
	var derriere := _heros.global_position
	_verifier(_boss.avant().dot(vers) > 0.95 and not _boss.dans_le_souffle(derriere), "derrière le rocher, son souffle ne passe pas")
	_duel._butoir = rocher
	_duel._briser_le_rocher()
	await _images(6)
	_verifier(_boss.dans_le_souffle(derriere), "brisé, il n'arrête plus rien")
	_boss._entrer(_boss.Phase.PAUSE, 0.1)


# Elle et le joueur en ligne : contre le rocher, vers l'eau, ou sans rien derrière lui.
func _placer_pour_la_rage(cas: String, rocher: StaticBody3D) -> bool:
	var museau: float = _boss._avant_du_corps()
	for essai in 48:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, essai * TAU / 16.0)
		var elle := Vector3(45.0 + 8.0 * (essai / 16), 12.0, -90.0)
		if cas == "rocher":
			elle = rocher.global_position - sens * (museau + 14.0) + Vector3.UP * 12.0
		_boss.global_position = _attaques._sol(elle)
		_boss._annuler_attaque()
		await _images(2)
		var course: float = _duel.jusqu_au_butoir(sens, 45.0)
		var mur: Object = _duel._dernier_mur
		var bon := false
		match cas:
			"rocher":
				bon = mur == rocher and course > 7.0 and _boss._avant_l_eau(sens, course) >= course
			"rive":
				bon = mur == null and course > 8.0 and course < 25.0
			"vide":
				bon = course == INF
		if bon:
			_heros.global_position = _attaques._sol(_boss.global_position + sens * (museau + minf(course - 3.0, 9.0)) + Vector3.UP * 3.0)
			_boss._tourner_vers(sens)
			await _images(30)
			return true
	return false


## Un archer qui ne vise que Vorndrak dès le début. « vie_au_vol=0.3 » : il commence plus bas.
func _sur_lui_seul(graine: int) -> Dictionary:
	_arme = "arc"
	_sur_lui = true
	var ligne: Dictionary = (await _partie("archer sur Vorndrak", graine, 0.35, 0.0, 1))[0]
	_sur_lui = false
	_arme = "epee"
	return ligne


func _sur_lui_() -> void:
	for graine in range(_premiere, _premiere + _graines):
		var ligne := await _sur_lui_seul(graine)
		_verifier(ligne["gagne"] or ligne["bas"] <= 0.0, "l'archer qui ne vise que Vorndrak : le combat se finit, en %.0f s" % ligne["s"])
		_verifier(_vie_au_vol >= 1.0 or ligne["retire_a"] >= 0.0, "Vorndrak s'est retiré à %.0f s" % ligne["retire_a"])


## Le même, à l'arc : rester loin ne doit pas le sauver.
func _moyen_arc() -> void:
	_arme = "arc"
	await _moyen("moyen à l'arc")
	_arme = "epee"


## Il reste loin et tire à l'arc : les runes de Cethiel (runes_boss.gd) doivent partir.
func _archer() -> void:
	_arme = "arc"
	var salves := 0
	var injustes := 0
	var blesse := 0
	var visees := []
	var durees := []
	var notes := [0]
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: notes[0] += int("le prennent pour cible" in ligne))
	for graine in range(_premiere, _premiere + _graines):
		for ligne: Dictionary in await _partie("archer", graine, 0.35, 0.0, _tours_a_l_arc):
			injustes += ligne["injustes"]
			blesse += int(ligne["bas"] < 1.0)
			visees.append(ligne["visees"])
			durees.append(ligne["s"])
			salves += ligne["salves"]
	_arme = "epee"
	var moyenne: float = durees.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(durees.size(), 1.0)
	_verifier(salves > 0, "à l'arc, de loin : %d salve(s) de runes" % salves)
	_verifier(notes[0] > 0, "à l'arc : traqué %d fois, une trace au journal à chaque fois" % notes[0])
	# Aussi menacé qu'à l'épée (16 à 23 attaques par minute). Ce pilote-là ne rate aucune
	# esquive : il est blessé dans 0 à 5 tours sur 11 selon la série, donc ça se lit, ça ne se
	# juge pas. Celui qui en rate une sur deux perd (partie « moyen_arc »).
	print("     à l'arc : blessé dans %d tour(s) sur %d" % [blesse, durees.size()])
	_verifier(visees.min() >= 14.0, "à l'arc : visé %.0f fois par minute au moins" % visees.min())
	# De loin, c'est plus long qu'à l'épée (194 s de moyenne sur six tours) : gardé exprès, ni
	# moins de coups, ni moins de vie pour Cethiel. Au double de la durée voulue, ce serait trop.
	_verifier(moyenne <= float(_duel.reglages["duree_s"]) * float(_duel.reglages["arc_max"]), "à l'arc : %.0f s par partie %s" % [moyenne,
		durees.map(func(d: float) -> int: return roundi(d))])
	_verifier(injustes == 0, "à l'arc : chaque coup reçu avait une annonce et une sortie")


## Il voit les zones tard et en rate un tiers : il doit pouvoir perdre.
func _maladroit() -> void:
	var perdus := 0
	var gagnes := 0
	var injustes := 0
	for graine in range(_premiere, _premiere + _graines):
		var lignes := await _partie("maladroit", graine, 0.7, 0.35)
		perdus += 1 if not lignes[-1]["gagne"] else 0
		injustes += lignes.reduce(func(n: int, l: Dictionary) -> int: return n + l["injustes"], 0)
		gagnes += lignes.filter(func(l: Dictionary) -> bool: return l["gagne"]).size()
	_verifier(injustes == 0, "chaque coup reçu avait une annonce et une sortie (%d sans)" % injustes)
	_verifier(perdus > 0, "maladroit : perd %d parties sur %d, %d tours gagnés" % [perdus, _graines, gagnes])


## Il frappe sans jamais esquiver : les coups que les dragons se donnent ne doivent pas
## gagner pour lui.
func _bourrin() -> void:
	var lignes := await _partie("bourrin", 0, 0.35, 1.0, 1)
	_verifier(not lignes[0]["gagne"], "qui n'esquive rien perd, en %.0f s" % lignes[0]["s"])


func _immobile() -> void:
	var lignes := await _partie("immobile", 0, 0.35, 1.0, 1, false)
	_verifier(not lignes[0]["gagne"], "qui ne fait rien perd, en %.0f s" % lignes[0]["s"])
