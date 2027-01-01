extends SceneTree
## =============================================================================
## test_histoire_acte1b.gd — Quêtes 4 à 6 sur la vraie carte d'essai : le phare, la cale, la messe
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_acte1b.gd
## Chaque quête est jouée de son début (/histoire N) à sa fin, comme le ferait le joueur,
## gestes compris ; le journal de partie doit tout dire. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")


## Les erreurs du moteur et des scripts, pendant le test.
class Oreille extends Logger:
	var erreurs: PackedStringArray = []

	func _log_error(fonction: String, fichier: String, ligne: int, _code: String, raison: String,
			_editeur: bool, genre: int, _piles: Array[ScriptBacktrace]) -> void:
		if genre != ERROR_TYPE_WARNING:
			erreurs.append("%s (%s:%d %s)" % [raison, fichier, ligne, fonction])

var _joueur: CharacterBody3D
var _lignes: Array[String] = []
var _echecs := 0
var _oreille := Oreille.new()
var _histoire: Node
var _ecran: Node
var _acte: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	OS.add_logger(_oreille)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_tester_les_fiches()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	if Catalogue.a_un_systeme("navire_fantome"):
		Catalogue.forcer_systeme("navire_fantome", true)  # la quête 5 sur le vrai navire, quand il existe
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(90)
	_joueur = current_scene.get_node("Player")
	_joueur.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	_histoire = root.get_node_or_null("Histoire")
	_acte = current_scene.get_node_or_null("LieuxActe1b")
	_ecran = EcranHistoire.ici(current_scene)
	_verifier(_histoire != null, "l'histoire est là")
	_verifier(_acte != null and await _attendre(func() -> bool: return _acte.pret, 5.0), "les lieux des quêtes 4 à 6 sont posés")
	if _histoire != null and _acte != null and _acte.pret:
		root.get_node("/root/Joueur").personnage.definir_pv(999999)
		root.get_node("/root/Joueur").personnage.immortel = true
		_joueur.get_node("StatsVitales").invincible = true  # les gestes s'arrêtent à chaque coup reçu
		await _tester_le_canon()
		await _tester_le_phare()
		await _tester_la_cale()
		await _tester_la_scene_de_la_cale()
		await _tester_la_messe()
		await _tester_la_soeur_emportee()
		await _tester_le_gardien_de_dos()
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] quête 6 finie")), "le journal : la quête 6 est finie")
	if _acte != null:
		var anciens := {}
		for decor: Node in [_acte.phare, _acte.cale, _acte.messe]:  # le décor, pas les morts qu'ils lèvent
			anciens.merge(load("res://scripts/anciens_affiches.gd").chercher(decor))
		_verifier(anciens.is_empty(), "phare, épaves, registre : rien d'ancien à l'écran %s" % [anciens.keys()])
	print("-- le journal de l'histoire --")
	for ligne in _lignes:
		if ligne.begins_with("[histoire]"):
			print("    ", ligne)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_les_fiches() -> void:
	print("-- les fiches --")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	var fautes := Recit.fautes()
	_verifier(fautes.is_empty(), "aucune faute dans les fiches %s" % [fautes])
	for n in [4, 5, 6]:
		var fiche := Recit.par_numero(n)
		_verifier(not fiche.get("a_tester", {}).get("commande", "").is_empty(), "quête %d : un bouton « À tester »" % n)
		var texte := JSON.stringify(fiche).to_lower()
		_verifier(not "soldat du futur" in texte and not "!" in texte, "quête %d : sans Soldat du futur, sans cri" % n)


# --- Outils -----------------------------------------------------------------------------------

func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


# Au sol, à ce point (x, z).
## [param de_haut] : d'où l'on cherche le sol. Sous un toit (l'église), pas plus haut que le toit.
func _poser_au_sol(ou: Vector3, de_haut := 20.0) -> void:
	var sol: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ou.x, ou.y + de_haut, ou.z))
	_poser(Vector3(ou.x, (float(sol) if sol != null else ou.y) + 0.3, ou.z))


func _poser(ou: Vector3) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou
	_joueur.reset_physics_interpolation()


# Le vrai contrôleur : « avancer » tenu, le héros tourné vers chaque point l'un après l'autre
# (dans le repère de [param lieu], ou du monde sans lui), jusqu'à [param arrive_m] de lui. Faux
# s'il reste une seconde sans bouger, ou n'arrive pas en [param max_s] secondes.
func _marcher(lieu: Node3D, points: Array, nom: String, arrive_m: float, max_s: float) -> bool:
	Input.action_press("avancer")
	var ok := true
	for point: Vector3 in points:
		var but: Vector3 = lieu.to_global(point) if lieu != null else point
		var immobile := 0
		var avant := lieu.to_local(_joueur.global_position) if lieu != null else _joueur.global_position
		var images := 0
		while Vector2(_joueur.global_position.x - but.x, _joueur.global_position.z - but.z).length() > arrive_m:
			var vers := but - _joueur.global_position
			_joueur.tourner(angle_difference(_joueur.cap, atan2(vers.x, vers.z)))
			await physics_frame
			# Un lieu qui avance (le navire) : le but le suit, et buter se lit sur lui.
			if lieu != null:
				but = lieu.to_global(point)
			var ici := lieu.to_local(_joueur.global_position) if lieu != null else _joueur.global_position
			immobile = immobile + 1 if ici.distance_to(avant) < 0.01 else 0
			avant = ici
			images += 1
			if immobile > 60 or images > max_s * 60.0:
				var contre := []
				for k in _joueur.get_slide_collision_count():
					var choc := _joueur.get_slide_collision(k)
					var quoi: Object = choc.get_collider()
					contre.append("%s (%s)" % [(quoi as Node).name if quoi is Node else "?", choc.get_normal().snappedf(0.01)])
				print("    %s : arrêté en %s%s, à %.1f m de %s, %s, contre %s" % [nom, _joueur.global_position.snappedf(0.01),
					" (%s dans le lieu)" % lieu.to_local(_joueur.global_position).snappedf(0.01) if lieu != null else "",
					Vector2(vers.x, vers.z).length(), but.snappedf(0.01), "BUTE" if immobile > 60 else "trop long", contre])
				ok = false
				break
		if not ok:
			break
	Input.action_release("avancer")
	await _images(3)
	if ok:
		print("    %s : arrivé en %s" % [nom, _joueur.global_position.snappedf(0.01)])
	return ok


# F, la vraie touche du clavier, entrée par la fenêtre (une action fabriquée n'atteint pas
# _shortcut_input).
func _f_au_clavier() -> void:
	for appuye in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = appuye
		root.push_input(touche)
		await _images(3)


# Le chemin que la carte connaît (navigation_ennemis.gd), marché point par point.
func _par_les_chemins(but: Vector3, nom: String, max_s: float) -> bool:
	var carte := Navigation.pour(_joueur)
	if not await _attendre(func() -> bool: return carte.est_prete(), 30.0):
		print("    %s : la carte des chemins n'est pas prête" % nom)
		return false
	var route: PackedVector3Array = carte.chemin(_joueur.global_position, but)
	print("    %s : %d points, %.0f m à vol d'oiseau" % [nom, route.size(), _joueur.global_position.distance_to(but)])
	if route.size() < 2:
		return false
	return await _marcher(null, Array(route).slice(1), nom, 0.6, max_s)


# Le terrain seul (Calques.SOL), sous les murs de la salle et devant sa porte, comparé à son
# plancher (le lieu, relevé de releve_m). Enterrée : le terrain passe au-dessus du plancher.
# Soulevée : le plancher flotte à plus d'un mètre au-dessus du terrain, sous un mur.
func _ni_soulevee_ni_enterree(eglise: Node3D) -> bool:
	var nef: Dictionary = eglise.get("fiche")["nef"]
	var demi := Vector2(float(nef["longueur_m"]), float(nef["largeur_m"])) / 2.0
	var espace: PhysicsDirectSpaceState3D = (current_scene as Node3D).get_world_3d().direct_space_state
	var ecarts := {}
	var points := {"coin avant gauche": Vector2(-demi.x, demi.y), "coin avant droit": demi, "coin du fond gauche": -demi,
		"coin du fond droit": Vector2(demi.x, -demi.y), "milieu": Vector2.ZERO, "porte": Vector2(float(nef["porte"]["x"]), demi.y + 0.4),
		"pied du perron": Vector2(float(nef["porte"]["x"]), demi.y + 6.0)}
	for nom: String in points:
		var p := eglise.to_global(Vector3(points[nom].x, 0.0, points[nom].y))
		var touche: Dictionary = espace.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 150.0, p + Vector3.DOWN * 150.0, Calques.SOL))
		if not touche.is_empty():
			ecarts[nom] = touche["position"].y - eglise.global_position.y
	print("    église : terrain moins plancher, ", ecarts.keys().map(func(n: String) -> String: return "%s %+.2f m" % [n, ecarts[n]]))
	if ecarts.size() < points.size():
		print("    église : terrain introuvable sous %d points" % (points.size() - ecarts.size()))
		return false
	var murs: Array = ["coin avant gauche", "coin avant droit", "coin du fond gauche", "coin du fond droit"].map(func(n: String) -> float: return ecarts[n])
	return ecarts["porte"] < 0.05 and murs.max() < 0.3 and murs.min() > -1.0


func _l_eglise() -> Node3D:
	for lieu: Node in get_nodes_in_group(&"lieux_vivants"):
		if str(lieu.get("id")) == "eglise_noire":
			return lieu as Node3D
	return null


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


# Le repère de l'objectif (minimap et grande carte) à moins de 2 m de [param ou], deux fois
# à 1,5 s d'écart : il suit ce qui bouge.
func _repere_sur(ou: Callable) -> bool:
	for fois in 2:
		var pres := func() -> bool:
			var but := get_first_node_in_group("but_histoire") as Node3D
			var la: Vector3 = ou.call()
			return but != null and Vector2(but.global_position.x - la.x, but.global_position.z - la.z).length() < 2.0
		if not await _attendre(pres, 1.5):
			var but := get_first_node_in_group("but_histoire") as Node3D
			print("    le repère : %s, attendu %s" % [but.global_position.snappedf(0.1) if but != null else "aucun", (ou.call() as Vector3).snappedf(0.1)])
			return false
		if fois == 0:
			await _images(90)
	return true


func _combien(debut: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return l.begins_with(debut)).size()


func _a_dit(debut: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.begins_with(debut))


func _commencer(numero: int) -> void:
	_histoire.deroulement.tout_jouer = true  # la 6 est « à venir » tant que l'église manque : on la joue quand même
	_histoire._commande({"numero": numero})
	await _images(10)
	_verifier(_a_dit("[histoire] quête %d commencée" % numero), "quête %d : commencée, au journal" % numero)


func _jusqu_a(etape: String, secondes := 6.0) -> bool:
	return await _attendre(func() -> bool: return _etape() == etape, secondes)


# --- Quête 4 ----------------------------------------------------------------------------------

# Du haut de la tour de guet (l'escalier : test_tour_ouverte), le canon porte vers la côte.
func _tester_le_canon() -> void:
	print("-- quête 4, le canon de la tour --")
	_histoire.deroulement.preparer(4)
	var canon: Node3D = current_scene.get_node("Essais/Canon")
	var phare: Node3D = _acte.phare
	var vol: Node3D = _joueur.get_node("VolPlane")
	_poser(canon.global_position + Vector3(0.0, 0.3, 1.8))
	await _images(60)
	_verifier(_etape() == "canon", "quête 4 : au canon d'abord (%s)" % _etape())
	var repere: Variant = _ecran.ou_aller()
	_verifier(repere is Vector3 and Vector2(repere.x - canon.global_position.x, repere.z - canon.global_position.z).length() < 6.0, "le repère est sur la tour")
	var buts := get_nodes_in_group("but_histoire").map(func(n: Node3D) -> Vector3: return n.global_position)
	_verifier(buts.size() == 2 and buts.any(func(p: Vector3) -> bool: return Vector2(p.x - phare.global_position.x, p.z - phare.global_position.z).length() < 2.0),
		"et un second montre le phare, dès cette étape %s" % [buts])
	_verifier(str(_histoire.deroulement.etape_en_cours()["journal"]) == "Le phare s'est éteint. Va voir : le canon de la tour t'y portera.", "l'objectif dit où aller")
	await _f_au_clavier()
	_verifier(canon.occupe, "F : dans le canon")
	var vers := phare.global_position - canon.global_position
	canon.lacet = atan2(vers.x, vers.z)
	canon.angle = 42.0
	canon._orienter()
	await _images(5)
	_verifier(canon.permis, "rien ne barre le tir vers la côte")
	canon.tirer()
	await _images(5)
	_verifier(_etape() == "cote" and not _histoire.deroulement.memoire().sait("passe:04_le_phare/canon"), "tiré : la côte (%s)" % _etape())
	await _images(40)
	_verifier(get_nodes_in_group("but_histoire").size() == 1, "il ne reste que le repère du phare")
	Input.action_press("avancer")
	var images := 0
	while vol.actif() and images < 3600 and _etape() == "cote":
		vers = phare.global_position - _joueur.global_position
		_joueur.tourner(angle_difference(_joueur.cap, atan2(vers.x, vers.z)))
		await physics_frame
		images += 1
	Input.action_release("avancer")
	var reste := Vector2(phare.global_position.x - _joueur.global_position.x, phare.global_position.z - _joueur.global_position.z).length()
	_verifier(reste < 100.0, "posé à %.0f m du phare après %.0f s de vol, en %s" % [reste, images / 60.0, _joueur.global_position.snappedf(0.1)])
	vol.arreter()


func _tester_le_phare() -> void:
	print("-- quête 4, le phare --")
	await _commencer(4)
	_histoire.deroulement.finir_etape("canon")  # joué par _tester_le_canon()
	var phare: Node3D = _acte.phare
	_verifier(phare.get_node_or_null("PorteMuree") != null, "la porte est murée")
	_verifier(phare.find_children("*", "Label3D", true, false).size() >= 40, "la phrase est écrite des dizaines de fois")
	_verifier(_ecrit_a_plat(phare), "elle est dans la pierre : à plat sur un pan, jamais coupée, rien derrière le gardien")
	_verifier(phare.find_children("*", "SpotLight3D", true, false).is_empty(), "éteint : pas de faisceau")
	_verifier(phare.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Epave")).size() == phare.reglages["epaves"].size(), "les épaves des réglages sont sur la côte")
	for fiche: Dictionary in phare.reglages["epaves"]:
		_verifier(ResourceLoader.exists(str(fiche["modele"])), "épave : son modèle existe (%s)" % str(fiche["modele"]).get_file())
	_poser_au_sol(phare.to_global(Vector3(9.0, 0.0, 0.0)))
	_verifier(await _jusqu_a("porte"), "arrivé au phare : la porte murée")
	var du_rivage := func() -> Array: return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get_meta("origine", "") == "la côte aux épaves" and e.est_vivant())
	await _attendre(func() -> bool: return not du_rivage.call().is_empty(), 3.0)  # le phare les lève à son tour
	var rivage: Array = du_rivage.call()
	_verifier(not rivage.is_empty() and await _quitter_le_sol(rivage[0]), "un mort du rivage quitte le sol et revient, sans erreur")
	# Monté par la rampe avant d'ouvrir la porte : rien ne prend, une phrase le renvoie en bas.
	await _monter_la_rampe(phare, 0.0)
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] phare : en haut, la porte encore murée"), 2.0)
		and _etape() == "porte" and not phare.foyer.permis,
		"en haut avant la porte : le foyer ne prend pas, le jeu le dit (%s)" % _etape())
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] dit") and "la porte murée" in l), "au journal : la phrase qui renvoie en bas")
	_poser_au_sol(phare.porte.global_position + Vector3(2.4, 0.0, 0.0))  # hors de la rampe
	await _images(5)
	_verifier(phare.porte.clic_droit(), "on se met à abattre le mur")
	_verifier(await _attendre(func() -> bool: return phare.porte.fini, 20.0), "le mur tombe, pierre à pierre")
	_verifier(await _jusqu_a("sommet"), "la porte ouverte : il faut monter")
	_verifier(not phare.foyer.clic_droit(), "le feu ne s'allume pas d'en bas")
	_verifier(await _monter_la_rampe(phare, 0.0), "la rampe se monte à pied, du sol, par le milieu, jusqu'au foyer, sans tomber ni buter")
	_verifier(await _jusqu_a("allumer"), "au sommet : allumer")
	_verifier(await _monter_la_rampe(phare, 0.55), "par le bord du vide, jusqu'au foyer")
	_verifier(await _monter_la_rampe(phare, -0.45), "contre la tour, jusqu'au foyer")
	_verifier(await _monter_la_rampe(phare, -0.6), "frotté contre la tour tout du long, jusqu'au foyer")
	for ecart in [-0.3, -0.52]:  # entre les deux : là où un joint ou un pli arrêtait le héros
		_verifier(await _monter_la_rampe(phare, ecart), "à %+.2f m du milieu, jusqu'au foyer" % ecart)
	# Le chemin d'un vrai joueur (30/12) : contre la tour jusqu'en (-119.0, 14.3, -164.66), un saut,
	# posé en (-120.45, 14.92, -165.8). Puis F au foyer, la vraie touche.
	var saut_de := phare.to_local(Vector3(-119.0, 0.0, -164.66))
	var saut_vers := phare.to_local(Vector3(-120.45, 0.0, -165.8))
	_verifier(await _monter_la_rampe(phare, Vector2(saut_de.x, saut_de.z).length() - float(phare.reglages["rampe"]["rayon_m"]),
		Vector2(saut_de.x, saut_de.z), Vector2(saut_vers.x, saut_vers.z)), "le chemin du joueur, avec son saut, jusqu'au foyer")
	_verifier(await _attendre(func() -> bool: return phare.foyer.permis and phare.foyer.a_portee(), 2.0), "le foyer est à portée, là où il est arrivé")
	await _toucher("fouiller")
	_verifier(phare.foyer.en_cours or phare.allume, "F : on allume")
	_verifier(await _attendre(func() -> bool: return phare.allume, 10.0), "le feu prend")
	var tourne: float = phare.get_node("Feu/Faisceau").rotation.y
	await _images(20)
	_verifier(phare.find_children("*", "SpotLight3D", true, false).size() == 2 and not is_equal_approx(tourne, phare.get_node("Feu/Faisceau").rotation.y),
		"deux faisceaux, et ils tournent")
	_verifier(await _jusqu_a("gardien"), "le gardien remonte")
	_verifier(await _attendre(func() -> bool: return phare.gardien != null and _a_dit("[histoire] phare : le gardien se retourne"), 3.0),
		"le gardien se retourne, il est remonté")
	if phare.gardien != null:
		_verifier(await _quitter_le_sol(phare.gardien), "le gardien (sans carte des chemins) quitte le sol et revient, sans erreur")
	if phare.gardien != null:
		phare.gardien.subir_degats(999999)
	_verifier(await _attendre(func() -> bool: return _histoire.deroulement.situation(Recit.par_numero(4)) == "finie", 6.0), "quête 4 finie")
	for ligne in ["[histoire] passage : phare", "[histoire] passage : porte murée ouverte", "[histoire] geste : la porte murée, fait",
			"[histoire] passage : sommet du phare", "[histoire] passage : phare allumé", "[histoire] phare : le gardien se retourne",
			"[histoire] passage : gardien abattu", "[histoire] quête 4 finie", "[histoire] phare : 3 morts debout sur la grève", "[histoire] phare : « Ne pas allumer. » écrit"]:
		_verifier(_a_dit(ligne), "au journal : %s" % ligne)
	var memoire = root.get_node("Joueur").histoire
	_verifier(memoire.sait("fait:phare_allume") and memoire.est_mort("gardien_phare"), "la mémoire : phare allumé, gardien mort")


# Repoussé et projeté en l'air, il retombe et reprend pied ; rien ne se plaint au journal.
func _quitter_le_sol(mort: CharacterBody3D) -> bool:
	var avant := _oreille.erreurs.size()
	mort.global_position += Vector3.UP * 1.5
	mort.reset_physics_interpolation()
	await physics_frame
	var controles := Controles.de(mort)
	if controles != null:
		controles.repousser(Vector3.RIGHT, 0.5)  # le petit recul : il note où il avait pied
		controles.projeter(Vector3.LEFT, 2.0, 0.6)
	var retombe: bool = await _attendre(func() -> bool: return mort.is_on_floor(), 4.0)
	await _images(30)
	for erreur in _oreille.erreurs.slice(avant):
		print("    erreur : ", erreur)
	return retombe and _oreille.erreurs.size() == avant


# Chaque phrase sur la face plate d'un pan, toute entière dans le pan ; sous libre_sous_m,
# aucune sur le pan du gardien.
func _ecrit_a_plat(phare: Node3D) -> bool:
	var tour: Dictionary = phare.reglages["tour"]
	var n := int(tour["pans"])
	var dedans := float(tour["rayon_m"]) - float(tour["epaisseur_m"]) / 2.0
	var demi := dedans * tan(PI / n)
	for ecrit: Label3D in phare.find_children("*", "Label3D", true, false):
		if ecrit.text != str(phare.reglages["ecrit"]["texte"]):
			continue  # pas la phrase : le nom d'un geste
		var police: Font = ecrit.font if ecrit.font != null else ThemeDB.fallback_font
		var pan := wrapi(roundi(atan2(ecrit.position.z, ecrit.position.x) / (TAU / n)), 0, n)
		var radial := Vector3(cos(TAU * pan / n), 0.0, sin(TAU * pan / n))
		var tangente := Vector3(-radial.z, 0.0, radial.x)
		var demi_long := police.get_string_size(ecrit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ecrit.font_size).x * ecrit.pixel_size / 2.0
		if absf(ecrit.position.dot(radial) - dedans) > 0.02 or ecrit.basis.z.dot(-radial) < 0.99:
			print("    écrit décollé du mur, pan %d" % pan)
			return false
		if absf(ecrit.position.dot(tangente)) + demi_long > demi:
			print("    écrit coupé, pan %d" % pan)
			return false
		if pan == n / 2 and ecrit.position.y < float(phare.reglages["ecrit"]["libre_sous_m"]):
			print("    écrit derrière le gardien")
			return false
	return true


# Le vrai contrôleur du héros et la vraie touche : « avancer » tenu, le héros tourné vers où
# il va comme à la souris. Du sol, le long de la rampe, à [param ecart] de son milieu (+ : vers
# le vide), puis droit vers le foyer dès que le jeu le dit au sommet (le pilote fait ainsi). Il
# doit y arriver sans buter ni tomber.
# Avec [param saut_de] (à plat, dans le phare) : arrivé là, un saut vers [param saut_vers].
func _monter_la_rampe(phare: Node3D, ecart: float, saut_de := Vector2.INF, saut_vers := Vector2.INF) -> bool:
	var rampe: Dictionary = phare.reglages["rampe"]
	var R := float(rampe["rayon_m"]) + ecart
	var a := deg_to_rad(float(rampe["depart_deg"])) - 0.15
	# Au pied, sur le vrai sol : la rampe fait deux tours, son bout est juste au-dessus. Le
	# rayon part donc de 2 m, sous le premier tour.
	var pied: Variant = PlaceDeCombat.terrain(current_scene, phare.to_global(Vector3(cos(a) * R, 2.0, sin(a) * R)))
	_poser(phare.to_global(Vector3(cos(a) * R, (float(pied) - phare.global_position.y if pied != null else 0.0) + 0.3, sin(a) * R)))
	await _images(10)
	var depart_y := phare.to_local(_joueur.global_position).y
	var plus_haut := 0.0
	var en_haut := false
	var arrive := false
	var immobile := 0
	var saute := false
	var avant := _joueur.global_position
	Input.action_press("avancer")
	for i in 60 * 50:
		var ici := phare.to_local(_joueur.global_position)
		plus_haut = maxf(plus_haut, ici.y)
		var angle := atan2(ici.z, ici.x)
		var a_plat := Vector2(ici.x, ici.z).length()
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var sommet: bool = phare.au_sommet(ici)
		if sommet and not en_haut:
			print("    au sommet à %.2f m de haut, à %.1f m du milieu" % [ici.y, a_plat])
		en_haut = en_haut or (sommet and saut_de == Vector2.INF)  # le joueur, lui, saute où il a sauté
		if en_haut and ici.y < phare.hauteur - 2.2:
			break  # tombé
		if en_haut and a_plat < 2.45 and _joueur.is_on_floor():
			arrive = true
			break
		if saut_de != Vector2.INF and not saute and ici.y > phare.hauteur - 1.5 \
				and wrapf(angle - saut_de.angle(), -PI, PI) >= 0.0:
			saute = true
			en_haut = true
			print("    saut en %s (%.2f m de haut, à %.2f m du milieu)" % [_joueur.global_position.snappedf(0.01), ici.y, a_plat])
			var g_saut := phare.global_transform.basis * Vector3(saut_vers.x - ici.x, 0.0, saut_vers.y - ici.z)
			_joueur.tourner(angle_difference(_joueur.cap, atan2(g_saut.x, g_saut.z)))
			Input.action_press("sauter")
			await physics_frame
			Input.action_release("sauter")
			continue
		immobile = immobile + 1 if _joueur.global_position.distance_to(avant) < 0.01 else 0
		avant = _joueur.global_position
		if immobile > 60:
			break  # une seconde sans bouger, la touche tenue : il bute
		var vers := -radial if en_haut else \
			Vector3(-sin(angle), 0.0, cos(angle)) + radial * (R - a_plat) * 0.8
		var g := phare.global_transform.basis * vers
		_joueur.tourner(angle_difference(_joueur.cap, atan2(g.x, g.z)))
		await physics_frame
	Input.action_release("avancer")
	await _images(5)
	var ici := phare.to_local(_joueur.global_position)
	print("    rampe (à %+.2f m du milieu) : parti de %.1f m, %.1f m atteints sur %.1f ; au bout, à %.1f m du foyer, à %.1f m de haut%s" % [
		ecart, depart_y, plus_haut, phare.hauteur, Vector2(ici.x, ici.z).length(), ici.y, ", BUTE" if immobile > 60 else ""])
	return depart_y < 1.0 and arrive and absf(ici.y - phare.hauteur) < 0.4 and phare.foyer.a_portee()


# Une vraie touche : celle du clavier liée à l'action (une action fabriquée n'atteint pas
# _shortcut_input), entrée par la fenêtre comme au clavier.
func _toucher(action: String) -> void:
	for appuye in [true, false]:
		var touche: InputEvent = InputMap.action_get_events(action)[0].duplicate()
		touche.pressed = appuye
		root.push_input(touche)
		await _images(3)


# --- Quête 5 ----------------------------------------------------------------------------------

func _tester_la_cale() -> void:
	print("-- quête 5, trois coups de cloche --")
	await _commencer(5)
	var cale: Node3D = _acte.cale
	if cale.navire() != null:
		await _tester_le_navire(cale)
	else:
		_verifier(await _attendre(func() -> bool: return cale.epave != null, 3.0), "sans navire : une épave échouée")
		_poser_au_sol(cale.trappe.global_position + Vector3(1.0, 0.0, 0.0))
		_verifier(await _jusqu_a("cale"), "à bord de l'épave : la cale")
		_poser_au_sol(cale.trappe.global_position + Vector3(0.8, 0.0, 0.0))
		await _images(40)
		_verifier(cale.trappe.clic_droit(), "on arrache la trappe")
		_verifier(await _jusqu_a("soeur", 15.0), "la cale ouverte : quelqu'un se relève")
		_verifier(await _attendre(func() -> bool: return cale.soeur != null, 3.0), "la sœur d'Isaure est debout")
		if cale.soeur != null:
			cale.soeur.subir_degats(999999)
	_verifier(await _jusqu_a("retour"), "abattue : rapporter l'anneau")
	await _le_gobelin(true)
	_verifier(await _jusqu_a("anneau"), "l'anneau repris : chez Isaure (%s)" % _etape())
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier("meilleure" in dite, "Isaure prend l'anneau, donne sa lame (%s)" % dite.replace("\n", " / "))
	_verifier(_histoire.deroulement.situation(Recit.par_numero(5)) == "finie", "quête 5 finie")
	for ligne in ["[histoire] choix soeur : abattue", "[histoire] quête 5 finie", "[histoire] retour : l'anneau est pris",
			"[histoire] retour : gobelin tue, l'anneau est au héros"]:
		_verifier(_a_dit(ligne), "au journal : %s" % ligne)
	await _tester_l_anneau_perdu()


# Sur le retour, le vrai gobelin prend l'anneau et rien du sac ; [param tuer] : rattrapé, sinon il s'enfuit.
func _le_gobelin(tuer: bool) -> void:
	var joueur := root.get_node("Joueur")
	var systeme: Node3D = get_first_node_in_group("gobelin_voleur")
	joueur.inventaire.ajouter("epee:rare")
	var avant: Dictionary = joueur.inventaire.vers_dictionnaire().duplicate()
	var ecrit: String = _ecran.objectif_ecrit()
	_verifier("Isaure" in ecrit and not "gobelin" in ecrit, "rien ne l'annonce : « %s »" % ecrit)
	_poser_au_sol(Vector3(-10.0, 0.0, 34.0))
	_verifier(await _attendre(func() -> bool: return is_instance_valid(systeme.voleur), 15.0), "loin de la côte, le gobelin vient")
	if not is_instance_valid(systeme.voleur):
		return
	_verifier(await _attendre(func() -> bool: return _combien("[histoire] retour : l'anneau est pris") > (0 if tuer else 1), 25.0), "il prend l'anneau")
	await _images(40)
	_verifier("Rattrape-le" in _ecran.objectif_ecrit(), "l'objectif change : « %s »" % _ecran.objectif_ecrit())
	_verifier(joueur.inventaire.vers_dictionnaire() == avant, "rien d'autre n'a quitté le sac")
	if not is_instance_valid(systeme.voleur):
		return
	var lui: Node3D = systeme.voleur
	_verifier(await _repere_sur(func() -> Vector3: return lui.global_position), "le repère le suit")
	if tuer:
		lui.subir_degats(999999)
	else:
		_verifier(await _attendre(func() -> bool: return _etape() != "retour", 60.0), "il s'enfuit dans son terrier")
	await _images(40)
	joueur.inventaire.retirer("epee:rare")


# Le gobelin enfui : l'anneau est perdu, Isaure le dit, et la quête finit quand même.
func _tester_l_anneau_perdu() -> void:
	print("-- quête 5, l'anneau perdu --")
	var d = _histoire.deroulement
	d.preparer(5)
	d.finir_etape("cloche")
	d.finir_etape("cale")
	d.choisir("abattue")
	_verifier(_etape() == "retour", "de nouveau sur le retour (%s)" % _etape())
	await _le_gobelin(false)
	_verifier(_etape() == "anneau" and root.get_node("Joueur").histoire.sait("perdu:anneau"), "l'anneau est perdu, l'histoire continue (%s)" % _etape())
	_verifier("gobelin" not in _ecran.objectif_ecrit(), "l'objectif est redevenu le sien : « %s »" % _ecran.objectif_ecrit())
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier("Tu l'avais" in dite and "meilleure" in dite and not "enclume" in dite, "Isaure, sans l'anneau (%s)" % dite.replace("\n", " / "))
	_verifier(d.situation(Recit.par_numero(5)) == "finie", "quête 5 finie sans l'anneau")


# Le vrai navire fantôme (système « navire_fantome ») : le feu l'appelle, on monte, on ouvre.
func _tester_le_navire(cale: Node3D) -> void:
	print("(le navire fantôme est là)")
	var navire: Node = cale.navire()
	var Horloge: GDScript = load("res://scripts/horloge_du_monde.gd")
	Horloge.imposee = 1  # sous un test, l'horloge du monde ne fait rien venir
	var horloge: Node = Horloge.de(cale)
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] cale : le feu du phare appelle le navire"), 10.0), "le feu appelle le navire")
	# L'attente d'un joueur, au temps du jeu, sans rien abréger.
	_verifier(_ecran.objectif_ecrit().contains("Une cloche, au large. Attends-le sur la grève."), "l'objectif dit d'attendre : « %s »" % _ecran.objectif_ecrit())
	var images_d_attente := 0
	while navire.pont == null and images_d_attente < 30 * 60:
		await physics_frame
		images_d_attente += 1
	_verifier(navire.pont != null and images_d_attente <= 16 * 60, "le navire est là, %.1f s après l'appel" % (images_d_attente / 60.0))
	_verifier(await _attendre(func() -> bool: return _ecran.objectif_ecrit().contains("Monte à bord."), 2.0), "l'objectif change : « %s »" % _ecran.objectif_ecrit())
	if navire.pont == null:
		return
	# Au pied du phare, là où l'étape montre la grève, rien ne la finit : seulement monter à bord.
	var phare: Node3D = _acte.phare
	var lieu := Vector3(-121.0, 0.0, -168.0)
	var a_cote := lieu
	for k in 16:
		a_cote = lieu + Vector3(7.0, 0.0, 0.0).rotated(Vector3.UP, k * TAU / 16.0)
		if Vector2(a_cote.x - phare.global_position.x, a_cote.z - phare.global_position.z).length() > float(phare.reglages["tour"]["rayon_m"]) + 3.0:
			break
	_poser_au_sol(a_cote)
	await _images(150)
	_verifier(_etape() == "cloche", "à 7 m du lieu de l'étape, au pied du phare, sans monter : on attend encore le navire (%s)" % _etape())
	# Raté : il repart sans lui. Une phrase, l'objectif annonce son retour, et il repasse au
	# plus tard en 3 min (l'attente est abrégée ici) ; une cloche au large quand la brume monte.
	var regle: Dictionary = _acte.reglages["navire"]
	var signes_s := float(horloge.reglages["evenements"]["navire"]["signes_s"]) if horloge.get("reglages") is Dictionary else 60.0
	navire._repartir_au_large()  # ce qu'il fait au bout de son trajet
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] dit :  : " + str(regle["phrase_rate"])), 3.0), "raté : une phrase le dit")
	_verifier(await _attendre(func() -> bool: return _ecran.objectif_ecrit() != "" and _a_dit("[histoire] cale : pas de navire, l'objectif : " + str(regle["ou_rate"])), 3.0), "raté : l'objectif dit qu'il repassera")
	_verifier(cale._appel_dans > 0.0 and cale._appel_dans + signes_s <= 180.0, "il repasse en moins de 3 min (%.0f s + %.0f s de brume)" % [cale._appel_dans, signes_s])
	cale._appel_dans = 0.2
	_verifier(await _attendre(func() -> bool: return horloge.etat("navire") == "signes", 5.0), "la brume l'annonce")
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] cale : une cloche au large"), 3.0), "une cloche au large, une fois")
	for i in 400:
		if horloge.etat("navire") != "signes":
			break
		horloge.avancer(0.5)
		await physics_frame
	_verifier(await _attendre(func() -> bool: return navire.pont != null, 5.0), "il repasse")
	if navire.pont == null:
		return
	# Comme un joueur, la touche avancer tenue : de la grève, dans l'eau jusqu'au pied du mât
	# cassé, le long du mât jusqu'au pont, par l'escalier côté côte jusqu'au pont arrière,
	# puis jusqu'à la trappe ; F. Le navire avance pendant ce temps, les points le suivent.
	# Les coups ne sont pas l'essai.
	var pont: Node3D = navire.pont
	_joueur.get_node("CombatJoueur").intouchable = true
	var pied_du_mat := pont.to_global(Vector3(12.5, 0.0, 3.0))
	# Ce que voit le joueur : la phrase et l'objectif nomment le mât, le repère y est et suit le navire.
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] dit :  : Son grand mât"), 3.0), "une phrase nomme le mât brisé")
	_verifier(_a_dit("[histoire] cale : l'objectif, au pied du mât brisé"), "l'objectif va au pied du mât")
	_verifier(await _repere_sur(func() -> Vector3: return pont.to_global(Vector3(12.5, 0.0, 3.0))), "le repère est au pied du mât, et le suit")
	pied_du_mat = pont.to_global(Vector3(12.5, 0.0, 3.0))
	# Du côté de la mer : la carte des chemins, elle, passe au travers de la tour.
	_poser_au_sol(Vector3(-132.0, 0.0, -174.0))
	await _images(10)
	_verifier(await _par_les_chemins(navire.greve(), "du pied du phare à la grève", 30.0), "à pied, du phare à la grève, sans buter")
	_verifier(await _marcher(pont, [Vector3(16.0, 0.0, 3.0), Vector3(12.5, 0.0, 3.0), Vector3(9.5, 0.0, 3.0), Vector3(3.0, 0.0, 3.0),
		Vector3(2.9, 0.0, 1.8), Vector3(2.9, 0.0, -1.6), Vector3(2.9, 0.0, -4.5), Vector3(1.0, 0.0, -7.0)],
		"de la grève à la trappe, par le mât", 0.8, 40.0), "à pied et à la nage, de la grève jusqu'à la trappe, par le mât cassé")
	_verifier(navire.a_bord, "à bord")
	_verifier(await _jusqu_a("cale", 5.0), "à bord : la trappe")
	_verifier(await _repere_sur(func() -> Vector3: return navire.trappe.global_position), "à bord, le repère est sur la trappe")
	# À la toute dernière seconde : ses trois coups sonnés, il ne reste que le temps d'arracher
	# les planches. La trappe ouverte, il ne repart plus avant la fin de la scène.
	while navire.coups < 3:
		navire._sonner()
	var partis := _combien("[navire] reparti au large")
	var planches_s: float = float(navire.reglages["trappe"]["planche_s"]) * navire.trappe.planches.size()
	navire._fin = navire.temps + planches_s + 0.5
	await _f_au_clavier()
	_verifier(navire.trappe.arrache or _etape() != "cale", "F : on arrache les planches")
	_verifier(await _attendre(func() -> bool: return navire.trappe.planches.is_empty() or navire.pont == null, planches_s + 2.0) and navire.pont != null,
		"la dernière planche arrachée avant son départ (%.1f s avant)" % (navire._fin - navire.temps))
	_verifier(await _jusqu_a("soeur", 10.0), "la trappe ouverte : quelqu'un se relève")
	_verifier(await _attendre(func() -> bool: return cale.soeur != null, 6.0), "la sœur d'Isaure sort la dernière")
	_verifier(navire.pont != null and navire.temps > navire._fin and _combien("[navire] reparti au large") == partis,
		"son heure passée, le navire attend la fin de la scène (%.1f s de plus)" % (navire.temps - navire._fin))
	await _images(120)
	_verifier(navire.pont != null and _etape() == "soeur", "deux secondes plus tard, il attend encore")
	if cale.soeur != null:
		_verifier(cale.soeur in navire.equipage.tous(), "elle est de l'équipage : elle part avec le navire")
		cale.soeur.subir_degats(999999)
	_verifier(_a_dit("[histoire] cale : la sœur d'Isaure se relève"), "au journal : elle se relève")
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] cale : la scène finie (elle à terre)"), 3.0), "elle à terre, le navire peut repartir")
	# Il redescend pendant que le navire avance : à pied jusqu'au flanc, puis d'un saut par-dessus bord, comme
	# les captifs (du pont, le mât brisé est trop haut pour s'y remettre à pied). Puis il marche à terre.
	_verifier(await _marcher(pont, [Vector3(2.9, 0.0, -4.5), Vector3(2.9, 0.0, -1.6), Vector3(2.9, 0.0, 1.0)], "de la trappe au flanc", 0.5, 40.0),
		"à pied, de la trappe au flanc")
	_joueur.tourner(angle_difference(_joueur.cap, PI / 2.0))
	Input.action_press("avancer")
	Input.action_press("sauter")
	await _images(6)
	Input.action_release("sauter")
	await _images(60)
	Input.action_release("avancer")
	await _images(30)
	_verifier(not navire.a_bord and _joueur.is_on_floor() and _joueur.global_position.y < 2.0, "il est à terre, debout, en %s" % _joueur.global_position.snappedf(0.1))
	_verifier(await _par_les_chemins(navire.greve(), "du navire à la grève", 30.0), "et il s'en va à pied, rien ne le retient")
	_joueur.get_node("CombatJoueur").intouchable = false
	_verifier(await _attendre(func() -> bool: return _combien("[navire] reparti au large") > partis, float(navire.reglages["cloche"]["sursis_s"]) + 3.0),
		"puis il repart, après son sursis")
	Horloge.imposee = 0


# --- Quête 6 ----------------------------------------------------------------------------------

# Tout le trajet à pied, le vrai contrôleur et les vraies touches : de chez Isaure (la fin de la
# quête 5) vers le repère de l'écran, jusqu'au parvis ; puis autour de l'autel, par le perron,
# le porche et la porte, jusqu'au registre sous la lampe, et F. Les coups ne sont pas l'essai :
# le héros est intouchable, les morts sont couchés d'un coup.
func _tester_la_messe() -> void:
	print("-- quête 6, l'église noire --")
	await _commencer(6)
	var messe: Node3D = _acte.messe
	var combat := _joueur.get_node("CombatJoueur")
	combat.intouchable = true
	_poser_au_sol(Vector3(79.0, 0.0, -11.0))  # près d'Isaure, là où finit la quête 5
	await _images(10)
	var repere: Variant = _ecran.ou_aller() if _ecran != null else null
	_verifier(repere is Vector3, "l'écran montre où aller : %s" % [repere])
	var eglise := _l_eglise()
	_verifier(eglise != null, "l'église noire est sur la carte")
	if not (repere is Vector3) or eglise == null:
		combat.intouchable = false
		return
	_verifier(_ni_soulevee_ni_enterree(eglise), "l'église est posée sur le terrain, ni soulevée ni enterrée")
	# Jusqu'au bout de l'allée par les chemins de la carte (un joueur qui connaît la route) ; puis
	# l'allée, à 13 m du prêtre, à 7 m du dernier rang : la messe, pas encore troublée.
	_verifier(await _par_les_chemins(eglise.to_global(Vector3(-0.1, 0.0, 45.0)), "de chez Isaure au bout de l'allée", 120.0),
		"à pied, de chez Isaure jusqu'à l'église")
	_verifier(await _marcher(eglise, [Vector3(-0.1, 0.0, 45.0), Vector3(-0.1, 0.0, 28.5)], "l'allée", 0.7, 40.0), "puis l'allée des braseros")
	_verifier(await _jusqu_a("messe"), "à l'église : la messe")
	_verifier(await _attendre(func() -> bool: return messe.pretre != null, 3.0), "le prêtre est là")
	_verifier(messe.fideles.size() >= 4, "ses fidèles aussi (%d)" % messe.fideles.size())
	await _images(20)
	var en_rangs: Array = messe.fideles + [messe.pretre]
	_verifier(messe.en_messe and en_rangs.all(func(m: Variant) -> bool: return is_instance_valid(m) and Coulisses.y_est(m)),
		"pendant la messe : personne n'est une cible")
	_verifier(en_rangs.all(func(m: Node) -> bool: return m.get_node_or_null("BarreVie") == null or not m.get_node("BarreVie").visible),
		"pendant la messe : ni barre de vie")
	_verifier(messe.fideles.all(func(m: Node) -> bool: return not m.modele_racine.find_children("Recueilli", "SkeletonModifier3D", true, false).is_empty()),
		"pendant la messe : recueillis, la tête baissée")
	_verifier(messe.get_node_or_null("Autel") != null and messe.get_node("Autel").find_children("*", "OmniLight3D", true, false).size() >= 2,
		"l'autel et ses cierges allumés")
	await _marcher(null, [messe.global_position + (eglise.global_basis.z * 4.5)], "vers les rangs", 0.7, 10.0)
	_verifier(await _attendre(func() -> bool: return not messe.en_messe and _a_dit("[histoire] messe : rompue, le héros s'approche"), 3.0),
		"le héros approche : la messe est rompue")
	_verifier(messe.fideles.all(func(m: Node) -> bool: return not Coulisses.y_est(m)), "rompue : ils redeviennent des cibles")
	if messe.pretre != null:
		messe.pretre.subir_degats(999999)
	_verifier(await _jusqu_a("registre"), "le prêtre à terre : le registre")
	for fidele in messe.fideles:
		if is_instance_valid(fidele) and fidele.est_vivant():
			fidele.subir_degats(999999)
	_verifier(await _attendre(func() -> bool: return messe.registre != null, 3.0), "le registre est posé")
	await _images(60)  # les corps tombent
	# Autour de l'autel par la droite, le perron, le porche, la porte ; entre les poteaux, vers la lampe.
	var dedans := [Vector3(4.8, 0.0, 19.0), Vector3(4.8, 0.0, 12.5), Vector3(-0.1, 0.0, 11.0), Vector3(-0.1, 0.0, 7.0),
		Vector3(-0.1, 0.0, 4.4), Vector3(-0.1, 0.0, 0.0)]
	_verifier(await _marcher(eglise, dedans, "jusque dans l'église", 0.5, 30.0), "à pied, par le perron, le porche et la porte, dans l'église")
	var lu: Vector3 = messe.registre.global_position
	_verifier(await _marcher(null, [lu + (eglise.global_basis.x * -1.2)], "jusqu'au registre", 0.5, 15.0), "jusqu'au registre, sous la lampe")
	_verifier(await _attendre(func() -> bool: return messe.registre.a_portee(), 1.0), "le registre est à portée")
	await _f_au_clavier()
	_verifier(messe.registre.en_cours or messe.registre.fini, "F : on lit")
	_verifier(await _attendre(func() -> bool: return _histoire.deroulement.situation(Recit.par_numero(6)) == "finie", 10.0), "quête 6 finie")
	for ligne in ["[histoire] messe : le prêtre est là", "[histoire] passage : prêtre abattu", "[histoire] messe : le registre est posé",
			"[histoire] geste : le registre, fait", "[histoire] passage : registre lu", "À la première page"]:
		_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with(ligne) or l.begins_with("[histoire] dit") and ligne in l),
			"au journal : %s" % ligne)
	_verifier(root.get_node("Joueur").histoire.sait("vu:registre"), "la mémoire : le registre est vu")
	_verifier(_a_dit("[histoire] quête 7 commencée"), "la quête 7 suit")


# --- L'autre chemin : la sœur emportée par le navire, retrouvée à la messe ------------------------

# « À tester », la scène de la cale : /cale, sur le pont du navire à quai, la trappe à côté.
func _tester_la_scene_de_la_cale() -> void:
	print("-- quête 5, le bouton de la scène de la cale --")
	var cale: Node3D = _acte.cale
	var navire: Node = cale.navire()
	if navire == null:
		return
	_histoire.deroulement.tout_jouer = true
	var Horloge: GDScript = load("res://scripts/horloge_du_monde.gd")
	Horloge.imposee = 1  # sous un test, l'horloge du monde ne fait rien venir d'elle-même
	print("    /cale : %s" % load("res://scripts/commandes_terminal.gd").executer("/cale"))
	_verifier(await _attendre(func() -> bool: return navire.pont != null and navire.a_bord, 8.0), "/cale : sur le pont du navire")
	_verifier(await _jusqu_a("cale", 3.0), "/cale : l'étape de la trappe")
	if navire.pont == null:
		return
	var z: float = navire.pont.global_position.z
	await _images(120)
	_verifier(absf(navire.pont.global_position.z - z) < 0.05, "/cale : à quai, il n'avance pas (%.2f m en 2 s)" % (navire.pont.global_position.z - z))
	_verifier(navire.trappe.a_portee(), "/cale : la trappe à portée")
	_joueur.get_node("CombatJoueur").intouchable = true
	await _f_au_clavier()
	_verifier(await _jusqu_a("soeur", 15.0), "/cale : les planches arrachées, quelqu'un se relève")
	_verifier(await _attendre(func() -> bool: return cale.soeur != null, 6.0), "/cale : la sœur d'Isaure debout")
	if cale.soeur != null:
		cale.soeur.subir_degats(999999)
	_verifier(await _jusqu_a("retour", 5.0), "/cale : abattue, la quête suit")
	_poser_au_sol(Vector3(float(navire.reglages["couloir"]["cote_x"]) + 4.0, 0.0, _joueur.global_position.z))
	_joueur.get_node("CombatJoueur").intouchable = false
	Horloge.imposee = 0


func _tester_la_soeur_emportee() -> void:
	print("-- quête 5, la sœur emportée ; quête 6, au premier rang --")
	await _commencer(5)
	_histoire._commande_passer({})
	_histoire._commande_passer({})
	await _images(5)
	_histoire._commande_choix({"option": "emportee"})
	_verifier(await _jusqu_a("anneau"), "emportée : retourner voir Isaure")
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier("Ramène-la" in dite and not "meilleure" in dite, "Isaure, les mains vides (%s)" % dite.replace("\n", " / "))
	await _commencer(6)
	var memoire = root.get_node("Joueur").histoire
	memoire.noter("choix:soeur", "emportee")  # /histoire 6 prend le premier chemin : on change de chemin
	memoire.ressusciter("soeur_isaure")
	var messe: Node3D = _acte.messe
	messe._oublier()
	_poser_au_sol(messe.global_position + Vector3(0.0, 0.0, 30.0))
	_verifier(await _attendre(func() -> bool: return is_instance_valid(messe.pretre), 3.0), "une autre messe")
	var rangs: int = messe.reglages["eglise"]["fideles"].size() + 1
	_verifier(messe.fideles.size() == rangs, "la sœur d'Isaure au premier rang (%d fidèles)" % messe.fideles.size())
	_verifier(_a_dit("[histoire] messe : le prêtre est là, %d fidèles, la sœur d'Isaure au premier rang" % rangs), "au journal : la sœur au premier rang")
	var soeur: Node = messe.fideles[-1] if not messe.fideles.is_empty() else null
	if soeur != null:
		soeur.subir_degats(999999)
	_verifier(await _attendre(func() -> bool: return root.get_node("Joueur").histoire.est_mort("soeur_isaure"), 3.0),
		"abattue à l'église : sa place reste vide")
	_verifier(_a_dit("[histoire] messe : la sœur d'Isaure est à terre"), "au journal : la sœur à terre")


# --- L'autre chemin du phare : le gardien frappé contre son mur, avant le feu -------------------

func _tester_le_gardien_de_dos() -> void:
	print("-- quête 4, le gardien frappé de dos --")
	await _commencer(4)
	_histoire.deroulement.finir_etape("canon")  # joué par _tester_le_canon()
	_verifier(await _attendre(func() -> bool: return _a_dit("[histoire] phare : rebâti"), 3.0), "le phare est rebâti pour la quête reprise")
	var phare: Node3D = _acte.phare
	_verifier(not phare.allume and not phare.porte_ouverte, "éteint et muré")
	_verifier(_a_dit("[histoire] phare : bâti en") and _lignes.filter(func(l: String) -> bool: return l.begins_with("[histoire] phare : bâti en")) \
		.all(func(l: String) -> bool: return l == _lignes.filter(func(m: String) -> bool: return m.begins_with("[histoire] phare : bâti en"))[0]),
		"rebâti à la même place")
	_verifier(is_instance_valid(phare.gardien) and phare.gardien.distance_detection == 0.0, "le gardien est contre son mur, il ne voit personne")
	if is_instance_valid(phare.gardien):
		phare.gardien.subir_degats(999999)
	var memoire = root.get_node("Joueur").histoire
	_verifier(await _attendre(func() -> bool: return memoire.valeur("choix:gardien", "") == "de_dos", 3.0), "la mémoire : choix:gardien = de_dos")
	_verifier(_a_dit("[histoire] phare : le gardien est à terre, frappé contre son mur"), "au journal : frappé contre son mur")
