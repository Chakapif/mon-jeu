extends SceneTree
## =============================================================================
## test_vie_relue.gd — Vie, mana et dégâts des talents, partie quittée puis relue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vie_relue.gd
## Comme en jeu : la carte d'essai s'ouvre, relit sa partie, se quitte et l'écrit. Trois
## héros inventés, un par branche de talents, barres pleines puis entamées. Ce que donnent
## les talents et les objets ne se perd ni ne se compte deux fois : carte rouverte, carte
## rechargée (F1), autre carte entre-temps. La partie est dans un fichier à part.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const PARTIE := "user://test_vie_relue.json"
const HEROS := {
	"guerrier": ["epee:rare:30", "cuirasse:rare:30"],
	"elfe": ["arc:rare:30", "cape_elfe:rare:30"],
	"mage": ["baton:rare:30", "robe_magicien:rare:30"],
}

var _echecs := 0
var _auto: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_vie_relue_manches.cfg"
	_auto._autre_chemin = PARTIE
	_auto._automatique = true
	for branche: String in HEROS:
		for part: float in [1.0, 0.93, 0.4]:
			await _un_heros(branche, part)
	for comment: String in ["experience", "gagner_niveaux", "commande"]:
		await _monter_a_60(comment)
	await _aller(Cartes.ACCUEIL)
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un_heros(branche: String, part: float) -> void:
	print("-- %s, barres à %d %%" % [branche, roundi(part * 100.0)])
	await _aller(Cartes.ACCUEIL)
	_nettoyer()
	await _aller(Cartes.CARTES["essai"]["scene"])
	var p: Personnage = _joueur.personnage
	p.gagner_niveaux(29)
	# Avec leur tendance, comme en jeu et comme après une relecture.
	var sienne := Caracteristiques.de_l_arme(HEROS[branche][0])
	for nue: String in HEROS[branche] + ["anneau_vie:rare:30", "anneau_esprit:epique:30", "collier:legendaire:30"]:
		var cle := Butin.avec_tendance(nue, sienne)
		_joueur.inventaire.ajouter(cle)
		_joueur.equiper(Catalogue.obtenir_objet(cle)["emplacement"], cle)
	# Sa branche d'abord, puis ce qui reste pour tous : Vigueur comprise.
	for rang: String in [branche, "tous"]:
		for talent: Dictionary in _joueur.talents.talents(rang):
			while _joueur.talents.points_restants() > (4 if rang != "tous" else 0) and talent["id"] != "vigueur" \
					and _joueur.talents.mettre(talent["id"]):
				pass
		while rang != "tous" and _joueur.talents.mettre("vigueur"):
			pass
	p.definir_pv(roundi(p.obtenir_pv_max() * part))
	p.definir_mana(roundi(p.obtenir_mana_max() * part))
	var avant := _etat()
	print("     ", avant)
	_verifier(_joueur.talents.rang("vigueur") == 4 and avant["vie_max"] > p.pv_max_sans_equipement() * 1.2, "Vigueur au maximum")
	for fois in 2:
		await _aller(Cartes.ACCUEIL)
		await _aller(Cartes.CARTES["essai"]["scene"])
		_comparer(avant, "quittée puis rouverte, fois %d" % (fois + 1))
	_verifier(_auto.recharger_carte(), "carte rechargée, comme depuis F1")
	await _attendre()
	_comparer(avant, "rechargée")
	await _aller(Cartes.CARTES["jeu"]["scene"])
	await _aller(Cartes.CARTES["essai"]["scene"])
	_comparer(avant, "après un passage sur la carte de jeu")
	if part < 1.0:
		return
	# Le héros, talents retirés puis remis : rien ne s'est ajouté en route.
	_joueur.relire_donnees()
	_comparer(avant, "réglages relus en jeu")


# Monté au niveau 60 pendant la partie, de trois façons, puis relu : la même vie, la même mana,
# les mêmes dégâts, et ce que la classe promet à ce niveau.
func _monter_a_60(comment: String) -> void:
	print("-- monté au niveau 60 en jouant : ", comment)
	await _aller(Cartes.ACCUEIL)
	_nettoyer()
	await _aller(Cartes.CARTES["essai"]["scene"])
	var p: Personnage = _joueur.personnage
	var classe := Catalogue.obtenir_classe(p.obtenir_classe())
	_verifier(p.obtenir_niveau() == 1 and p.pv_max_sans_equipement() == int(classe["points_de_vie"]), "une partie neuve : niveau 1, %d de vie" % p.obtenir_pv_max())
	match comment:
		"experience":
			for i in 5000:
				if p.obtenir_niveau() >= 60:
					break
				p.ajouter_experience(maxi(p.obtenir_experience_requise(), 1))
		"gagner_niveaux":
			p.gagner_niveaux(59)
		"commande":
			print("     ", load("res://scripts/commandes_terminal.gd").executer("/heros niveau=60"))
	p.restaurer_tout()
	var promis: int = int(classe["points_de_vie"]) + 59 * int(classe["gain_pv_par_niveau"])
	var avant := _etat()
	_verifier(p.obtenir_niveau() == 60 and p.pv_max_sans_equipement() == promis, "niveau %d : %d de vie, la classe en promet %d" % [p.obtenir_niveau(), p.pv_max_sans_equipement(), promis])
	for fois in 2:
		await _aller(Cartes.ACCUEIL)
		await _aller(Cartes.CARTES["essai"]["scene"])
		_comparer(avant, "relu, fois %d" % (fois + 1))


# Ce que valent les talents et les objets. La vie et la mana du moment en plus.
func _etat() -> Dictionary:
	var p: Personnage = _joueur.personnage
	var etat := {"vie": p.obtenir_pv(), "vie_max": p.obtenir_pv_max(), "mana": p.obtenir_mana(), "mana_max": p.obtenir_mana_max(),
		"armure": snappedf(p.reduction_armure(), 0.0001), "vitesse": snappedf(_joueur.talents.valeur("vitesse", 1.0), 0.0001),
		"recus": snappedf(_joueur.talents.valeur("degats_recus", 1.0), 0.0001), "points": _joueur.talents.points_mis()}
	for coup: String in ["frappe_auto.degats", "tir_auto.degats"]:
		etat[coup] = snappedf(_joueur.talents.valeur(coup, 100.0), 0.01)
	for id: String in p.sorts.lister_connus() if p.sorts.has_method("lister_connus") else p.sorts.vers_dictionnaire()["connus"]:
		var fiche: Dictionary = _joueur.capacite(id)
		if fiche.has("degats"):
			etat[id] = p.degats_portes(int(fiche["degats"]), p.bonus_de_degats(), p.caracteristique_de(fiche))
	return etat


func _comparer(avant: Dictionary, quand: String) -> void:
	var apres := _etat()
	var ecarts := []
	for quoi: String in avant:
		# La carte vit pendant qu'on la quitte : quelques points de repos en plus, jamais un en moins.
		var repos: int = 60 if quoi == "vie" else (roundi(avant["mana_max"] * 0.1) if quoi == "mana" else 0)
		if not apres.has(quoi) or apres[quoi] < avant[quoi] or apres[quoi] > avant[quoi] + repos:
			ecarts.append("%s : %s devient %s" % [quoi, avant[quoi], apres.get(quoi)])
	_verifier(ecarts.is_empty() and apres.size() == avant.size(), "%s : rien de perdu, rien en double %s" % [quand, ecarts])


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	await _attendre()


func _attendre() -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 5:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame


func _nettoyer() -> void:
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with("test_vie_relue"):
			DirAccess.remove_absolute("user://" + nom)
