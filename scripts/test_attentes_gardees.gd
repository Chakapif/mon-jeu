extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_attentes_gardees.gd — Quitter puis reprendre garde l'attente des sorts
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_attentes_gardees.gd
## La partie est quittée par le menu et rouverte depuis l'accueil, comme en jeu, dans
## un fichier à part. La base vient de test_six_sorts.gd.

const FICHIER := "user://test_attentes.json"
const CLASSES := {
	"chevalier": {"arme": "epee", "torse": "cuirasse", "casque": "casque", "bouclier": "ecu"},
	"elfe": {"arme": "arc", "torse": "cape_elfe", "casque": "couronne_elfe", "bouclier": "anneau_elfique"},
	"magicien": {"arme": "baton", "torse": "robe_magicien", "casque": "chapeau_magicien", "bouclier": "livre_magicien"},
}

var _auto: Node


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_attentes_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	await _ouvrir()
	await _au_niveau(10)
	await _chaque_classe()
	await _touches_allumees()
	await _la_garde_levee()
	await _la_jauge_pleine()
	await _les_vieilles_parties()
	await _mourir_l_efface()
	await _les_autres_cartes()
	_nettoyer()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_attentes"):
			DirAccess.remove_absolute("user://" + fichier)


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			return


# Échap, « Changer de carte », puis la même carte. [param retouche] change le fichier entre-temps.
func _quitter_et_reprendre(retouche := Callable()) -> void:
	await _temps(0.2)
	current_scene.get_node("MenuPause").changer_de_carte()
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
			break
	await _temps(2.0)  # hors du jeu, le temps ne compte pas
	_ennemis = []
	if retouche.is_valid():
		var chemin: String = _auto.chemin_de("jeanzantest")
		var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		retouche.call(lu["partie"]["joueur"])
		var fichier := FileAccess.open(chemin, FileAccess.WRITE)
		fichier.store_string(JSON.stringify(lu))
		fichier.close()
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_pouvoirs = _combat.pouvoirs
	# Les squelettes de la carte resteraient dans nos jambes.
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("donnees") != null and ennemi.donnees.get("famille", "") == "squelette":
			ennemi.free()


func _attentes() -> Dictionary:
	var restes := {}
	for id: String in _combat._recharges:
		if _combat._recharges[id] > 0.0:
			restes[id] = snappedf(_combat._recharges[id], 0.1)
	return restes


# Pas une attente de moins, et pas plus d'une demi-seconde écoulée.
func _memes(avant: Dictionary, apres: Dictionary) -> bool:
	return avant.size() == apres.size() and avant.keys().all(func(id: String) -> bool:
		return apres.has(id) and apres[id] <= avant[id] and apres[id] > avant[id] - 0.5)


func _chaque_classe() -> void:
	print("\n-- Quitter juste après avoir tout lancé --")
	for classe: String in CLASSES:
		_s_equiper(CLASSES[classe])
		await _preparer()
		for case in [1, 2, 3]:
			await _poser(Vector3(0.0, 0.0, 2.5), 9000000)
			_joueur.get_node("Ciblage").choisir(_ennemis[-1])
			_combat.lancer_case(case)
			await _temps(0.9)
		_pouvoirs.quatre_coups.faits = 3
		_combat.lancer_case(4)
		await _temps(4.5 if classe == "chevalier" else 0.5)  # la garde finie, sa recharge court
		_pouvoirs._vider_la_jauge()
		_pouvoirs.jauge = 0.4
		_pouvoirs._instantanee_dans = 6.0 if classe == "magicien" else 0.0
		for ennemi in _ennemis:
			ennemi.free()
		_ennemis = []
		var avant := _attentes()
		await _quitter_et_reprendre()
		var apres := _attentes()
		var boule: float = _pouvoirs._instantanee_dans
		var jauge: float = _pouvoirs.jauge
		var barre := _barre()
		_verifier(avant.size() >= 3 and avant.get(barre[4], 0.0) > 15.0 and _memes(avant, apres), "%s : %s, puis %s" % [classe, avant, apres])
		var faits: int = _pouvoirs.quatre_coups.faits
		_verifier(jauge >= 0.4 and jauge < 0.42 and faits == 3 and absf(boule - (5.8 if classe == "magicien" else 0.0)) < 0.5, "la jauge à %.2f, %d coups sur 4, la boule instantanée dans %.1f s" % [jauge, faits, boule])
		await _temps(0.3)
		var hud: Node = current_scene.get_node("Hud")
		var caches := range(1, 5).filter(func(i: int) -> bool: return apres.has(barre[i])).map(func(i: int) -> bool: return hud.emplacements_sorts[i].voile.visible and not _combat.lancer_case(i))
		_verifier(not caches.is_empty() and not false in caches, "à l'écran elles attendent, et ne partent pas %s" % [caches])
		await _temps(1.0)
		var plus_tard := _attentes()
		_verifier(plus_tard.get(barre[4], 99.0) < apres[barre[4]] - 0.9, "elles reprennent leur cours : %s" % [plus_tard])


func _touches_allumees() -> void:
	print("\n-- Quitter pendant que les touches 2 et 4 sont allumées --")
	_s_equiper(CLASSES["chevalier"])
	await _preparer()
	_combat._recharges["coup_brutal"] = 4.0
	_combat._recharges["lancer_hache"] = 3.0
	_pouvoirs.quatre_coups.faits = 1
	_pouvoirs.quatre_coups.allumer(2.5)
	await _quitter_et_reprendre()
	var quatre: Node = _pouvoirs.quatre_coups
	var reste: float = quatre.temps().x
	_verifier(quatre.allumees() == ["coup_brutal", "lancer_hache"] and quatre.faits == 1 and reste <= 2.5 and reste > 2.0 and _attentes().is_empty(),
		"encore allumées pour %.1f s, prêtes, un point d'avance (%d)" % [reste, quatre.faits])
	var case: Control = current_scene.get_node("Hud").emplacements_sorts[1]
	await _temps(0.1)
	_verifier(case.cercle != null and case.cercle.visible, "et leur cercle est là dès le retour")
	await _temps(reste - 0.05)
	_verifier(quatre.allumees() == [] and _memes({"coup_brutal": 4.0, "lancer_hache": 3.0}, _attentes()), "puis éteintes : l'attente d'avant, pas offerte %s" % [_attentes()])
	await _temps(0.5)
	# Le bouclier a gardé la touche 4 allumée : la 2, déjà lancée, ne se rallume pas.
	await _preparer()
	_pouvoirs.quatre_coups.hasard = func() -> float: return 0.0
	_pouvoirs.quatre_coups.allumer(4.0)
	_combat.lancer("coup_brutal")
	await _temps(1.0)
	await _quitter_et_reprendre()
	quatre = _pouvoirs.quatre_coups
	_verifier(quatre.allumees() == ["lancer_hache"] and quatre.temps().x > 2.0 and _attentes().get("coup_brutal", 0.0) > 4.0,
		"la touche 2 lancée avant de quitter : la 4 seule est allumée %s, la 2 attend %s" % [quatre.allumees(), _attentes()])
	await _temps(0.5)


func _la_garde_levee() -> void:
	print("\n-- Quitter la garde levée --")
	for gauche in ["ecu", "bouclier_rond", ""]:
		_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": gauche})
		await _preparer()
		_combat.lancer_case(4)
		await _temps(0.5)
		var levee: bool = _combat.bouclier_leve()
		await _quitter_et_reprendre()
		var reste: float = _combat.recharge_restante(_barre()[4])
		var voulu := 24.0 if gauche == "bouclier_rond" else 36.0
		_verifier(levee and reste <= voulu and reste > voulu - 0.5 and not _combat.bouclier_leve(), "%s : la garde est finie et la recharge commence, %.1f s" % [gauche if gauche != "" else "parade", reste])
		await _temps(0.5)


func _la_jauge_pleine() -> void:
	print("\n-- Quitter avec le coup ultime prêt, ou lancé --")
	_s_equiper(CLASSES["chevalier"])
	await _preparer()
	_pouvoirs.remplir_la_jauge()
	await _quitter_et_reprendre()
	_verifier(_pouvoirs.jauge == 1.0, "il est toujours prêt")
	await _temps(0.5)
	_verifier(_combat.lancer_case(5), "et il part")
	await _temps(0.5)
	await _quitter_et_reprendre()
	_verifier(_pouvoirs.jauge == 0.0 and _pouvoirs.ultime_en_cours() == "", "lancé puis quitté : la jauge est vide")
	await _temps(0.5)


func _les_vieilles_parties() -> void:
	print("\n-- Une partie d'avant, ou abîmée --")
	_s_equiper(CLASSES["chevalier"])
	await _preparer()
	_combat._recharges["charge"] = 7.0
	_pouvoirs.jauge = 0.5
	var ecrite := [false]
	await _quitter_et_reprendre(func(joueur: Dictionary) -> void:
		ecrite[0] = joueur.has("combat")
		joueur.erase("combat"))
	_verifier(ecrite[0] and _attentes().is_empty() and _pouvoirs.jauge == 0.0 and _donnees.personnage.obtenir_niveau() == 10
		and _donnees.personnage.equipement.obtenir("bouclier") == "ecu", "sans ces nombres : elle s'ouvre, tous les sorts prêts %s" % [_attentes()])
	await _temps(0.5)
	await _quitter_et_reprendre(func(joueur: Dictionary) -> void:
		joueur["combat"] = {"recharges": {"charge": 1e9, "lancer_hache": -4.0, "inconnu": 5.0, "blocage": "x"}, "jauge": 7.0, "boule": -2.0, "coups": 1e9, "allume": 1e9, "allumees": ["coup_brutal", "charge", "inconnu", 3.0]})
	var quatre: Node = _pouvoirs.quatre_coups
	_verifier(quatre.faits == 3 and quatre.temps().x <= 6.0 and quatre.allumees() == ["coup_brutal"], "trois points et six secondes au plus (%d, %.1f s)" % [quatre.faits, quatre.temps().x])
	_verifier(_memes({"charge": 60.0}, _attentes()) and _pouvoirs.jauge == 1.0 and _pouvoirs._instantanee_dans == 0.0, "nombres fous : ramenés à une minute au plus %s" % [_attentes()])
	await _temps(0.5)
	await _quitter_et_reprendre(func(joueur: Dictionary) -> void: joueur["combat"] = {"recharges": {}, "jauge": 0.0, "boule": 0.0, "coups": 2.0})
	_verifier(_pouvoirs.quatre_coups.faits == 2 and _pouvoirs.quatre_coups.allumees() == [], "une partie d'avant les touches allumées : ses points, rien d'allumé")
	await _temps(0.5)
	await _quitter_et_reprendre(func(joueur: Dictionary) -> void: joueur["combat"] = "rien")
	_verifier(_attentes().is_empty() and _pouvoirs.jauge == 0.0 and _donnees.personnage.obtenir_niveau() == 10, "tout à fait abîmé : la partie s'ouvre quand même")
	await _temps(0.5)
	_combat._recharges.clear()
	_pouvoirs._vider_la_jauge()
	_pouvoirs.quatre_coups.remettre_a_zero()
	await _quitter_et_reprendre(func(joueur: Dictionary) -> void: ecrite[0] = joueur.has("combat"))
	_verifier(not ecrite[0], "rien en attente : rien de plus dans le fichier")
	await _temps(0.5)


func _dans_le_fichier() -> bool:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(_auto.chemin_de("jeanzantest")))
	return lu["partie"]["joueur"].has("combat")


# La mort écrit la partie neuve tout de suite, la carte encore ouverte, puis la recharge.
func _mourir_l_efface() -> void:
	print("\n-- Mourir efface tout --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_s_equiper(CLASSES["chevalier"])
	await _preparer()
	_combat._recharges["charge"] = 50.0
	_combat.lancer_case(4)
	await _temps(0.2)
	_combat._baisser_le_bouclier()
	_pouvoirs.jauge = 0.5
	var avant := _attentes()
	_auto.demander_sauvegarde()
	await _temps(0.2)
	var ecrite := _dans_le_fichier()
	var carte := current_scene
	_donnees.personnage.modifier_pv(-999999)
	_verifier(avant.size() >= 3 and ecrite and not _dans_le_fichier(), "%s : écrites avant, plus rien dans la partie neuve" % [avant])
	for i in 1800:
		await process_frame
		if current_scene == null:
			continue
		if current_scene != carte and current_scene.is_node_ready():
			break
		if current_scene == carte:
			var fin = carte.get_node("Vagues")._ecran
			if fin != null and fin.est_ouvert():
				fin._fermer()
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_pouvoirs = _combat.pouvoirs
	_verifier(_attentes().is_empty() and _pouvoirs.jauge == 0.0, "la carte rechargée : tous les sorts prêts, la jauge vide")
	await _quitter_et_reprendre()
	_verifier(_attentes().is_empty() and _pouvoirs.jauge == 0.0, "quitter et reprendre ensuite n'y change rien")
	await _temps(0.5)


func _les_autres_cartes() -> void:
	print("\n-- Les autres cartes --")
	await _aller(Cartes.CARTES["essai"]["scene"])
	await _temps(0.5)
	current_scene.get_node("Player/CombatJoueur")._recharges["dash"] = 5.0
	current_scene.get_node("MenuPause").changer_de_carte()
	await _temps(0.5)
	var lu = JSON.parse_string(FileAccess.get_file_as_string(_auto.chemin_de("essai")))
	_verifier(lu is Dictionary and not lu["partie"]["joueur"].has("combat"), "la carte d'essai n'enregistre rien de plus")
