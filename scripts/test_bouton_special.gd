extends SceneTree
## =============================================================================
## test_bouton_special.gd — Le bouton de l'action du moment, avec les lances des orages
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouton_special.gd
## La lance prise, plantée et lancée avec ce seul bouton (F, ou un clic), sans viser la
## lance ; éteint dos tourné ; refusé bouclier levé ; sa place, au-dessus des barres ; et
## chaque geste au journal.

const Pilote := preload("res://scripts/lieux/orages/pilote_orages.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const LIEU := "res://scenes/essais/cercle_des_orages.tscn"
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _lui: CharacterBody3D
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le bouton de l'action du moment ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.begins_with("[bouton]"):
			_journal.append(ligne))
	_monde = Node3D.new()
	root.add_child(_monde)
	_poser_le_sol()
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	root.get_node("Joueur").personnage.gagner_niveaux(4)
	await _attendre(0.2)
	for partie: String in ["prendre", "dos", "planter", "jeter", "clic", "refus", "place", "zone", "geste", "couronne", "parler", "au_journal"]:
		print("--- ", partie)
		await call("_" + partie)
	Pilote.tout_relacher()
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------------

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


func _poser_le_sol() -> void:
	var fiche := LieuVivant.lire("orages")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(320.0, 2.0, 320.0)
	sol.add_child(forme)
	sol.position = Vector3(fiche["x"], -1.0, fiche["z"])
	_monde.add_child(sol)


func _neuf() -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_lieu):
		_lieu.free()
	var porteur := _heros.get_node_or_null(Porteur.NOM)
	if porteur != null:
		porteur.free()
	root.get_node("Sauvegarde").lieux.clear()
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	var fiche := LieuVivant.lire("orages")
	_heros.global_position = Vector3(fiche["x"], 0.1, fiche["z"] + 30.0)
	_heros.velocity = Vector3.ZERO
	_lieu = load(LIEU).instantiate()
	_monde.add_child(_lieu)
	await _attendre(0.3)
	_lieu.tirage.seed = 1
	_lui = _lieu.gardien


func _engage() -> void:
	await _neuf()
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.MARCHE, 5.0)
	_lui._reste = 1000.0
	_lui.regles["marche_m_s"] = 0.0
	_lui.global_position = _lui.centre


func _bouton() -> Node:
	return BoutonSpecial.de(_heros)


# À [param loin] m de la lance, tourné vers elle (ou dos à elle).
func _devant(lance: Node3D, loin: float, dos := false) -> void:
	var sens := (_heros.global_position - lance.global_position)
	sens.y = 0.0
	sens = sens.normalized() if sens.length() > 0.1 else Vector3.BACK
	_heros.global_position = lance.global_position + sens * loin + Vector3.UP * 0.4
	_heros.velocity = Vector3.ZERO
	var vers := -sens if not dos else sens
	_heros.cap = atan2(vers.x, vers.z)
	await _attendre(0.2)


func _appuyer_sur_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _attendre(0.1)


func _en_main() -> Node3D:
	return Porteur.de(_heros).porte()


# --- Les parties ----------------------------------------------------------------------

# À 2,9 m, plus loin que la zone de la lance : le bouton suffit, sans la viser.
func _prendre() -> void:
	await _neuf()
	var lance: Node3D = _lieu.lances[0]
	await _devant(lance, 2.9)
	_verifier(_bouton().allume() and _bouton().action() == "prendre_lance_orage" and _bouton().texte() == "Prendre la lance",
		"à 2,9 m, en face : « %s » (%s)" % [_bouton().texte(), _bouton().action()])
	_verifier(not lance.zone.a_portee(), "la lance elle-même n'est pas à portée de clic")
	await _appuyer_sur_f()
	_verifier(_en_main() == lance, "F prend la lance par le bouton")


func _dos() -> void:
	await _neuf()
	var lance: Node3D = _lieu.lances[1]
	await _devant(lance, 2.2, true)
	_verifier(not _bouton().allume(), "dos tourné à 2,2 m : éteint (%s)" % _bouton().action())
	await _devant(lance, 6.0)
	_verifier(not _bouton().allume(), "à 6 m en face : éteint")


# Le gardien est de pierre : il ne se bat pas, on plante.
func _planter() -> void:
	await _neuf()
	var lance: Node3D = _lieu.lances[0]
	await _devant(lance, 2.0)
	await _appuyer_sur_f()
	_verifier(_en_main() == lance, "prise")
	# La consigne du porteur (« F : la planter près du gardien ») le dit déjà : le bouton se tait.
	_verifier(not _bouton().allume(), "en main, sans combat : le bouton se tait (« %s »)" % _bouton().texte())
	await _appuyer_sur_f()
	_verifier(_en_main() == null and lance.libre() and _lieu._plantee == lance, "F la plante : la foudre la veut")


# Au dernier tiers du combat, à moins de 16 m de lui : le bouton la lance dans sa fente.
func _jeter() -> void:
	await _engage()
	var lance: Node3D = _lieu.lances[2]
	await _devant(lance, 2.0)
	await _appuyer_sur_f()
	_verifier(_en_main() == lance, "prise en plein combat")
	_verifier(not _bouton().allume(), "sa roche entière : le bouton se tait (« %s »)" % _bouton().texte())
	_lui.personnage.definir_pv(roundi(_lui.pv_max * 0.3))
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 9.0)
	await _attendre(0.2)
	_verifier(_bouton().action() == "lancer_lance_orage" and _bouton().texte() == "Lancer",
		"au dernier tiers, à 9 m de lui : « %s »" % _bouton().texte())
	var arrivee := [null]
	Porteur.de(_heros).pose.connect(func(_o: Node3D, point: Vector3) -> void: arrivee[0] = point, CONNECT_ONE_SHOT)
	await _appuyer_sur_f()
	await _jusqu_a(func() -> bool: return arrivee[0] != null, 3.0)
	var pres: float = INF if arrivee[0] == null else Vector2(arrivee[0].x - _lui.global_position.x, arrivee[0].z - _lui.global_position.z).length()
	await _attendre(0.1)
	_verifier(_en_main() == null and _lieu.fichee == lance, "lancée, elle reste dans sa fente (tombée à %.1f m de lui)" % pres)


# Un vrai clic de souris au milieu du bouton.
func _clic() -> void:
	await _neuf()
	var lance: Node3D = _lieu.lances[3]
	await _devant(lance, 2.5)
	var bouton: Control = _bouton().get_node("Racine/Bouton")
	var milieu := bouton.get_global_rect().get_center()
	for presse: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = presse
		clic.position = milieu
		clic.global_position = milieu
		root.push_input(clic, true)  # en coordonnées de l'écran du jeu, après l'étirement
		await _attendre(0.1)
	_verifier(_en_main() == lance, "un clic sur le bouton prend la lance")
	Porteur.de(_heros).poser()


func _refus() -> void:
	await _neuf()
	var lance: Node3D = _lieu.lances[0]
	await _devant(lance, 2.5)
	_combat.lancer("blocage")
	await _attendre(0.05)
	var leve: bool = _combat.bouclier_leve()
	_bouton().presser("essai")
	var dit: String = _bouton().get_node("Racine/Verbe").text
	_verifier(leve and _en_main() == null and dit == "Bouclier levé", "bouclier levé (%s) : rien en main, il dit « %s »" % [leve, dit])
	_verifier(_journal.any(func(l: String) -> bool: return "refusé (essai) — bouclier levé" in l), "le refus est au journal, avec sa raison")
	await _attendre(1.5)


# Au-dessus de la barre d'objets, des sorts et de l'incantation, en 1280x720 et 1920x1080.
func _place() -> void:
	var hud: CanvasLayer = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud)
	await _neuf()
	await _devant(_lieu.lances[0], 2.5)
	var incantation: Control = _combat._barre_incantation.barre
	for taille: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await _attendre(0.2)
		var rond: Rect2 = _bouton().get_node("Racine/Bouton").get_global_rect()
		var verbe: Rect2 = _bouton().get_node("Racine/Verbe").get_global_rect()
		var lui := rond.merge(verbe)
		var barres := {"objets": hud._barre_objets, "sorts": hud.barre_sorts, "incantation": incantation}
		var dessus := []
		for nom: String in barres:
			if lui.intersects(barres[nom].get_global_rect()):
				dessus.append(nom)
		var ecart: float = rond.get_center().x - hud._barre_objets.get_global_rect().get_center().x
		_verifier(_bouton().allume() and dessus.is_empty() and absf(ecart) < 1.0 and lui.end.y <= incantation.get_global_rect().position.y,
			"%s : %s, centré sur la barre d'objets (%.1f px), ne couvre rien %s" % [taille, lui, ecart, dessus])
	root.size = Vector2i(1280, 720)
	hud.free()


# Une zone à cliquer comme celles du grand siège : rien chez elle ne parle du bouton.
func _zone() -> void:
	await _neuf()
	_lieu.free()
	var poteau := Node3D.new()
	_monde.add_child(poteau)
	poteau.global_position = _heros.global_position + Vector3(0.0, 0.0, 2.5)
	var faits := [0]
	var permis := [true]
	var faire := func() -> bool:
		faits[0] += 1
		return true
	ZoneACliquer.poser(poteau, Vector3(1.0, 2.0, 1.0), 3.0,
		func() -> String: return "remettre un étai" if permis[0] else "", faire)
	_heros.cap = 0.0  # vers +z
	await _attendre(0.2)
	_verifier(_bouton().action() == "remettre_etai" and _bouton().texte() == "Remettre un étai", "une zone du siège : « %s »" % _bouton().texte())
	await _appuyer_sur_f()
	_verifier(faits[0] == 1, "F fait son clic droit, une fois (%d)" % faits[0])
	permis[0] = false
	await _attendre(0.2)
	_verifier(not _bouton().allume(), "plus rien à faire : éteint")
	poteau.free()


# Un geste tenu (la trappe du navire) garde sa touche F : le bouton montre, son clic fait.
func _geste() -> void:
	var trappes := []
	for i in 2:
		var trappe: Area3D = GesteTenu.new("la trappe d'essai", "arracher la trappe", 5.0, 2.5, Vector3(1.4, 0.4, 1.4))
		_monde.add_child(trappe)
		trappe.global_position = _heros.global_position + Vector3(0.0, -0.3, 2.0)
		trappes.append(trappe)
	trappes[1].permis = false
	_heros.cap = 0.0
	await _attendre(0.2)
	_verifier(_bouton().action() == "arracher_trappe" and _bouton().texte() == "Arracher la trappe", "devant la trappe : « %s »" % _bouton().texte())
	await _appuyer_sur_f()
	_verifier(trappes[0].en_cours, "F : elle commence, par sa propre touche")
	_verifier(_journal.any(func(l: String) -> bool: return "par l'objet" in l and "arracher_trappe" in l), "au journal : F laissé à la trappe")
	trappes[0].free()
	trappes[1].permis = true
	await _attendre(0.2)
	_bouton().presser("clic")
	_verifier(trappes[1].en_cours, "un clic sur le bouton la commence aussi")
	trappes[1].free()
	await _attendre(0.1)


# Une couronne : prise, posée ; sur un tombeau qui l'attend, c'est lui qui gagne.
func _couronne() -> void:
	Porteur.de(_heros)  # le tumulus le donne dès qu'on approche
	var maille := MeshInstance3D.new()
	maille.mesh = TorusMesh.new()
	var couronne := ObjetPorte.creer("couronne", maille)
	_monde.add_child(couronne)
	couronne.se_poser(_heros.global_position + Vector3(0.0, -0.4, 2.0), 0.0)
	_heros.cap = 0.0
	await _attendre(0.2)
	_verifier(_bouton().action() == "prendre_couronne", "devant la couronne : « %s »" % _bouton().texte())
	await _appuyer_sur_f()
	_verifier(_en_main() == couronne, "F la prend")
	_verifier(_bouton().action() == "poser_couronne", "en main : « %s »" % _bouton().texte())
	var tombeau := Node3D.new()
	_monde.add_child(tombeau)
	tombeau.global_position = _heros.global_position + Vector3(0.0, 0.0, 2.0)
	ZoneACliquer.poser(tombeau, Vector3(1.5, 1.3, 2.7), 3.4,
		func() -> String: return "poser la couronne" if _en_main() == couronne else "", func() -> bool: return true)
	await _attendre(0.2)
	_verifier(_bouton().action() == "couronne_sur_tombeau", "devant un tombeau : « %s »" % _bouton().texte())
	tombeau.free()
	await _attendre(0.2)
	await _appuyer_sur_f()
	_verifier(_en_main() == null and couronne.libre(), "F la pose")
	couronne.free()


# Quelqu'un qui a une quête : le bouton ouvre le même dialogue que le clic droit.
func _parler() -> void:
	var faux := GDScript.new()
	faux.source_code = "extends Node3D\nvar id_pnj := \"pnj_villageoise\"\nvar quete := \"a_donner\"\nvar ouvert := false\n" \
		+ "func etat_quete() -> String:\n\treturn quete\n" \
		+ "func est_ouvert() -> bool:\n\treturn ouvert\n" \
		+ "func _a_portee(_p) -> bool:\n\treturn true\n" \
		+ "func _ouvrir(_p) -> void:\n\touvert = true\n"
	faux.reload()
	var dialogue: Node3D = faux.new()
	dialogue.name = "Dialogue"
	_monde.add_child(dialogue)
	var pnj: Node3D = faux.new()
	pnj.add_to_group("pnj_amicaux")
	_monde.add_child(pnj)
	pnj.global_position = _heros.global_position + Vector3(0.0, 0.0, 2.2)
	_heros.cap = 0.0
	await _attendre(0.2)
	_verifier(_bouton().action() == "parler_quete" and _bouton().texte() == "Parler à Maëlle", "une quête à donner : « %s »" % _bouton().texte())
	await _appuyer_sur_f()
	_verifier(dialogue.ouvert, "F ouvre le dialogue")
	await _attendre(0.2)
	_verifier(not _bouton().allume(), "dialogue ouvert : éteint")
	dialogue.ouvert = false
	pnj.quete = ""
	await _attendre(0.2)
	_verifier(not _bouton().allume(), "rien à lui dire : éteint")
	pnj.free()
	dialogue.free()


func _au_journal() -> void:
	for quoi: String in ["montré", "utilisé (F)", "utilisé (clic)", "ignoré"]:
		_verifier(_journal.any(func(l: String) -> bool: return quoi in l and "héros en" in l), "au journal : « %s »" % quoi)
	print("  ", "\n  ".join(_journal.slice(0, 8)))
