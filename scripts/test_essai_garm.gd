extends SceneTree
## =============================================================================
## test_essai_garm.gd — Garm : sa chaîne s'enroule, et c'est ainsi qu'on le bat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_essai_garm.gd
##   ... -- seulement=combats     une seule partie (voir PARTIES)
##   ... -- seulement=combats chaine_m=30     avec un autre réglage de garm.json
## Affiche « DUREE PILOTE » : le temps d'un combat gagné par le pilote.

const Ficelle := preload("res://scripts/mondes/garm/ficelle.gd")
const Pilote := preload("res://scripts/mondes/garm/pilote_garm.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const COUR := "res://scenes/mondes/cour_de_garm.tscn"
const PARTIES := ["cartes", "ficelle", "solide", "reveil", "taille", "bond", "morsure", "griffe", "givre", "charge", "jet", "archer", "bord", "annonces", "corps", "fauche", "etrangle", "cede", "enroule", "pierre", "glace", "hurle", "sans_pierre", "combats", "fautifs", "commande", "mort"]
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _cour: Node3D
var _lui: CharacterBody3D
var _faits: Array[String] = []
var _essais := {}
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Garm ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
		elif argument.contains("="):
			_essais[argument.get_slice("=", 0)] = argument.get_slice("=", 1).to_float()
	if "cartes" in choix:
		_cartes()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.obtenir_pnj("garm")["niveaux_donnes"] = 0  # tous les combats au même niveau
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	root.get_node("Debug").ligne_notee.connect(_lire_le_journal)
	_equiper()
	for partie: String in choix:
		if partie == "cartes":
			continue
		print("--- ", partie)
		await call("_" + partie)
	Pilote.tout_relacher()
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------------

func _lire_le_journal(ligne: String) -> void:
	if ligne.contains("[garm]"):
		_journal.append(ligne)


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	joueur.personnage.gagner_niveaux(4)
	var rarete := RegleDegats.rarete_de_reference("garm", "gardien")
	for id: String in ["epee", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit"]:
		var objet: String = Butin.cle(id, rarete, 5)
		joueur.inventaire.ajouter(objet, 1)
		joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet)


func _neuf(graine := 1) -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_cour):
		_cour.free()
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	_faits.clear()
	_journal.clear()
	seed(graine)
	load("res://scripts/ennemi.gd").tirage.seed = graine
	_cour = load(COUR).instantiate()
	_monde.add_child(_cour)
	_lui = _cour.combat.garm
	for nom: String in _essais:
		_lui.regles[nom] = _essais[nom]
	if _essais.has("chaine_m"):
		_lui.ficelle.longueur = _essais["chaine_m"]
	_lui.fait.connect(func(quoi: String, coup: String) -> void: _faits.append(("%s %s" % [quoi, coup]).strip_edges()))
	_heros.velocity = Vector3.ZERO
	_heros.global_position = Vector3(0.0, 0.2, 33.0)
	_heros.cap = PI
	await _attendre(0.3)


## Il court, réveillé, et ne décide rien de lui-même.
func _reveille() -> void:
	await _neuf()
	_lui._courir()
	_lui._changer_etat(_lui.Etat.ATTAQUE)
	_lui._prochain = 1000.0
	_lui.regles["action_toutes_les_s"] = 1000.0
	_lui.regles["calme"]["max_s"] = [1000.0, 1000.0, 1000.0]


func _part_perdue() -> float:
	var lui: Personnage = root.get_node("Joueur").personnage
	return 1.0 - float(lui.obtenir_pv()) / lui.obtenir_pv_max()


# --- Les parties ----------------------------------------------------------------------

func _cartes() -> void:
	print("--- cartes")
	for carte: String in ["", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("essai_garm") == (carte == "essai"),
			"carte « %s » : %s" % [carte if carte != "" else "jeu", "allumé" if carte == "essai" else "éteint"])


func _six() -> Array:
	return range(6).map(func(i: int) -> Vector2: return Vector2.from_angle(i * TAU / 6.0) * 12.0)


# La chaîne toute seule : elle s'enroule, se déroule, et rend toute sa longueur.
func _ficelle() -> void:
	var f := Ficelle.new(Vector2.ZERO, _six(), 1.0, 24.0)
	for i in 100:
		f.tirer(Vector2.from_angle(0.3 + i * 0.012) * 15.0)
	_verifier(f.contacts.size() == 1 and f.derniere() == 1 and f.libre() < 11.5, "elle se pose sur la pierre qu'elle croise, il reste %.1f m" % f.libre())
	for i in range(99, -1, -1):
		f.tirer(Vector2.from_angle(0.3 + i * 0.012) * 15.0)
	_verifier(f.contacts.is_empty() and is_equal_approx(f.libre(), 24.0), "en revenant, elle s'en décolle et rend ses 24 m")
	f.tirer(Vector2(9.0, 0.5))
	for i in 1000:
		f.tirer(Vector2(12.0, 0.0) + Vector2.from_angle(PI + i * 0.01) * 3.0)
	_verifier(f.contacts.size() == 1 and f.contacts[0].angle > TAU, "deux tours de la même pierre comptent double (%.1f rad)" % f.contacts[0].angle)
	f.oter(f.derniere())
	_verifier(f.contacts.is_empty() and is_equal_approx(f.libre(), 24.0), "la pierre arrachée, elle se retend tout droit")


# Une heure de promenade au hasard : jamais au travers d'une pierre, jamais de saut.
func _solide() -> void:
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 3
	var f := Ficelle.new(Vector2.ZERO, _six(), 1.0, 400.0)
	var ici := Vector2(15.0, 4.0)
	var cap := 0.0
	var avant := -1.0
	var saut := 0.0
	var au_travers := 0
	f.tirer(ici)
	for i in 100000:
		cap += tirage.randfn(0.0, 0.12)
		if ici.length() > 20.0:
			cap += clampf(wrapf((-ici).angle() - cap, -PI, PI), -0.1, 0.1)
		ici += Vector2.from_angle(cap) * 0.2
		for centre: Vector2 in f.pierres.values():
			if ici.distance_to(centre) < 1.8:
				ici = centre + (ici - centre).normalized() * 1.8
		f.tirer(ici)
		var long := f.enroulee() + ici.distance_to(f.depart())
		if avant >= 0.0:
			saut = maxf(saut, absf(long - avant))
		avant = long
		for rang: int in f.pierres:
			var proche := Geometry2D.get_closest_point_to_segment(f.pierres[rang], f.depart(), ici)
			if rang != f.derniere() and proche.distance_to(f.pierres[rang]) < 0.95:
				au_travers += 1
		if f.contacts.size() > 12:
			f.contacts.clear()
			f.oter(-1)
			avant = -1.0
	_verifier(au_travers == 0, "100 000 pas au hasard : jamais au travers d'une pierre (%d)" % au_travers)
	_verifier(saut < 0.35, "ni saut, ni tremblement : %.2f m au plus d'un pas à l'autre" % saut)


func _reveil() -> void:
	await _neuf()
	await _attendre(1.0)
	_verifier(_lui.fait_quoi == _lui.Garm.DORT and _cour.retour_permis(), "loin de lui, il dort, et on peut repartir (%s, héros en %s, lui en %s)" % [
		_lui.Garm.keys()[_lui.fait_quoi], _heros.global_position, _lui.global_position])
	_heros.global_position = Vector3(0.0, 0.2, 5.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.COURT, 5.0)
	_verifier(_lui.fait_quoi == _lui.Garm.COURT and _lui.en_combat(), "on approche, il se lève et court")
	_verifier(not _cour.retour_permis() and _cour.combat.barre.visible, "le combat est engagé : barre de vie, plus de retour")


func _bond() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 10.0)
		await _attendre(0.1)
		_lui._preparer_le_bond(_lui._vers_le_heros())
		_verifier(_lui._est_dans_la_zone(_heros), "sa zone est sur le héros")
		if bouge:
			_heros.global_position += Vector3(float(_lui.regles["bond"]["large_m"]) / 2.0 + 2.0, 0.0, 0.0)
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
		if bouge:
			_verifier("evite bond" in _faits and _part_perdue() == 0.0, "sorti de côté : rien")
		else:
			_verifier("touche bond" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["majeure"])) < 0.08, "resté devant : %d %% de vie" % roundi(_part_perdue() * 100.0))


# À sa taille : on frappe ses pattes, pas le vide sous son ventre ; sa gueule quand elle est
# basse. La caméra recule pour le voir, et revient.
func _taille() -> void:
	await _neuf()
	# La caméra mesurée tant qu'il dort : réveillé (étranglé plus bas), il la changerait déjà.
	var bras: SpringArm3D = _heros.camera_rig.spring_arm
	var avant := bras.spring_length
	var recul_avant: float = _heros.camera_rig.recul_ajoute
	var masque_avant := bras.collision_mask
	_verifier(_lui.fait_quoi == _lui.Garm.DORT and _lui.epargne != "", "à l'arrivée, il dort : épargné (%s)" % _lui.epargne)
	var garrot: float = _lui.corps._echelle * (load("res://scripts/mondes/garm/corps_garm.gd") as GDScript).get_script_constant_map()["GARROT_DU_MODELE"]
	_verifier(absf(garrot - float(_lui.regles["garrot_m"])) < 0.1, "il est grand : %.1f m au garrot" % garrot)
	var patte: Vector3 = _lui.os_du_corps("hand_L")
	_heros.global_position = Vector3(patte.x, 0.2, patte.z) + _lui._devant() * 2.5
	await _attendre(0.05)
	_verifier(_combat._distance(_lui) < 2.0, "à côté d'une patte, l'épée la touche (%.1f m)" % _combat._distance(_lui))
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 0.0)
	await _attendre(0.05)
	_verifier(_combat._distance(_lui) > 2.5, "sous son ventre, entre ses pattes, rien à toucher (%.1f m)" % _combat._distance(_lui))
	_verifier(_lui.points_a_frapper().size() == 4, "debout, sa gueule est hors d'atteinte")
	_lui._s_etrangler()
	_verifier(_lui.points_a_frapper().size() == 5, "étranglé, sa gueule s'atteint")
	_verifier(_lui.has_meta(&"barre_en_haut") and not _lui.get_node("BarreVie").visible, "sa barre de vie est en haut de l'écran")
	_verifier(_lui.axe_visee().size() == 2 and _lui.hauteur_visee > 12.0, "il se vise de la croupe au museau, jusqu'à %.0f m" % _lui.hauteur_visee)
	# La caméra : elle recule pendant le combat, puis revient.
	await _reveille()
	await _attendre(2.0)
	_verifier(bras.spring_length > avant + 5.0 and bras.collision_mask & _lui.collision_layer != 0,
		"en combat, la caméra recule (%.1f m au lieu de %.1f) et bute sur lui" % [bras.spring_length, avant])
	var pied: Node3D = _heros.camera_rig
	pied.rotation.y += PI
	await _attendre(1.5)
	var vers: Vector3 = _lui.os_du_corps("pelvis") - pied.global_position
	var ecart := rad_to_deg(absf(angle_difference(pied.global_rotation.y, atan2(-vers.x, -vers.z))))
	_verifier(ecart < float(_lui.regles["camera"]["garde_deg"]) + 5.0, "vue tournée ailleurs : elle revient sur lui (%.0f° du centre)" % ecart)
	var objectif: Camera3D = bras.get_node("Camera3D")
	var tete: Vector3 = _lui.os_du_corps("head") + Vector3.UP * float(_lui.regles["camera"]["tete_haut_m"]) - objectif.global_position
	var monte := rad_to_deg(atan2(tete.dot(objectif.global_basis.y), tete.dot(-objectif.global_basis.z)))
	var pieds: Vector3 = _heros.global_position - objectif.global_position
	var bas := rad_to_deg(atan2(pieds.dot(objectif.global_basis.y), pieds.dot(-objectif.global_basis.z)))
	_verifier(bas >= -objectif.fov / 2.0 and (monte <= objectif.fov / 2.0 or bas < -objectif.fov / 2.0 + float(_lui.regles["camera"]["tete_marge_deg"]) + 1.0),
		"le héros reste dans l'image (%.0f° sous le centre) et le haut de sa tête aussi, sauf si le héros en sortirait (%.0f° au-dessus, bord à %.0f°)" % [-bas, monte, objectif.fov / 2.0])
	_lui.regles["reveil_m"] = 0.0
	_lui.regles["reveil_tout_pres_m"] = 0.0
	_lui._se_recoucher()
	await _attendre(2.5)
	_verifier(absf(pied.recul_ajoute - recul_avant) < 0.01 and bras.spring_length < avant + 0.5 and bras.collision_mask == masque_avant,
		"il se recouche : la caméra revient (%.1f m, %.1f m avant ; recul ajouté %.1f, masque %d au lieu de %d)" % [
		bras.spring_length, avant, pied.recul_ajoute - recul_avant, bras.collision_mask, masque_avant])


# D'or : le bouclier l'arrête et le fait reculer ; sans bouclier, il faut être hors de portée.
func _morsure() -> void:
	for geste: String in ["rien", "pare", "loin"]:
		await _reveille()
		_heros.global_position = _lui.global_position + _lui._devant() * 13.0 + Vector3(0.0, 0.2, 0.0)
		_heros.cap = PI
		await _attendre(0.1)
		_verifier(_lui._peut_parer(1.0), "le bouclier est prêt : il peut mordre")
		_lui._preparer_la_morsure()
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.MORD, 3.0)
		if geste == "pare":
			_verifier(_combat.lancer("blocage"), "le bouclier se lève")
		elif geste == "loin":
			_heros.global_position += _lui._devant() * 14.0
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
		match geste:
			"rien":
				_verifier("touche morsure" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["mineure"])) < 0.06, "sans rien faire : %d %% de vie" % roundi(_part_perdue() * 100.0))
			"pare":
				var ici := _lui.global_position
				_verifier("pare morsure" in _faits and _part_perdue() == 0.0, "parée : rien")
				await _attendre(0.4)
				_verifier(_lui.global_position.distance_to(ici) > float(_lui.regles["morsure"]["pare_recul_m"]) * 0.6, "il cède %.1f m" % _lui.global_position.distance_to(ici))
				_verifier(is_equal_approx(_lui.part_qui_passe(), float(_lui.regles["passe_hors_ouverture"])), "parer ne l'ouvre pas : seule sa chaîne le fait")
			"loin":
				_verifier("evite morsure" in _faits and _part_perdue() == 0.0, "hors de portée : rien")
		await _attendre(1.8)
	_combat._recharges["blocage"] = 9.0
	_verifier(not _lui._peut_parer(1.0), "bouclier en recharge : il ne demande pas de parer")


# Près de lui, un revers de patte en éventail : reculer suffit.
func _griffe() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_heros.global_position = _lui.global_position + _lui._devant() * 9.0 + Vector3(0.0, 0.2, 0.0)
		await _attendre(0.1)
		_lui._preparer_l_eventail()
		_verifier(_lui._est_dans_la_zone(_heros), "griffe : l'éventail est sur le héros")
		if bouge:
			_heros.global_position += _lui._sens * 9.0
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
		if bouge:
			_verifier("evite griffe" in _faits and _part_perdue() == 0.0, "griffe : reculé de 9 m, rien")
		else:
			_verifier("touche griffe" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["mineure"])) < 0.06, "griffe : resté devant, %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)


# De loin, son souffle de givre : long et étroit, on s'en écarte de côté.
func _givre() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_lui.global_position = Vector3(0.0, 0.1, -8.0)
		_lui.ficelle.tirer(Vector2(0.0, -8.0))
		_heros.global_position = Vector3(0.0, 0.2, 4.0)
		await _attendre(0.1)
		_lui._preparer_l_eventail("givre")
		_verifier(_lui._est_dans_la_zone(_heros), "givre : l'éventail va jusqu'au héros, à 12 m")
		if bouge:
			_heros.global_position += Vector3(7.0, 0.0, 0.0)
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
		if bouge:
			_verifier("evite givre" in _faits and _part_perdue() == 0.0, "givre : 7 m de côté, rien")
		else:
			_verifier("touche givre" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["mineure"])) < 0.06, "givre : resté devant, %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)


# De loin, une ruée tout droit, plus longue que le bond.
func _charge() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_lui.global_position = Vector3(0.0, 0.1, -8.0)
		_lui.ficelle.tirer(Vector2(0.0, -8.0))
		_heros.global_position = Vector3(0.0, 0.2, 5.0)
		await _attendre(0.1)
		_lui._preparer_le_bond(_lui._vers_le_heros(), "charge")
		_verifier(_lui._est_dans_la_zone(_heros) and float(_lui.coup["portee_m"]) > 20.0, "charge : %.1f m dessinés jusqu'au héros" % float(_lui.coup["portee_m"]))
		if bouge:
			_heros.global_position += Vector3(float(_lui.regles["charge"]["large_m"]) / 2.0 + 2.5, 0.0, 0.0)
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 4.0)
		if bouge:
			_verifier("evite charge" in _faits and _part_perdue() == 0.0, "charge : sorti de côté, rien")
		else:
			_verifier("touche charge" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["majeure"])) < 0.08, "charge : resté devant, %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)


# De loin, il lance des morceaux de ruine : le rond s'allume, il suffit d'en sortir.
func _jet() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_lui.global_position = Vector3(0.0, 0.1, -8.0)
		_lui.ficelle.tirer(Vector2(0.0, -8.0))
		_heros.global_position = Vector3(0.0, 0.2, 9.0)
		await _attendre(0.1)
		_lui._preparer_le_jet()
		var pilote := Pilote.new(_heros, _cour, _lui, "rien")
		for i in 240:
			if "touche jet" in _faits or "evite jet" in _faits:
				break
			pilote.relacher()
			if bouge:
				pilote._sortir_de_la_glace()
			await physics_frame
		Pilote.tout_relacher()
		if bouge:
			_verifier("evite jet" in _faits and _part_perdue() == 0.0, "jet : sorti du rond, rien")
		else:
			_verifier("touche jet" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["mineure"])) < 0.06, "jet : resté dessous, %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)


# Un archer qui recule sans arrêt et tire de loin : il n'est jamais tranquille.
func _archer() -> void:
	await _neuf(4)
	var pilote := Pilote.new(_heros, _cour, _lui, "archer")
	pilote.hasard.seed = 4
	var temps := 0.0
	while temps < 150.0 and _lui.fait_quoi != _lui.Garm.TOMBE and (_cour.combat.duree < 90.0 or _lui.fait_quoi == _lui.Garm.DORT):
		root.get_node("Joueur").personnage.restaurer_tout()
		pilote.jouer(PAS)
		await physics_frame
		temps += PAS
	Pilote.tout_relacher()
	var duree: float = _cour.combat.duree
	var sortes := {}
	for nom: String in _lui.historique:
		sortes[nom] = sortes.get(nom, 0) + 1
	print("     archer : %.0f s, %d flèches, %d secondes vides, au plus %.1f s de calme ; coups : %s" % [duree, pilote.tirs,
		_lui.secondes_vides, _lui.plus_long_calme, sortes])
	print("       ", " ".join(_lui.historique))
	_verifier(_journal.filter(func(ligne: String) -> bool: return ligne.contains("] choisit ")).size() == _lui.historique.size(),
		"au journal : chaque coup choisi, et pourquoi (%d)" % _lui.historique.size())
	_verifier(duree > 60.0, "l'archer tient le combat (%.0f s)" % duree)
	_verifier(_lui.secondes_vides <= 0.1 * duree, "archer : %d secondes sans menace sur %.0f, dix pour cent au plus" % [_lui.secondes_vides, duree])
	_verifier(_lui.plus_long_calme <= 2.5, "archer : jamais plus de 2,5 s sans menace (%.1f s)" % _lui.plus_long_calme)
	_verifier(sortes.size() >= 4 and sortes.has("jet") and sortes.has("charge") and sortes.has("givre"), "de loin, il varie : %s" % [sortes.keys()])
	var redit := 0
	for i in _lui.historique.size() - 3:
		if _lui.historique[i] == _lui.historique[i + 2] and _lui.historique[i + 1] == _lui.historique[i + 3]:
			redit += 1
	var double := 0
	for i in _lui.historique.size() - 1:
		if _lui.historique[i] == _lui.historique[i + 1]:
			double += 1
	_verifier(redit == 0 and double <= 2, "jamais deux fois le même enchaînement (%d), presque jamais le même coup (%d)" % [redit, double])


# Sa chaîne va plus loin que la cour : il s'arrête au bord, et son bond aussi.
func _bord() -> void:
	await _reveille()
	_heros.global_position = Vector3(0.0, 0.2, 37.0)
	_lui.global_position = Vector3(0.0, 0.1, 28.0)
	await _attendre(0.1)
	_lui._preparer_le_bond(_lui._vers_le_heros())
	_heros.global_position += Vector3(8.0, 0.0, -3.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
	await _attendre(1.0)
	_verifier(_lui.global_position.y > -0.5 and Vector2(_lui.global_position.x, _lui.global_position.z).length() < float(_lui.regles["cour_m"]) + 0.6, "bondi vers le bord : il reste dans sa cour, à %.1f m de l'anneau" % _lui.global_position.length())


# Le bord cassé dit la vérité : il déborde un peu, il n'empiète jamais.
func _annonces() -> void:
	const Signes := preload("res://scripts/lieux/signes_duel.gd")
	for forme: Dictionary in [{"forme": "rond", "portee_m": 3.0}, {"forme": "bande", "portee_m": 9.0, "largeur_m": 2.8},
			{"forme": "cone", "portee_m": 6.0, "demi_angle_deg": 40.0}]:
		var signe := Signes.esquiver(_cour, forme, Vector3.ZERO, Vector3.FORWARD)
		await _attendre(0.2)
		signe.suivre(0.5)
		var bord: MeshInstance3D = signe.get_node("Bord")
		var tableaux := bord.mesh.surface_get_arrays(0)
		var juste := true
		var loin := 0.0
		for i in tableaux[Mesh.ARRAY_VERTEX].size():
			var ici: Vector3 = tableaux[Mesh.ARRAY_VERTEX][i]
			var dehors: float = tableaux[Mesh.ARRAY_TEX_UV][i].x
			var dedans := Geometry2D.is_point_in_polygon(Vector2(ici.x, ici.z), signe._contours[0])
			juste = juste and dedans == (dehors < 0.0)
			loin = maxf(loin, dehors)
		_verifier(juste and loin < 0.301, "%s : la cassure est au-dehors, à %.2f m au plus" % [forme["forme"], loin])
		_verifier(bord.material_override.get_shader_parameter("part") == 0.5, "%s : elle suit le coup" % forme["forme"])
		signe.lacher(_cour, false)
		await _attendre(0.1)


func _corps() -> void:
	await _neuf()
	var noms := []
	for maille: MeshInstance3D in _lui.corps.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			noms.append(maille.mesh.surface_get_material(i).resource_name)
	_verifier(["Garm", "fer", "poil", "yeux"].all(func(nom: String) -> bool: return nom in noms), "son pelage, son collier, ses mèches, ses yeux : %s" % [noms])
	_verifier(_lui.corps.find_children("Halo*", "MeshInstance3D", true, false).size() == 2, "ses deux yeux luisent")


func _fauche() -> void:
	for saute: bool in [false, true]:
		await _reveille()
		_heros.global_position = Vector3(8.0 * sin(0.7), 0.2, 8.0 * cos(0.7))
		await _attendre(0.2)
		_lui.global_position = Vector3(0.0, 0.1, 15.5)  # posé après : il court, en 0,2 s il ferait 2,6 m
		_lui.ficelle.tirer(Vector2(0.0, 15.5))
		await physics_frame
		_verifier(_lui._peut_faucher(), "le héros est à portée de sa chaîne (bras %.1f m, héros à %.1f m, %.0f°)" % [
			_lui._plat(_lui.global_position).distance_to(_lui.ficelle.depart()),
			_lui._plat(_heros.global_position).distance_to(_lui.ficelle.depart()), rad_to_deg(absf(_lui._angle_du_heros()))])
		_lui._preparer_la_fauche()
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.FAUCHE, 2.0)
		var pilote := Pilote.new(_heros, _cour, _lui)
		while _lui.fait_quoi == _lui.Garm.FAUCHE:
			pilote.relacher()
			if saute:
				pilote._sauter_la_chaine(_lui)
			await physics_frame
		Pilote.tout_relacher()
		if saute:
			_verifier("saute fauche" in _faits and _part_perdue() == 0.0, "il saute par-dessus la chaîne : rien")
		else:
			_verifier("touche fauche" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["mineure"])) < 0.06, "resté debout : %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)


func _etrangle() -> void:
	await _reveille()
	var pilote := Pilote.new(_heros, _cour, _lui)
	_heros.global_position = Vector3(0.0, 0.2, 2.0)
	var temps := 0.0
	while _lui.fait_quoi != _lui.Garm.ETRANGLE and temps < 60.0:
		pilote.jouer(PAS)
		await physics_frame
		temps += PAS
	Pilote.tout_relacher()
	_verifier(_lui.fait_quoi == _lui.Garm.ETRANGLE, "il a fait le tour des pierres : étranglé en %.0f s" % temps)
	if _lui.fait_quoi != _lui.Garm.ETRANGLE:
		return
	_verifier(is_equal_approx(_lui.part_qui_passe(), 1.0), "ses coups passent entiers")
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 10.0)
	_verifier(_lui.debout() == 5 and _lui.ficelle.libre() > 12.0 - 1.5, "il arrache la pierre et retrouve sa chaîne")
	_verifier(is_equal_approx(_lui.part_qui_passe(), float(_lui.regles["passe_hors_ouverture"])), "ses coups ne passent presque plus")


# Pris derrière une pierre, le héros hors d'atteinte : en cinq secondes au plus, elle cède.
func _cede() -> void:
	await _reveille()
	_lui.enrouler_autour(0, 1.5)
	_heros.global_position = _a_l_oppose(0)
	_verifier(_lui.ficelle.derniere() == 0, "sa chaîne est prise autour de la pierre 0, %.1f m libres" % _lui.ficelle.libre())
	for i in 8:
		await _attendre(0.5)
		print("       %.1f s : lui en (%.1f, %.1f), %s, %.1f m libres, retenu %s, contre %d pierre(s)" % [i * 0.5, _lui.global_position.x, _lui.global_position.z,
			_lui.Garm.keys()[_lui.fait_quoi], _lui.ficelle.libre(), _lui._elle_le_retient(), _lui.ficelle.contacts.size()])
		if _lui._elle_le_retient() or _lui.fait_quoi == _lui.Garm.SECOUE:
			break
	_verifier(_lui._elle_le_retient() or _lui.fait_quoi == _lui.Garm.SECOUE, "il est au bout, le héros hors d'atteinte")
	var temps := await _jusqu_a(func() -> bool: return "arrache 0" in _faits, 8.0)
	_verifier("arrache 0" in _faits and temps <= 5.0, "il arrache la pierre en %.1f s" % temps)
	_verifier(_faits.count("fend 0") == 3, "trois secousses avant (%d)" % _faits.count("fend 0"))
	_verifier(_lui.debout() == 5 and not 0 in _lui.ficelle.pierres, "la pierre est à terre, la chaîne libérée")
	await _attendre(1.2)
	_verifier(_lui.menace() and _lui.historique.back() in ["charge", "bond"], "il repart aussitôt à la charge (%s)" % _lui.historique.back())
	for mot: String in ["chaîne : pierre 0", "tire sur la pierre 0", "la pierre 0 se fend : secousse 3 sur 3", "arrache la pierre 0 (elle le retenait)", "la pierre a cédé"]:
		_verifier(_journal.any(func(ligne: String) -> bool: return ligne.contains(mot)), "au journal : « %s »" % mot)
	# Revenu à sa portée pendant qu'il tire : il lâche, la pierre garde ses fentes.
	await _reveille()
	_lui.enrouler_autour(1, 1.5)
	_heros.global_position = _a_l_oppose(1)
	await _jusqu_a(func() -> bool: return "fend 1" in _faits, 6.0)
	_heros.global_position = _lui.global_position - _lui._devant() * 8.0 + Vector3(0.0, 0.2, 0.0)
	await _attendre(0.3)
	_verifier(_faits.count("fend 1") >= 1 and _lui.fait_quoi != _lui.Garm.SECOUE and _lui.debout() == 6, "le héros revient : il lâche la pierre")


# De l'autre côté de l'anneau que la pierre [param i], à 30 m : hors de sa portée.
func _a_l_oppose(i: int) -> Vector3:
	var pierre: Node3D = _lui._pierres[i]
	var u := Vector3(pierre.global_position.x, 0.0, pierre.global_position.z).normalized()
	return Vector3(0.0, 0.2, 0.0) - u * 30.0


# Bien enroulé à temps, il s'étrangle avant que la pierre cède.
func _enroule() -> void:
	await _reveille()
	_heros.global_position = _a_l_oppose(0)
	_lui.enrouler_autour(0, 3.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.ETRANGLE, 1.0)
	_verifier(_lui.fait_quoi == _lui.Garm.ETRANGLE and not "fend 0" in _faits, "trois tours serrés : étranglé (%.1f m libres)" % _lui.ficelle.libre())


# La pierre arrachée tombe vers le héros : dans la bande dessinée, et là seulement.
func _pierre() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		var p0: Vector3 = _lui._pierres[0].global_position
		var u := Vector3(p0.x, 0.0, p0.z).normalized()
		var t := u.cross(Vector3.UP)
		var tour := p0 + u * 7.0 + t * 7.0
		_lui.ficelle.tirer(Vector2(tour.x, tour.z))
		tour = p0 + u * 7.0 + t * 1.0
		_lui.global_position = Vector3(tour.x, 0.1, tour.z)
		_lui.ficelle.tirer(Vector2(tour.x, tour.z))
		var rang: int = _lui.ficelle.derniere()
		_verifier(rang == 0, "sa chaîne a pris la pierre 0 (%d)" % rang)
		if rang < 0:
			return
		var pierre: Node3D = _lui._pierres[rang]
		_heros.global_position = pierre.global_position - u * 6.0 + Vector3(0.0, 0.2, 0.0)
		_lui._s_etrangler()
		_lui._reste = 0.1
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.CHUTE, 3.0)
		_verifier(_lui.fait_quoi == _lui.Garm.CHUTE and _lui._est_dans_la_zone(_heros), "il l'arrache : elle tombe vers le héros, zone dessinée")
		if bouge:
			_heros.global_position += t * (float(_lui.regles["pierre"]["large_m"]) / 2.0 + 1.5)
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
		if bouge:
			_verifier("evite pierre" in _faits and _part_perdue() == 0.0, "sorti de côté : rien")
		else:
			_verifier("touche pierre" in _faits and absf(_part_perdue() - float(_lui.regles["fautes"]["majeure"])) < 0.08, "resté dessous : %d %% de vie" % roundi(_part_perdue() * 100.0))
		await _attendre(0.8)
		_verifier(_lui.debout() == 5 and pierre.global_basis.y.y < 0.35, "elle est couchée")


# Sur la glace, un bond manqué l'emporte ; contre une pierre, il s'assomme.
func _glace() -> void:
	var alles := []
	for glisse: float in [1.0, 3.0]:
		await _reveille()
		_cour.glisse = glisse
		_lui.global_position = Vector3(0.0, 0.1, -6.0)
		_lui.ficelle.tirer(Vector2(0.0, -6.0))
		_heros.global_position = Vector3(0.0, 0.2, -1.0)
		await _attendre(0.1)
		_lui._preparer_le_bond(_lui._vers_le_heros())
		var arrivee: float = _lui.global_position.z + float(_lui.coup["portee_m"])
		_heros.global_position += Vector3(6.0, 0.0, 0.0)
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 4.0)
		alles.append(_lui.global_position.z - arrivee)
	var emporte := float(_lui.regles["glace"]["emporte_m"]) * 3.0
	_verifier(absf(alles[0]) < 0.8 and absf(alles[1] - emporte) < emporte * 0.12, "hors de la glace il s'arrête (%.1f m), dessus elle l'emporte (%.1f m)" % alles)
	await _reveille()
	_cour.glisse = 3.0
	var pierre: Node3D = _lui._pierres[0]
	var u := Vector3(pierre.global_position.x, 0.0, pierre.global_position.z).normalized()
	_lui.global_position = u * 1.0 + Vector3(0.0, 0.1, 0.0)
	_lui.ficelle.tirer(Vector2(_lui.global_position.x, _lui.global_position.z))
	_heros.global_position = _lui.global_position + u * 10.0 + Vector3(0.0, 0.1, 0.0)
	await _attendre(0.1)
	_lui._preparer_le_bond(_lui._vers_le_heros())
	_heros.global_position += u.cross(Vector3.UP) * 7.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 4.0)
	_verifier("heurte" in _faits and is_equal_approx(_lui.part_qui_passe(), 1.0), "envoyé dans une pierre : assommé, à découvert %.1f s" % _lui._reste)


# Hors de sa portée, on n'est pas à l'abri ; mais il suffit de bouger.
func _hurle() -> void:
	for bouge: bool in [false, true]:
		await _reveille()
		_lui.ficelle.longueur = 12.0
		_lui.global_position = Vector3(0.0, 0.1, 11.9)
		_lui.ficelle.tirer(Vector2(0.0, 11.9))
		_lui._prochain = 0.0
		_lui._hors_portee = 1.0
		for nom: String in _lui.regles["choix"]["poids"]:
			_lui.regles["choix"]["poids"][nom] = [0, 0, 0]  # seulement la glace
		_heros.global_position = Vector3(0.0, 0.2, 30.0)
		_heros.cap = PI / 2.0
		await _jusqu_a(func() -> bool: return "hurle" in _faits, 5.0)
		_verifier("hurle" in _faits, "le héros hors de portée : il hurle")
		var pilote := Pilote.new(_heros, _cour, _lui, "rien")
		for i in 260:
			pilote.relacher()
			if bouge:
				pilote._sortir_de_la_glace()
			await physics_frame
		Pilote.tout_relacher()
		var pris := _faits.count("touche hurle")
		if bouge:
			_verifier(pris == 0 and _faits.count("evite hurle") == 4, "il bouge : quatre blocs à côté, aucun sur lui")
		else:
			_verifier(pris >= 3, "il reste : %d blocs sur la tête, %d %% de vie" % [pris, roundi(_part_perdue() * 100.0)])
	# Encore plus loin, ce n'est plus un combat.
	_lui.regles["abandon"]["au_dela_m"] = 15.0
	_lui.personnage.modifier_pv(-100)
	_heros.global_position = Vector3(0.0, 0.2, 36.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.DORT, 9.0)
	await _attendre(0.2)
	_verifier(_lui.fait_quoi == _lui.Garm.DORT and _lui.vie_restante() == 100 and _cour.retour_permis(),
		"enfui : il se recouche, sa vie revient, le retour aussi (état %s, vie %d, retour %s, héros à %.0f m)" % [
		_lui.Garm.keys()[_lui.fait_quoi], _lui.vie_restante(), _cour.retour_permis(), _lui._loin_de_l_anneau()])


# Les six pierres tombées, on peut encore gagner.
func _sans_pierre() -> void:
	await _reveille()
	for i in 6:
		_lui.ficelle.oter(i)
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 10.0)
	await _attendre(0.1)
	_lui._preparer_le_bond(_lui._vers_le_heros())
	_heros.global_position += Vector3(6.0, 0.0, 0.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Garm.SOUFFLE, 3.0)
	_verifier(is_equal_approx(_lui.part_qui_passe(), 1.0) and _lui._reste > 2.0, "un bond manqué le laisse à découvert")


func _un_combat(style: String, graine: int, rate := 0.0, limite := 360.0) -> Dictionary:
	await _neuf(graine)
	var pilote := Pilote.new(_heros, _cour, _lui, style)
	pilote.rate = rate
	pilote.hasard.seed = graine
	var temps := 0.0
	var perdu := 0.0
	var journal: Array[String] = []
	var vu := 0
	while _combat.est_vivant() and _lui.fait_quoi != _lui.Garm.TOMBE and temps < limite:
		pilote.jouer(PAS)
		await physics_frame
		temps += PAS
		# Chaque faute, avec ce que le pilote en savait : est-ce lui, ou le combat ?
		while vu < _faits.size():
			if _faits[vu].begins_with("touche"):
				journal.append("%.0f s %s%s" % [_cour.combat.duree, _faits[vu].trim_prefix("touche "), " (distrait)" if pilote._se_trompe else ""])
			vu += 1
		if _combat.est_vivant():
			perdu = maxf(perdu, _part_perdue())
	Pilote.tout_relacher()
	var gagne: bool = _lui.fait_quoi == _lui.Garm.TOMBE
	print("     %s, graine %d : %s en %.0f s, il lui restait %d %%, vie perdue au pire %d %%, étranglé %d fois ; %s" % [style, graine,
		"gagné" if gagne else "perdu" if not _combat.est_vivant() else "sans fin", _cour.combat.duree,
		roundi(100.0 * _lui.personnage.obtenir_pv() / _lui.pv_max), roundi(perdu * 100.0), _cour.combat.comptes.get("etrangle", 0), _cour.combat.resume()])
	print("       coups reçus : ", ", ".join(journal) if not journal.is_empty() else "aucun")
	var duree: float = _cour.combat.duree
	if not _combat.est_vivant():
		await _jusqu_a(func() -> bool: return _combat.est_vivant(), 15.0)
	return {"gagne": gagne, "duree": duree, "reste": 100.0 * _lui.personnage.obtenir_pv() / _lui.pv_max}


# Seize parties, pas cinq : d'une partie à l'autre la durée va du simple au double, et cinq ne
# suffisent pas à juger celle du combat. Mesuré le 31/12 : les cinq premières donnent 182 s au
# milieu, les seize 199 s. La borne, elle, n'a pas bougé.
const PARTIES_DU_PILOTE := 16

func _combats() -> void:
	var durees := []
	for graine in range(1, PARTIES_DU_PILOTE + 1):
		var issue := await _un_combat("tours", graine, 0.05, 420.0)
		if issue["gagne"]:
			durees.append(issue["duree"])
	_verifier(durees.size() * 5 >= PARTIES_DU_PILOTE * 3, "le pilote gagne au moins 3 fois sur 5 (%d sur %d) : le combat est dur, c'est voulu" % [durees.size(), PARTIES_DU_PILOTE])
	if durees.is_empty():
		return
	durees.sort()
	print("DUREE PILOTE : de %.0f à %.0f s, au milieu %.0f s" % [durees[0], durees[-1], durees[durees.size() / 2]])
	# Voulu à 5 minutes pour un joueur : environ 200 s pour le pilote, qui va une fois et demie plus vite.
	# Si un essai passe sous 190 s, on allonge le combat, on ne touche plus à la borne.
	_verifier(durees[durees.size() / 2] > 190.0 and durees[durees.size() / 2] < 320.0, "plus de 3 min 10 pour le pilote (5 min pour un joueur) : au milieu %.0f s" % durees[durees.size() / 2])


# Sans se servir de la chaîne, on ne gagne pas : à 5 minutes, il garde au moins un quart de sa vie.
func _fautifs() -> void:
	for style: String in ["rien", "droit", "hasard"]:
		var issue := await _un_combat(style, 1, 0.0, 300.0)
		_verifier(not issue["gagne"] and float(issue["reste"]) >= 25.0, "« %s » ne gagne pas : il lui reste %d %% à la fin" % [style, roundi(issue["reste"])])


# /garm emmène toujours au combat ; une deuxième fois, elle le remet à neuf.
func _commande() -> void:
	Pilote.tout_relacher()
	_cour.free()
	_combat.interrompre()
	root.get_node("Joueur").personnage.restaurer_tout()
	# Le sol de la carte : sans lui, le héros tombe pendant le fondu et on le croit mal rendu.
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(40.0, 2.0, 40.0)
	sol.position.y = -1.0
	sol.add_child(forme)
	_monde.add_child(sol)
	var essai: Node = load("res://scenes/essais/essai_garm.tscn").instantiate()
	_monde.add_child(essai)
	var depart := Vector3(3.0, 0.2, 5.0)
	_heros.global_position = depart
	var passage := PassageMonde.de(_heros)
	_verifier(Commandes.executer("/garm").begins_with("En route"), "/garm : en route")
	await _jusqu_a(func() -> bool: return passage.nom == "cour_de_garm" and not passage._en_route, 10.0)
	_verifier(passage.nom == "cour_de_garm", "il est dans la cour")
	if passage.nom != "cour_de_garm":
		return
	var cour: Node3D = passage.monde
	_verifier(cour.global_position.distance_to(Vector3(-2000, 0, 1000)) < 0.1, "sa place vient de mondes.json")
	var but: Variant = cour.but_de_l_histoire()
	_verifier(but is Vector3 and (but as Vector3).distance_to(cour.combat.garm.global_position) < 0.1, "le repère de la quête 8 montre Garm, pas les ruines")
	cour.combat.garm.ficelle.oter(0)
	cour.combat.garm._courir()
	await _attendre(0.2)
	_verifier(cour.combat.duree > 0.0 and not cour.retour_permis(), "combat engagé : plus de retour")
	Commandes.executer("/garm")
	await _attendre(0.2)
	_verifier(passage.nom == "cour_de_garm" and cour.combat.garm.fait_quoi == cour.combat.garm.Garm.DORT and cour.combat.garm.debout() == 6
		and cour.retour_permis(), "/garm sur place : tout est à neuf, il reste chez Garm")
	Commandes.executer("/garm pierre")
	await _attendre(0.2)
	_verifier(cour.combat.garm.en_combat() and cour.combat.garm.ficelle.derniere() == 0, "/garm pierre : réveillé, la chaîne prise autour d'une pierre")
	Commandes.executer("/garm")
	await _attendre(0.2)
	passage.revenir(_heros)
	await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0)
	_verifier(_heros.global_position.distance_to(depart) < 1.5, "le retour ramène d'où il venait (à %.1f m)" % _heros.global_position.distance_to(depart))
	await _attendre(0.2)
	_verifier(get_nodes_in_group("blocs_de_garm").is_empty() and _monde.find_children("*", "MultiMeshInstance3D", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == load("res://scripts/mondes/garm/chaine.gd")).is_empty(), "il ne reste rien de lui sur la carte")
	essai.free()
	sol.free()


# Mourir chez Garm coûte exactement ce que coûte une mort sur la carte, et ramène au même endroit.
func _mort() -> void:
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(80.0, 2.0, 80.0)
	sol.position.y = -1.0
	sol.add_child(forme)
	_monde.add_child(sol)
	var depart := Marker3D.new()
	depart.name = "SpawnPoint"
	depart.position = Vector3(-12.0, 0.1, 9.0)
	_monde.add_child(depart)
	var abri: Node = load("res://scripts/retour_sur.gd").new()
	_monde.add_child(abri)
	var retour := _heros.get_node("RetourAuSpawn")
	var passage := PassageMonde.de(_heros)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	for chez_garm: bool in [false, true]:
		var ou := "chez Garm" if chez_garm else "sur la carte"
		_combat.interrompre()
		root.get_node("Joueur").personnage.restaurer_tout()
		_heros.global_position = Vector3(5.0, 0.2, 5.0)
		await _attendre(0.3)
		if chez_garm:
			passage.partir(_heros, "cour_de_garm")
			await _jusqu_a(func() -> bool: return passage.ailleurs() and not passage._en_route, 10.0)
			abri.proteger("test")
			_heros.global_position = passage.monde.to_global(Vector3(0.0, 0.2, 5.0))
			await _jusqu_a(func() -> bool: return passage.monde.combat.duree > 0.0, 6.0)
			_verifier(not root.get_node("Joueur").personnage.repit, "il se lève : la protection de l'arrivée tombe")
		root.get_node("Joueur").personnage.modifier_pv(-1000000)
		await _attendre(0.2)
		_verifier(retour._perdue and not abri.mort_gratuite(), "%s : la mort fait perdre la partie" % ou)
		retour._perdue = false  # la carte se rechargerait ; ici, seul le retour nous intéresse
		await _jusqu_a(func() -> bool: return _combat.est_vivant() and not retour.en_cours(), 20.0)
		await _attendre(0.5)
		_verifier(not passage.ailleurs() and _heros.global_position.distance_to(depart.position) < 1.5,
			"%s : il revient au départ (à %.1f m)" % [ou, _heros.global_position.distance_to(depart.position)])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
