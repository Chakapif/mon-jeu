extends SceneTree
## =============================================================================
## test_ton_fantome.gd — Le héros mort revient, avec ce qu'il portait
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ton_fantome.gd
## Le registre, les autres cartes, la mort jusqu'au fichier, le défi, le combat
## (parade, dash, gros coup, sorts, contrôles), la récompense et le journal.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Registre := preload("res://scripts/registre_fantomes.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")
const FICHIER := "user://test_fantome.json"
## Avec leur tendance : la relecture d'une partie n'y change rien, caractéristiques allumées ou non.
const PORTE := {"arme": "epee:rare:1:force", "bouclier": "ecu", "casque": "casque:peu_commun:1:force"}

var _echecs := 0
var _auto: Node
var _moi: Node            # l'autoload Joueur
var _corps: CharacterBody3D
var _fantomes: Node3D     # fantomes_de_la_carte.gd
var _debug: Node
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_moi = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_fantome.cfg"
	_nettoyer()
	_ouvrir_le_journal()
	_tester_le_registre()
	_tester_ses_armes()
	await _tester_les_autres_cartes()
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	await _tester_la_mort()
	await _tester_le_defi()
	await _tester_la_parade()
	await _tester_le_gros_coup()
	await _tester_les_sorts()
	await _tester_les_controles()
	await _tester_le_dash()
	await _tester_l_abandon()
	await _tester_un_vrai_combat()
	await _tester_la_recompense()
	await _tester_l_essai_sans_mourir()
	_tester_le_journal()
	_fermer_le_journal()
	_nettoyer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Le registre --------------------------------------------------------------

func _entree(numero: int, niveau: int, arme := "epee") -> Dictionary:
	return {"id": numero, "lieu": [30.0, 0.0, 30.0], "niveau": niveau, "equipement": {"arme": arme}, "sorts": ["dash"],
		"vaincu": false, "annonce": true}


func _tester_le_registre() -> void:
	print("-- Le registre --")
	_regle_du_fantome()
	_moi.relire_donnees()
	_moi.reinitialiser()
	var compte := {"succes": ["a"]}
	_verifier(Registre.retenir(compte, _moi, Vector3.ONE).is_empty() and compte == {"succes": ["a"]},
		"un héros qui ne porte rien ne laisse pas de fantôme")
	_habiller()
	_verifier(Registre.retenir(compte, _moi, Vector3.INF).is_empty(), "sans lieu connu, pas de fantôme")
	var premier := Registre.retenir(compte, _moi, Vector3(12, 0, -40))
	_verifier(premier["equipement"] == PORTE and premier["niveau"] == _moi.personnage.obtenir_niveau()
		and "blocage" in premier["sorts"] and Registre.lieu(premier) == Vector3(12, 0, -40),
		"il garde l'équipement, le niveau, les sorts et le lieu : %s" % [premier])
	_verifier(Registre.objets(premier).size() == 3 and Registre.rarete(premier) == "peu_commun",
		"trois objets à reprendre, qualité moyenne : %s" % Registre.rarete(premier))
	compte[Registre.CLE] = [_entree(1, 9), _entree(2, 4), _entree(3, 12)]
	Registre.retenir(compte, _moi, Vector3.ZERO)
	var ids := Registre.lire(compte).map(func(f: Dictionary) -> int: return f["id"])
	_verifier(ids.size() == 3 and not (4 in ids and 2 in ids), "trois au plus, le plus faible s'efface : restent %s" % [ids])
	compte[Registre.CLE] = [_entree(1, 4), _entree(2, 4, "epee:rare"), _entree(3, 4)]
	_moi.personnage.definir_niveau(4)
	Registre.retenir(compte, _moi, Vector3.ZERO)
	_verifier(Registre.lire(compte).any(func(f: Dictionary) -> bool: return f["id"] == 2),
		"à niveau égal, la moins bonne qualité s'efface")
	compte[Registre.CLE] = ["x", {"id": 1}, {"equipement": {}, "lieu": [1, 2], "niveau": 3}, _entree(7, 5),
		{"equipement": {"arme": "objet_disparu"}, "lieu": [1.0, 2.0, 3.0], "niveau": 900.0, "sorts": 3}]
	var lus := Registre.lire(JSON.parse_string(JSON.stringify(compte)))
	_verifier(lus.size() == 2 and lus[0]["id"] == 7 and lus[1]["niveau"] == Catalogue.niveau_max()
		and Registre.objets(lus[1]).is_empty(), "un fantôme abîmé est sauté, un objet inconnu ignoré")
	for abime in [null, 3, {}, "x"]:
		if not Registre.lire({Registre.CLE: abime}).is_empty():
			_verifier(false, "un registre abîmé se lit vide : %s" % [abime])
	Registre.retirer(compte, 7)
	Registre.retirer(compte, lus[1]["id"])
	_verifier(compte == {"succes": ["a"]}, "le dernier parti, le compte redevient ce qu'il était : %s" % [compte])
	_moi.reinitialiser()


func _habiller(niveau := 6) -> void:
	for emplacement: String in PORTE:
		_moi.inventaire.ajouter(PORTE[emplacement])
		_moi.equiper(emplacement, PORTE[emplacement])
	_moi.personnage.definir_niveau(niveau)
	_moi.personnage.restaurer_tout()


# --- Les autres cartes --------------------------------------------------------

func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("-- Carte « %s » : rien ne change --" % carte)
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		await _pas(40)
		_habiller()
		var record := {"victoire": false, "vague": 3, "tues": 40, "temps_s": 300.0, "foule": 5}
		_auto.compte = {"succes": ["a"], "record_vagues": record.duplicate()}
		# Sur Jeanzantest, chaque partie repart de zéro : seul le record des vagues reste.
		var garde := {"record_vagues": record} if carte == "jeanzantest" else {"succes": ["a"], "record_vagues": record}
		_auto.perdre_la_partie(Vector3.ZERO, Vector3(20, 0, 20))
		_verifier(not Catalogue.systeme_actif(Registre.SYSTEME) and get_nodes_in_group("fantomes_de_la_carte").is_empty()
			and _auto.compte == garde, "système éteint : aucun fantôme retenu ni posé, le compte garde %s" % [_auto.compte.keys()])
		_auto.compte = {}
		_moi.reinitialiser()


# Celles du héros, en vrai ; sans arme, l'épée et le bouclier rond, qu'on ne reprend pas.
func _tester_ses_armes() -> void:
	print("-- Ses armes --")
	var ancien := "res://assets/kaykit/"
	for cle: String in ["epee:rare", "hache", "dague", "arc", "arbalete", "epee_neant"]:
		var fiche := Registre.en_main(_entree(1, 5, cle), "arme")
		var modele := str(fiche.get("modele", ""))
		_verifier(fiche.get("id") == Catalogue.obtenir_objet(cle)["id"] and not modele.begins_with(ancien) and ResourceLoader.exists(modele),
			"%s : la sienne, en vrai (%s)" % [cle, modele.get_file()])
	_verifier(Registre.en_main(_entree(1, 5), "bouclier").is_empty(), "une arme sans bouclier : il n'en a pas non plus")
	var nu := _entree(1, 5, "")
	nu["equipement"]["casque"] = "casque"
	_verifier(Registre.en_main(nu, "arme").get("modele") == "res://assets/armes_heros/epee.glb"
		and Registre.en_main(nu, "bouclier").get("modele") == "res://assets/armes_heros/bouclier_rond.glb",
		"mort sans arme : l'épée et le bouclier rond")
	_verifier(",".join(Registre.objets(nu)) == "casque", "mais seul son casque se reprend : %s" % [Registre.objets(nu)])
	nu["equipement"]["bouclier"] = "ecu"
	_verifier(Registre.en_main(nu, "bouclier").get("id") == "ecu", "mort sans arme avec un écu : il garde son écu")
	for id: String in ["tir_rapide", "lancer_poignards", "blocage"]:
		_verifier(not str(Registre.en_vrai(Catalogue.obtenir_capacite(id)).get("modele", "")).begins_with(ancien), "%s : en vrai aussi" % id)


# --- Mourir -------------------------------------------------------------------

# Juste après la mort, l'écran noir n'est pas encore là : la vieille carte ne compte pas.
func _il_revient() -> bool:
	var retour := current_scene.get_node_or_null("Player/RetourAuSpawn")
	return get_first_node_in_group("ecran_mort") != null or retour == null or retour.en_cours()


func _attendre_la_carte() -> void:
	for i in 1500:
		await physics_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10 \
				and get_first_node_in_group("fantomes_de_la_carte") != null \
				and not _il_revient():
			break
	_fantomes = get_first_node_in_group("fantomes_de_la_carte")
	_corps = current_scene.get_node("Player")
	_corps.collision_mask &= ~Calques.DOME
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	while not _fantomes._navigation.est_prete():
		await physics_frame
	await _pas(5)


func _figures() -> Array:
	return get_nodes_in_group("fantomes")


func _fichier() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return lu if lu is Dictionary else {}


# Rangée sans tendance, dans une ancienne partie : la relecture peut lui en donner une.
func _epees_du_coffre() -> int:
	return _auto.coffre.compter("epee:rare") + _auto.coffre.compter("epee:rare:1:force")


func _tester_la_mort() -> void:
	print("-- Mourir sur la carte d'essai --")
	# Une partie d'avant les fantômes : elle s'ouvre sans perte.
	var ancienne := FileAccess.open(FICHIER, FileAccess.WRITE)
	ancienne.store_string(JSON.stringify({"version": 5, "compte": {"succes": ["premier_boss"], "coffre": [{"cle": "epee:rare", "quantite": 1.0}]}}))
	ancienne.close()
	_regle_du_fantome()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	_verifier(_auto.actif and _auto.compte == {"succes": ["premier_boss"]} and _epees_du_coffre() == 1
		and _figures().is_empty(), "une partie d'avant s'ouvre sans perte et sans fantôme")
	_habiller()
	var lieu := Vector3(63, 1, 35)  # au pied des remparts, loin des squelettes : en (60, 30) la Forteresse a sa tour d'angle
	_corps.global_position = lieu
	await _pas(60)
	var tombe := _corps.global_position
	_moi.personnage.definir_pv(0)
	await _pas(5)
	var ecrits: Array = _fichier().get("compte", {}).get("fantomes", [])
	_verifier(ecrits.size() == 1 and ecrits[0]["equipement"] == PORTE and int(ecrits[0]["niveau"]) == 6,
		"écrit dès la mort, avant même l'écran noir : %s" % [ecrits])
	await _attendre_la_carte()
	_verifier(_moi.personnage.obtenir_niveau() == 1 and _moi.personnage.equipement.obtenir("arme") == ""
		and _auto.compte["succes"] == ["premier_boss"] and _epees_du_coffre() == 1,
		"le héros est neuf, le coffre et le compte sont là")
	_verifier(_figures().size() == 1, "un fantôme sur la carte : %d" % _figures().size())
	var figure: Node3D = _figures()[0]
	_verifier(figure.global_position.distance_to(tombe) < 2.5, "là où le héros est tombé : %s, à %.1f m" % [
		figure.global_position.snappedf(0.1), figure.global_position.distance_to(tombe)])
	_verifier(not figure.is_in_group("ennemis") and figure.find_children("*", "PhysicsBody3D", true, false).is_empty(),
		"il n'est pas un ennemi et ne bloque pas le passage")
	var epees := figure.find_children("Equipement_*", "BoneAttachment3D", true, false).map(func(n: Node) -> String: return n.name)
	_verifier("Equipement_arme" in epees and "Equipement_bouclier" in epees, "on reconnaît son équipement : %s" % [epees])
	var cachees := figure.find_children("Equipement_*", "BoneAttachment3D", true, false).filter(func(n: Node) -> bool:
		return n.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.layers == 0))
	_verifier(cachees.is_empty(), "et on le voit dans ses mains : %d pièce(s) cachée(s)" % cachees.size())
	var mailles := figure.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.layers != 0)
	_verifier(not mailles.is_empty() and mailles.all(func(m: MeshInstance3D) -> bool:
		return m.get_active_material(0) is ShaderMaterial), "tout son corps a la matière du fantôme (%d pièces)" % mailles.size())
	_corps.global_position = figure.global_position + Vector3(0, 0.5, 6)
	await _pas(3)
	var vue: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	_verifier(vue.reperes().any(func(r: Dictionary) -> bool: return r["genre"] == "fantome"), "il est montré sur la carte")
	# Mort au départ : il s'écarte. Dans le vide : il attend au plus près.
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	var pres: Vector3 = _fantomes._place(depart)
	_verifier(Vector2(pres.x - depart.x, pres.z - depart.z).length() > 14.0, "mort au départ, il attend plus loin : %s" % pres.snappedf(0.1))
	var haut: Vector3 = _fantomes._place(Vector3(60, 300, 60))
	_verifier(haut.y < 60.0 and _fantomes._navigation.mene_a(depart, haut), "mort en plein ciel, il attend au sol, là où un chemin mène")


# --- Le combat ----------------------------------------------------------------

func _tester_le_defi() -> void:
	print("-- Le défi --")
	var figure: Node3D = _figures()[0]
	_corps.global_position = figure.global_position + Vector3(0, 0.3, 14)
	await _pas(90)
	_verifier(not figure.a_portee() and _fantomes.combattant == null, "à 14 m, il regarde passer sans attaquer")
	var vers := _corps.global_position - figure.global_position
	_verifier(absf(angle_difference(figure.global_rotation.y, atan2(vers.x, vers.z))) < 0.1, "il suit le héros des yeux")
	_corps.global_position = figure.global_position + Vector3(0, 0.3, 3)
	await _pas(5)
	_verifier(figure.a_portee() and "Clic droit" in figure._invite.text and figure._invite.visible, "à portée : « %s »" % figure._invite.text)
	_verifier(figure.clic_droit(), "un clic droit le défie")
	await _pas(5)
	_soigner()
	var lui := _lui()
	_verifier(lui != null and lui.is_in_group("ennemis") and _figures().is_empty(), "il devient un ennemi, au même endroit")
	_verifier(lui.personnage.obtenir_niveau() == 6 and lui.personnage.obtenir_pv() == lui.pv_max and lui.pv_max > 1000,
		"son niveau 6 et %d points de vie" % lui.pv_max)
	var ids: Array = lui.sorts.map(func(s: Dictionary) -> String: return s["id"])
	_verifier("coup simple" in ids and "coup_puissant" in ids and "boule_de_feu" in ids and lui._sait_parer and lui._sait_dasher,
		"ses sorts sont ceux de sa barre : %s" % [ids])
	_verifier(not _fantomes.defier(1) and _lui() == lui, "un seul combat à la fois")


func _lui() -> CharacterBody3D:
	return _fantomes.combattant


func _soigner() -> void:
	_moi.personnage.definir_niveau(30)  # il encaisse : on regarde les règles, pas qui gagne
	_moi.personnage.restaurer_tout()


# Le combat s'arrête à une seule règle : rien d'autre ne part tout seul.
func _figer(lui: CharacterBody3D, a: float) -> void:
	lui._tout_lacher("test")
	lui._souffle = 1000.0
	lui._recharge_dash = 1000.0
	lui._recharge_parade = 0.0
	lui.vitesse = 0.001
	var cote := Vector3(0, 0, a)
	_corps.global_position = lui.global_position + cote + Vector3.UP * 0.1
	_corps.velocity = Vector3.ZERO
	await _pas(3)
	_soigner()


func _tester_la_parade() -> void:
	print("-- Son bouclier --")
	var lui := _lui()
	await _figer(lui, 2.0)
	var vie: int = lui.personnage.obtenir_pv()
	lui._lever_la_garde()
	await _pas(2)
	_verifier(lui.bouclier_leve() and Explosion.blesser(lui, 500) >= 500 and lui.personnage.obtenir_pv() == vie,
		"bouclier levé : le coup ne passe pas")
	lui.repousser(Vector3.BACK, 5.0)
	_verifier(not lui.repoussable() and lui.bouclier_leve(), "ni un recul")
	await _pas(int(lui.reglages["parade"]["duree_s"] * 60.0) + 3)
	_verifier(not lui.bouclier_leve() and lui._souffle > 0.5, "puis il le baisse et reste à découvert %.1f s" % lui._souffle)
	Explosion.blesser(lui, 500)
	_verifier(lui.personnage.obtenir_pv() < vie, "à découvert, le coup passe")
	lui._lever_la_garde()
	_verifier(not lui.bouclier_leve(), "il ne peut pas le relever aussitôt")
	# Il voit venir : un sort qui se prépare, une flèche, un coup.
	lui.reglages = lui.reglages.duplicate(true)
	lui.reglages["parade"]["chances"] = {"coup": 1.0, "tir": 1.0, "sort": 1.0}
	await _figer(lui, 10.0)
	_corps.get_node("CombatJoueur")._incantation = Catalogue.obtenir_capacite("boule_de_feu").merged({"incantation_s": 1.5}, true)
	_corps.get_node("CombatJoueur")._incante = 0.0
	await _pas(30)
	_verifier(not lui.bouclier_leve() and lui._parade_dans > 0.0, "un sort se prépare : il attend le bon moment")
	_corps.get_node("CombatJoueur")._incantation = {}
	await _pas(60)
	_verifier(lui.bouclier_leve(), "et lève son bouclier juste avant qu'il parte")
	await _figer(lui, 3.0)
	_corps.get_node("CombatJoueur").capacite_lancee.emit({"id": "coup_puissant", "effet": "frappe"})
	await _pas(12)
	_verifier(lui.bouclier_leve(), "il lève son bouclier devant un coup d'arme")
	lui.reglages["parade"]["chances"] = {"coup": 0.0, "tir": 0.0, "sort": 0.0}
	await _figer(lui, 3.0)


func _preparer(lui: CharacterBody3D, id: String) -> Dictionary:
	var sort: Dictionary = lui.sorts.filter(func(s: Dictionary) -> bool: return s["id"] == id)[0]
	lui._commencer(sort, _corps.global_position - lui.global_position)
	return sort


func _perdus(avant: int) -> int:
	return avant - _moi.personnage.obtenir_pv()


func _tester_le_gros_coup() -> void:
	print("-- Son gros coup --")
	var lui := _lui()
	await _figer(lui, 2.2)
	var avant: int = _moi.personnage.obtenir_pv()
	var sort := _preparer(lui, "coup_puissant")
	await _pas(10)
	_verifier(get_node_count_in_group("annonces_fantome") >= 1, "le givre perce devant lui avant le coup")
	await _pas(int(sort["annonce_s"] * 60.0))
	var touche := _perdus(avant)
	_verifier(touche > 0, "resté devant : %d points de vie perdus" % touche)
	await _figer(lui, 2.2)
	avant = _moi.personnage.obtenir_pv()
	_preparer(lui, "coup_puissant")
	await _pas(10)
	_corps.global_position = lui.global_position + Vector3(0, 0.1, -3.0)
	await _pas(int(sort["annonce_s"] * 60.0))
	_verifier(_perdus(avant) == 0, "passé derrière lui : esquivé, la zone ne le suit pas")
	await _figer(lui, 2.2)
	avant = _moi.personnage.obtenir_pv()
	_preparer(lui, "coup_puissant")
	await _pas(20)
	_corps.get_node("CombatJoueur")._blocage = Catalogue.obtenir_capacite("blocage")
	_corps.get_node("CombatJoueur")._bouclier = 2.0
	await _pas(int(sort["annonce_s"] * 60.0))
	_verifier(_perdus(avant) == 0, "bouclier levé : paré")
	_corps.get_node("CombatJoueur")._bouclier = 0.0
	await _figer(lui, 2.0)
	avant = _moi.personnage.obtenir_pv()
	_preparer(lui, "coup simple")
	await _pas(45)
	var simple := _perdus(avant)
	_verifier(simple > 0 and simple < touche, "son coup simple blesse moins : %d" % simple)
	var plein := func(part: float) -> int: return roundi(lui._vie_du_niveau * lui.RegleDegats.avant_armure(part, lui.rarete_de_reference()))
	_verifier(lui._degats_de(sort) == plein.call(sort["part"] * 1.1), "ses dégâts suivent son niveau et son épée rare : %d" % lui._degats_de(sort))
	var la_sienne: Dictionary = lui.arme
	lui.arme = la_sienne.merged({"rarete": "legendaire"}, true)
	_verifier(lui._degats_de(sort) == plein.call(0.25), "même avec une arme légendaire, un coup ne retire pas plus d'un quart de la vie")
	lui.arme = la_sienne
	await _pas(50)
	_verifier(get_node_count_in_group("annonces_fantome") == 0, "le givre est rentré dans le sol")


func _tester_les_sorts() -> void:
	print("-- Ses sorts --")
	var lui := _lui()
	# La barre du héros mort n'avait que la boule de feu : on lui apprend aussi les deux autres.
	var siens: Array = lui.fantome["sorts"]
	lui.fantome["sorts"] = siens + ["foudre", "lancer_poignards"]
	lui.sorts.clear()
	lui._apprendre_ses_sorts()
	lui.fantome["sorts"] = siens
	for id: String in ["boule_de_feu", "foudre", "lancer_poignards"]:
		await _figer(lui, 9.0)
		var avant: int = _moi.personnage.obtenir_pv()
		var sort := _preparer(lui, id)
		await _pas(int(sort["annonce_s"] * 60.0) - 3)
		var pendant := _perdus(avant)
		await _pas(75)
		_verifier(pendant == 0 and _perdus(avant) > 0, "%s : %d points perdus après %.1f s d'annonce" % [id, _perdus(avant), sort["annonce_s"]])
	await _figer(lui, 9.0)
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(6, 6, 0.4)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = lui.global_position + Vector3(0, 1, 5)
	var avant: int = _moi.personnage.obtenir_pv()
	_preparer(lui, "foudre")
	await _pas(130)
	_verifier(_perdus(avant) == 0, "derrière un mur, la foudre n'arrive pas")
	mur.free()


func _tester_les_controles() -> void:
	print("-- L'interrompre --")
	var lui := _lui()
	await _figer(lui, 8.0)
	var avant: int = _moi.personnage.obtenir_pv()
	_preparer(lui, "boule_de_feu")
	await _pas(20)
	Explosion.blesser(lui, 10)
	await _pas(2)
	_verifier(lui.geste == lui.Geste.PREPARE, "un coup ordinaire ne coupe pas son sort")
	lui.Controles.de(lui).interrompre()
	await _pas(120)
	_verifier(lui.geste == lui.Geste.AUCUN and _perdus(avant) == 0 and lui._recharges["boule_de_feu"] > 0.0,
		"un coup qui interrompt l'arrête : le sort est perdu")
	await _figer(lui, 2.2)
	_preparer(lui, "coup_puissant")
	await _pas(15)
	lui.etourdir(1.0)
	await _pas(60)
	_verifier(_perdus(_moi.personnage.obtenir_pv_max()) == 0 and get_node_count_in_group("annonces_fantome") == 0,
		"étourdi, son gros coup s'efface")
	await _pas(60)


func _tester_le_dash() -> void:
	print("-- Son dash --")
	var lui := _lui()
	await _figer(lui, 12.0)
	var ici := lui.global_position
	_verifier(lui._dasher(Vector3(0, 0, 1), "avant"), "il dashe vers le héros")
	await _pas(25)
	var fait := Vector2(lui.global_position.x - ici.x, lui.global_position.z - ici.z).length()
	_verifier(absf(fait - 6.0) < 0.8, "de %.1f m" % fait)
	_verifier(not lui._doit_dasher(_corps.global_position - lui.global_position, 10.0), "puis il doit attendre")
	var au_ciel := lui.global_position
	lui.global_position = Vector3(60, 200, 60)
	_verifier(not lui._dasher(Vector3.RIGHT, "avant"), "jamais là où il n'y a pas de sol")
	lui.global_position = au_ciel


func _tester_l_abandon() -> void:
	print("-- Fuir --")
	var lui := _lui()
	await _figer(lui, 3.0)
	Explosion.blesser(lui, 300)
	var vie: int = lui.pv_max
	_corps.global_position = lui.global_position + Vector3(0, 40, 60)
	_corps.set_physics_process(false)
	await _pas(int(lui.reglages["combat"]["abandon_s"] * 60.0) + 20)
	_corps.set_physics_process(true)
	_verifier(_lui() == null and _figures().size() == 1, "le héros parti, il attend de nouveau à sa place")
	_corps.global_position = _figures()[0].global_position + Vector3(0, 0.3, 3)
	await _pas(5)
	_figures()[0].clic_droit()
	await _pas(3)
	_verifier(_lui() != null and _lui().personnage.obtenir_pv() == vie, "défié encore, il a retrouvé toute sa vie")


# Vingt secondes sans rien toucher : il se bat de lui-même, avec tout ce qu'il a.
func _tester_un_vrai_combat() -> void:
	print("-- Il se bat seul, 25 s, et jusqu'à 75 s s'il n'a pas encore tout montré --")
	var lui := _lui()
	var vus := {}
	var dans_le_vide := false
	for i in 4500:  # il choisit au hasard : une fois sur trois, 25 s ne suffisaient pas
		if i >= 1500 and vus.size() >= 4:
			break
		await physics_frame
		if i % 60 == 0:
			_moi.personnage.restaurer_tout()
		if not lui.action.is_empty():
			vus[lui.action["id"]] = true
		if lui.geste == lui.Geste.DASH:
			vus["dash"] = true
		# Le héros tourne autour, tantôt près, tantôt loin.
		if i % 240 == 0:
			var loin := 3.0 if i % 480 == 0 else 13.0
			var sens := (_corps.global_position - lui.global_position).slide(Vector3.UP).normalized()
			_corps.global_position = _fantomes._accessible(lui.global_position + sens * loin, lui.global_position) + Vector3.UP * 0.2
		dans_le_vide = dans_le_vide or lui.global_position.y < -20.0
	_verifier(vus.size() >= 4, "il varie : %s" % [vus.keys()])
	_verifier(not dans_le_vide and _lui() == lui, "il ne tombe pas et ne lâche pas")


# --- La récompense ------------------------------------------------------------

func _tester_la_recompense() -> void:
	print("-- Le battre --")
	var lui := _lui()
	await _figer(lui, 2.0)
	_moi.personnage.definir_niveau(3)
	Explosion.blesser(lui, 10000000)
	await _pas(3)
	_verifier(not lui.est_vivant() and _moi.personnage.obtenir_niveau() == 5, "vaincu : deux niveaux gagnés")
	var ecrits: Array = _fichier()["compte"]["fantomes"]
	_verifier(ecrits.size() == 1 and ecrits[0]["vaincu"] == true, "écrit tout de suite : fermer le jeu ne fait rien perdre")
	await _pas(240)
	_verifier(not is_instance_valid(lui) and _figures().size() == 1 and _figures()[0].fantome["vaincu"], "son arme reste plantée là")
	var figure: Node3D = _figures()[0]
	_corps.global_position = figure.global_position + Vector3(0, 0.3, 2)
	await _pas(3)
	_verifier("reprendre" in figure._invite.text and figure.clic_droit(), "« %s »" % figure._invite.text)
	await _pas(2)
	var fenetre: CanvasLayer = _fantomes.fenetre
	_verifier(fenetre.est_ouverte() and fenetre.liste.boutons.size() == 3 and fenetre.bouton_prendre.disabled,
		"trois objets au choix, rien de choisi")
	fenetre.bouton_plus_tard.pressed.emit()
	_verifier(not fenetre.est_ouverte() and _auto.compte.has("fantomes"), "« Plus tard » ne fait rien perdre")
	figure.clic_droit()
	await _pas(2)
	var bouton: Button = fenetre.liste.boutons.filter(func(b: Button) -> bool: return b.get_meta("cle") == PORTE["arme"])[0]
	bouton.button_pressed = true
	_verifier(not fenetre.bouton_prendre.disabled and fenetre.liste.choisi() == PORTE["arme"], "l'épée rare est choisie")
	# Sac plein : l'objet attend.
	var remplis := 0
	while _moi.inventaire.ramasser("epee_neant" if remplis % 2 == 0 else "hache_neant") and remplis < 500:
		remplis += 1
	fenetre.bouton_prendre.pressed.emit()
	_verifier(fenetre.est_ouverte() and _auto.compte.has("fantomes") and "plein" in fenetre._message.text, "sac plein : il attend")
	_moi.inventaire.retirer("epee_neant", 1)
	fenetre.bouton_prendre.pressed.emit()
	await _pas(3)
	_verifier(_moi.inventaire.compter(PORTE["arme"]) == 1 and _moi.inventaire.compter("ecu") == 0 and not fenetre.est_ouverte(),
		"l'épée est dans le sac, une seule fois, et rien d'autre")
	_verifier(not _auto.compte.has("fantomes") and not _fichier()["compte"].has("fantomes"), "le fantôme est parti, dans le fichier aussi")
	fenetre.pris.emit(figure.fantome, PORTE["casque"])
	_verifier(_moi.inventaire.compter(PORTE["casque"]) == 0, "impossible de reprendre un second objet")
	await _pas(200)
	_verifier(_figures().is_empty(), "il ne reste rien sur place")


func _tester_l_essai_sans_mourir() -> void:
	print("-- « /fantome » --")
	_moi.inventaire.retirer("hache_neant", _moi.inventaire.compter("hache_neant"))
	var dit: String = load("res://scripts/commandes_terminal.gd").executer("/fantome")
	_verifier("Équipe" in dit and _figures().is_empty(), "sans équipement : « %s »" % dit)
	_moi.equiper("arme", PORTE["arme"])
	dit = load("res://scripts/commandes_terminal.gd").executer("/fantome")
	await _pas(3)
	_verifier("Ton fantôme" in dit and _figures().size() == 1, "« %s »" % dit)
	_verifier(_moi.personnage.equipement.obtenir("arme") == PORTE["arme"], "le héros garde ses affaires")


# --- Le journal ---------------------------------------------------------------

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
	for attendu: String in ["n° 1 retenu : niveau 6", "n° 1 posé en", "n° 1 défié : niveau 6", "n° 1 : lève son bouclier",
			"n° 1 : coup_puissant : touché", "n° 1 : coup_puissant : paré", "n° 1 : coup_puissant : esquivé", "n° 1 : dash avant",
			"n° 1 attend de nouveau : héros parti", "n° 1 vaincu", "sac plein", "n° 1 : objet repris, epee:rare"]:
		_verifier("[fantome] " + attendu in texte or attendu == "sac plein" and attendu in texte, "écrit : « %s »" % attendu)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/ton_fantome.json"))
	_verifier(RegEx.create_from_string(fiche["trace"]).search(texte) != null, "la trace de la fiche d'essai est là")


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)


func _nettoyer() -> void:
	for fichier: String in [FICHIER, FICHIER + ".precedent", FICHIER + ".tmp", _auto.chemin_carnet]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)


# Le fantôme ne se montre que là où la mort fait tout perdre : la carte d'essai n'a plus cette règle, elle est
# allumée ici pour lui, avant que la carte s'ouvre.
func _regle_du_fantome() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("ton_fantome", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
