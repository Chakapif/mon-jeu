extends SceneTree
## Le bruit d'attaque qui ne s'arrête pas : dans la cour de Garm, une pluie de flèches,
## Garm meurt pendant qu'elle tombe, le héros rentre sur la carte, puis dix secondes
## sans rien faire. Rien ne doit sonner de lui-même, ni là-bas ni au retour. Le portail du
## retour, ouvert des minutes, ne crépite plus que le temps de s'ouvrir (portail_foudre.gd).
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_bruit_apres_garm.gd

const Cartes := preload("res://scripts/cartes.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const COUR := "cour_de_garm"
## Ce qui sonne sans que le héros fasse rien : ses pas et ceux des autres.
const PERMIS := ["pas", "pas_ennemi", "ennemi_pas"]
## Les boucles accrochées au décor, qui ne s'arrêtent jamais.
const DECOR := ["cascade_boucle"]
## Les sons d'une attaque du héros.
const ATTAQUES := ["auto_attaque", "coup_rapide", "coup_simple", "tir_rapide", "arbalete", "pluie_fleches"]

var _echecs := 0
var _lignes: Array[String] = []
var _sons: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK] " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _temps(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> bool:
	for i in roundi(limite * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _lancer() -> void:
	_sons = root.get_node("Sons")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	await _garm_tue_sous_la_pluie()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _garm_tue_sous_la_pluie() -> void:
	print("\n-- Garm tué pendant une pluie de flèches, puis le retour --")
	var joueur := root.get_node("Joueur")
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var combat: Node = heros.get_node("CombatJoueur")
	var ciblage: Node = heros.get_node("Ciblage")
	var automatique: Node = combat.get_node_or_null("CoupAutomatique")
	for quoi: Array in [["torse", "cape_elfe"], ["arme", "arc"]]:
		joueur.inventaire.ajouter(quoi[1])
		joueur.equiper(quoi[0], quoi[1])
	joueur.personnage.restaurer_tout()
	var passage := PassageMonde.de(heros)
	_verifier(passage.partir(heros, COUR), "le héros part chez Garm")
	_verifier(await _jusqu_a(func() -> bool: return passage.nom == COUR and not passage._en_route, 10.0),
		"il arrive dans la cour")
	var cour: Node3D = passage.monde
	var garm: CharacterBody3D = cour.combat.garm
	# Réveillé, sans rien décider de lui-même : seule la pluie compte ici.
	heros.global_position = cour.to_global(Vector3(0.0, 0.2, 9.0))
	heros.velocity = Vector3.ZERO
	heros.cap = PI
	heros.get_node("CameraPivot").rotation.y = 0.0
	garm._courir()
	garm._changer_etat(garm.Etat.ATTAQUE)
	garm._prochain = 1000.0
	garm.regles["action_toutes_les_s"] = 1000.0
	garm.regles["calme"]["max_s"] = [1000.0, 1000.0, 1000.0]
	await _temps(0.3)
	garm.personnage.definir_pv(1)
	ciblage.choisir(garm)
	if automatique != null:
		automatique.engagee = true
	combat.pouvoirs.remplir_la_jauge()
	_verifier(combat.lancer("pluie_fleches"), "la pluie de flèches part")
	await _temps(0.5)
	if garm.est_vivant():
		garm.subir_degats(1000000)  # il meurt pendant qu'elle tombe, quoi qu'aient fait les flèches
	_verifier(not garm.est_vivant(), "Garm meurt sous la pluie")
	_verifier(combat.pouvoirs.ultime_en_cours() == "pluie_fleches", "la pluie tombe encore")

	# Le portail du retour se réveille : il crépite un moment, puis se tait, toujours ouvert.
	var depuis_la_mort := Time.get_ticks_msec()
	var reveil := func() -> bool: return _lignes.any(func(l: String) -> bool: return l.begins_with("[portail] se réveille : "))
	_verifier(await _jusqu_a(reveil, 2.0), "le portail du retour se réveille, au journal")
	# Là-bas, dix secondes sans rien faire, la pluie finie et le crépitement passé.
	await _jusqu_a(func() -> bool: return combat.pouvoirs.ultime_en_cours() == "", 15.0)
	var crepite: float = _sons.reglages.get("crepite_portail_s", 4.0)
	await _temps(maxf(crepite + 1.0 - (Time.get_ticks_msec() - depuis_la_mort) / 1000.0, 0.5))
	var tait := _lignes.filter(func(l: String) -> bool: return l.begins_with("[portail] se tait, toujours ouvert : "))
	_verifier(tait.size() == 1, "après %.0f s, il se tait, au journal %s" % [crepite, tait])
	await _ecouter(10.0, "dans la cour, après sa mort", ciblage, automatique)
	_verifier(passage.portail.visible and not passage.portail.verrouille, "le portail est toujours ouvert")

	# Le retour, puis dix secondes sans rien faire.
	_verifier(passage.revenir(heros), "le héros rentre")
	_verifier(await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0),
		"il est revenu sur la carte")
	await _temps(0.5)
	await _ecouter(10.0, "de retour sur la carte", ciblage, automatique)


# [param duree] secondes sans rien faire : ce qui sonne, et ce qui tourne en boucle.
func _ecouter(duree: float, ou: String, ciblage: Node, automatique: Node) -> void:
	_sons._cette_seconde.clear()
	_lignes.clear()
	var etats := PackedStringArray()
	for i in roundi(duree):
		await _temps(1.0)
		var cible: Node = ciblage.cible_actuelle()
		etats.append("%ds : cible %s, engagée %s, ultime « %s »" % [i + 1,
			"aucune" if cible == null else str(cible.name), automatique != null and automatique.engagee,
			ciblage.get_parent().get_node("CombatJoueur").pouvoirs.ultime_en_cours()])
	var joues := _lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] joués en 1 s :"))
	for ligne: String in joues:
		print("  ", ligne)
	for etat: String in etats:
		print("  ", etat)
	var noms := RegEx.create_from_string("(\\w+) ×(\\d+)")
	var attaques := 0
	var de_trop := PackedStringArray()
	for ligne: String in joues:
		for m: RegExMatch in noms.search_all(ligne):
			if m.get_string(1) in ATTAQUES:
				attaques += int(m.get_string(2))
			if m.get_string(1) not in PERMIS:
				de_trop.append(m.get_string(0))
	print("  sons d'attaque en %d s, %s : %d" % [roundi(duree), ou, attaques])
	_verifier(attaques == 0, "%s : aucun son d'attaque en %d s (%d)" % [ou, roundi(duree), attaques])
	_verifier(de_trop.is_empty(), "%s : rien ne sonne de lui-même %s" % [ou, de_trop])
	var attaches: Array = get_nodes_in_group(_sons.ATTACHES).filter(func(n: Node) -> bool:
		return n.playing and str(n.get_meta("evenement")) not in DECOR)
	_verifier(attaches.is_empty(), "%s : aucune boucle accrochée ne tourne %s" % [ou,
		attaches.map(func(n: Node) -> String: return "%s sur %s" % [n.get_meta("evenement"), n.get_parent().get_path()])])
