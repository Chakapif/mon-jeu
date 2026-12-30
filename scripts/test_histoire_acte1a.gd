extends SceneTree
## =============================================================================
## test_histoire_acte1a.gd — Quêtes 1 à 3 : la porte, le mur des noms, le village vide
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_acte1a.gd
## Sur la vraie carte d'essai, en jouant : le héros va où il faut, parle à qui il faut,
## et tout doit être au journal de partie. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Village := preload("res://scripts/histoire/acte1a/village_vide.gd")
const Recit := preload("res://scripts/histoire/recit.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _histoire: Node
var _acte: Node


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
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_verifier(_histoire != null and _acte != null, "l'histoire et l'acte 1 sont sur la carte d'essai")
	if _histoire == null or _acte == null:
		_finir()
		return
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	_verifier(_etape() == "01_trois_tas_d_os/reveil" and _acte.pluie.tombe, "quête 1, au réveil : il pleut (%s)" % _etape())
	_verifier(not _acte.village.tables[0].visible and not _acte.village.plancher.visible, "hors de la quête 3, rien d'elle n'est posé")
	# Sans ses maisons, la quête 3 est « à venir » dans main : le test la joue comme si elles étaient là.
	Recit.quete("03_le_village_vide").erase("a_venir")
	for numero in [1, 2, 3]:
		var essai: Dictionary = Recit.par_numero(numero).get("a_tester", {})
		_verifier(str(essai.get("commande", "")) != "" or essai.get("lieu") is Array, "quête %d : « Y aller » mène sur place (%s)" % [numero, essai])
	await _le_mur()
	await _la_porte()
	await _le_village(true)
	await _le_village(false)
	_le_journal()
	_finir()


func _finir() -> void:
	Horloge.imposee = 0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_mur() -> void:
	print("\n-- Le mur des noms --")
	var mur: Node3D = _acte.mur
	_verifier(mur.noms.size() == _acte.reglages["mur"]["anciens"].size(), "cent ans de noms, aucun des tiens (%d)" % mur.noms.size())
	_verifier(mur.global_position.distance_to(Vector3(81, mur.global_position.y, 9)) < 0.1, "dans la cour, près de Roland")
	Compte.graver(root.get_node("Sauvegarde").compte, "Le Veilleur")
	await _secondes(2.5)
	_verifier("LE VEILLEUR" in mur.textes(), "un héros tombé y est gravé : %s" % [mur.textes().slice(-2)])


func _la_porte() -> void:
	print("\n-- La porte --")
	var d = _histoire.deroulement
	d.tout_jouer = true  # la 3 est « à venir » tant que le village manque : on la joue quand même
	var r: Dictionary = _acte.reglages["vague"]
	var vagues := get_first_node_in_group("vagues")
	var horloge := Horloge.de(_acte)
	var roland: Node3D = _acte.porte.roland()
	var sa_place := roland.global_position
	# Sans l'horloge (un test l'arrête) : la cloche, la nuit, une porte qu'on ferme, puis une
	# vague simple au bout de quelques secondes.
	d.preparer(2)
	_verifier(_etape() == "02_la_porte/route", "quête 2 : la route (%s)" % _etape())
	r["roland_vitesse"] = 8.0  # le test ne marche pas au pas de Roland
	_aller(Vector3(68, 0, -2))
	await _secondes(1.5)
	_verifier(_etape() == "02_la_porte/portes" and _vu("[histoire] la porte : la nuit tombe, la cloche sonne")
		and _vu("[château] la cloche sonne"), "à la porte : la cloche, « Ferme les portes » (%s)" % _etape())
	await _secondes(1.0)
	_verifier(_acte.nuit.tombee and not _acte.pluie.tombe, "la nuit tombe, la pluie a cessé")
	var chateau := get_first_node_in_group("chateau_cassable")
	var ouvertes: Array = chateau.portes.values().filter(func(p: Node) -> bool: return p.ouverte) if chateau != null else []
	ouvertes.sort_custom(func(a: Node3D, b: Node3D) -> bool:  # la plus loin : personne sur son seuil
		return a.global_position.distance_to(_heros.global_position) > b.global_position.distance_to(_heros.global_position))
	_verifier(not ouvertes.is_empty() and ouvertes[0].basculer(), "le héros ferme une porte (%d ouvertes)" % ouvertes.size())
	await _secondes(1.0)
	_verifier(_etape() == "02_la_porte/vague", "une porte fermée : la vague (%s)" % _etape())
	await _secondes(float(r["secours_s"]) + 1.5)
	_verifier(_vu("[histoire] la porte : la vague attend : ") and _vu("une vague simple est lancée")
		and vagues != null and vagues.en_cours(), "l'horloge refuse : une vague simple part")
	root.get_node("Debug").noter("vagues", "vague 1 finie en 40 s : 6 ennemis")
	await _secondes(1.0)
	_verifier(_etape() == "02_la_porte/mur" and not vagues.en_cours() and _vu("la série de vagues s'arrête"),
		"tenue : la série s'arrête (%s)" % _etape())
	await _secondes(8.0)
	_verifier(not _acte.nuit.tombee and _vu("[histoire] nuit : le jour se lève"), "le jour se lève")
	_verifier(_vu("[histoire] la porte : l'aube, Roland vient vers le héros") and roland.global_position.distance_to(_heros.global_position) < 4.0,
		"Roland vient vers le héros (à %.1f m)" % roland.global_position.distance_to(_heros.global_position))
	var dite: String = _histoire.replique("pnj_maitre_d_armes")
	_verifier("Je grave ton nom" in dite, "Roland : « %s »" % dite)
	await _secondes(2.5)
	var nom: String = root.get_node("Joueur").personnage.obtenir_nom().to_upper()
	_verifier(nom in _acte.mur.textes(), "le nom du héros est sur le mur (%s)" % nom)
	_verifier(_vu("[histoire] mur des noms : ") and _vu(" gravé maintenant"), "au journal : le mur, le nom gravé")
	_verifier(_etape() == "03_le_village_vide/isaure", "la quête 3 commence (%s)" % _etape())
	await _secondes(12.0)
	_verifier(_vu("[histoire] la porte : Roland retourne à sa place") and roland.global_position.distance_to(sa_place) < 0.5,
		"Roland retourne à sa place")
	# Avec l'horloge du monde, comme en jeu : la cloche, sa vague s'annonce ; sans porte fermée,
	# elle arrive au bout de « minute_s », pour la porte, et frappe. On mesure.
	d.preparer(2)
	_aller(Vector3(0, 0, 0))
	await _secondes(1.0)
	Horloge.imposee = 1  # un test l'arrête, d'ordinaire
	var deja := _lignes.size()
	_aller(Vector3(68, 0, -2))
	var annonce := -1.0
	var arrivee := -1.0
	var coup := -1.0
	var t := 0.0
	while t < 120.0 and coup < 0.0:
		await physics_frame
		t += 1.0 / 60.0
		if annonce < 0.0 and _vu("[histoire] la porte : la nuit tombe, la cloche sonne", deja):
			annonce = t
		if arrivee < 0.0 and _vu("dit : roland : Ils viennent par ", deja):  # l'annonce du côté
			arrivee = t
		if coup < 0.0 and _vu("[vagues] coup 1 au château", deja):
			coup = t
	var venus := _nombre_venus()
	print("        mesuré : cloche à %.1f s, « Ils viennent par … » à %.1f s, premier coup à la porte à %.1f s, %d ennemis" % [annonce, arrivee, coup, venus])
	_verifier(_vu("la vague est appelée, elle s'annonce, %d ennemis, par " % int(r["ennemis"])) and venus >= 10 and venus <= 12,
		"dix à douze ennemis (%d)" % venus)
	_verifier(_vu("dit : roland : Ils viennent par ", deja), "Roland dit d'où ils viennent")
	_verifier(annonce >= 0.0 and coup >= 0.0 and arrivee >= 0.0 and coup - arrivee <= 30.0, "trente secondes au plus de l'annonce au premier coup (%.1f s)" % (coup - arrivee))
	_verifier(_etape() == "02_la_porte/vague", "la porte est frappée, l'étape tient (%s)" % _etape())
	for ennemi in vagues.ennemis_vivants():
		if is_instance_valid(ennemi):
			ennemi.subir_degats(10000000)
	await _secondes(4.0)
	Horloge.imposee = 0
	_verifier(_etape() == "02_la_porte/mur" and _lignes.slice(deja).any(func(l: String) -> bool: return l.begins_with("[vagues] vague ") and " finie " in l),
		"repoussée : Roland (%s)" % _etape())
	_histoire.replique("pnj_maitre_d_armes")
	_verifier(_etape() == "03_le_village_vide/isaure", "la quête 3 commence (%s)" % _etape())


func _nombre_venus() -> int:
	var lecteur := RegEx.create_from_string("\\[vagues\\] vague \\d+ venue seule : (\\d+) ennemis")
	for ligne in _lignes:
		var trouve := lecteur.search(ligne)
		if trouve != null:
			return int(trouve.get_string(1))
	return 0


func _le_village(emmene: bool) -> void:
	print("\n-- Le village vide, l'enfant %s --" % ("emmené" if emmene else "laissé"))
	var d = _histoire.deroulement
	var village: Village = _acte.village
	if not emmene:
		d.preparer(3)
	village.reglages["enfant"]["vitesse"] = 40.0  # le test ne marche pas au pas d'un enfant
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier("Ma sœur" in dite and _etape() == "03_le_village_vide/route", "Isaure : « %s »" % dite)
	_aller(village.to_global(Vector3(2.2, 0, 22)))  # l'entrée du village, loin des tables
	await _secondes(1.2)
	_verifier(_etape() == "03_le_village_vide/tables" and village.tables[0].visible and village.plancher.visible, "au village, les tables et la trappe sont là (%s)" % _etape())
	_aller(village.tables[0].global_position + village.tables[0].global_basis.z * 1.5)
	await _secondes(0.6)
	_verifier(_etape() == "03_le_village_vide/portes", "les tables mises (%s)" % _etape())
	_aller(village.portes[0].global_position + village.portes[0].global_basis.z * 1.5)
	await _secondes(0.6)
	_verifier(_etape() == "03_le_village_vide/plancher", "les portes griffées (%s)" % _etape())
	_verifier(not village.enfant.visible, "l'enfant est caché")
	_aller(village.trappe.global_position + village.plancher.global_basis.z * 1.2)
	await _secondes(0.6)
	_verifier(village.enfant.visible and village.etat == Village.Etat.SORT, "la trappe : l'enfant est là")
	await _secondes(3.0)
	_verifier(village.etat == Village.Etat.SUIT, "il suit le héros")
	var isaure := Vector3(77, 0, -15.2)
	if emmene:
		var depart: Vector3 = _heros.global_position
		for i in 40:
			_aller(depart.lerp(isaure + Vector3(4, 0, 4), (i + 1) / 40.0))
			await _secondes(0.3)
		var venus := _acte.get_children().filter(func(n: Node) -> bool: return n.get_meta("origine", "") == "village vide")
		_verifier(venus.size() == 3, "en chemin, ils sortent des maisons (%d)" % venus.size())
		for ennemi in venus:
			ennemi.queue_free()
		await _secondes(1.0)
		_verifier(_etape() == "03_le_village_vide/retour" and _memoire().valeur("choix:enfant") == "emmene" and _memoire().sait("sauve:enfant"),
			"l'enfant ramené à Isaure : emmené (%s, %s)" % [_etape(), _memoire().valeur("choix:enfant")])
		await _secondes(3.5)
		_verifier(village.etat == Village.Etat.ASSIS and village.enfant.global_position.distance_to(Vector3(79.4, village.enfant.global_position.y, -13.2)) < 0.5,
			"il reste à la forge")
	else:
		_aller(isaure + Vector3(4, 0, 4))
		await _secondes(1.0)
		_verifier(_etape() == "03_le_village_vide/retour" and _memoire().valeur("choix:enfant") == "laisse" and _memoire().sait("perdu:enfant"),
			"revenu seul : laissé (%s, %s)" % [_etape(), _memoire().valeur("choix:enfant")])
		_verifier(not village.enfant.visible, "il est retourné sous le plancher")
	dite = _histoire.replique("pnj_marchande_armes")
	_verifier(("Ce n'est pas le sien" in dite) == emmene and ("Personne d'autre" in dite) != emmene, "Isaure : « %s »" % dite.replace("\n", " / "))
	_verifier(_memoire().sait("fait:03_le_village_vide"), "la quête 3 est finie")


func _le_journal() -> void:
	print("\n-- Au journal --")
	for attendue: String in ["[histoire] quête 2 commencée", "[histoire] quête 2 finie", "[histoire] quête 3 finie",
			"[histoire] village vide : les tables", "[histoire] village vide : les portes",
			"[histoire] village vide : la trappe", "[histoire] village vide : l'enfant sort",
			"[histoire] village vide : enfant emmené", "[histoire] village vide : enfant laissé",
			"[histoire] village vide : ils sortent des maisons, 3", "[histoire] choix enfant : emmene",
			"[histoire] choix enfant : laisse", "[histoire] dit :  : Un enfant. Vivant.",
			"[histoire] dit : roland : Je grave ton nom", "[histoire] village vide : ", "[histoire] place : l'enfant",
			"[histoire] pluie : elle tombe", "[histoire] pluie : elle cesse",
			"[histoire] nuit : elle tombe sur la forteresse", "[porte] refermée : ", "[histoire] dit : roland : Ferme les portes."]:
		_verifier(_vu(attendue), "au journal : %s" % attendue)


# --- Outils -------------------------------------------------------------------------

func _etape() -> String:
	var d = _histoire.deroulement
	return "%s/%s" % [d.quete_en_cours().get("id", "aucune"), d.etape_en_cours().get("id", "aucune")]


func _memoire():
	return root.get_node("Joueur").histoire


func _vu(debut: String, depuis := 0) -> bool:
	return _lignes.slice(depuis).any(func(l: String) -> bool: return debut in l)


func _aller(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
