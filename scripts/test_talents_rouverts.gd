extends SceneTree
## =============================================================================
## test_talents_rouverts.gd — Un talent compte pareil avant et après la partie rouverte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_talents_rouverts.gd
## Sans scène : l'autoload Joueur, la carte d'essai. Le héros place ses talents (un à un,
## tant qu'il a des points), reçoit un bisou ou non ; sa vie et sa mana maximales, et chaque
## nombre que changent les talents, doivent être les mêmes une fois la partie écrite et relue.

var _nb := 0
var _echecs := 0
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	for reglages: String in ["essai", "", "essai+mondes/grand_siege", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		print("\n== Carte : %s (styles %s, talents %s) ==" % [reglages if reglages != "" else "de jeu",
			"allumés" if Catalogue.systeme_actif("styles") else "éteints", "allumés" if Catalogue.systeme_actif("arbre_talents") else "éteints"])
		for niveau: int in [8, 40]:
			for bisous: int in [0, 1]:
				_essayer(niveau, bisous)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Ce qui se voit : les maximums, et chaque nombre que les talents changent.
func _releve() -> Dictionary:
	var p = _joueur.personnage
	var vu := {"vie_max": p.obtenir_pv_max(), "mana_max": p.obtenir_mana_max()}
	for nom: String in ["vie_max", "mana_max", "vitesse", "degats_recus", "frappe_auto.degats", "tir_auto.degats",
			"tir_auto.portee", "tir_auto.intervalle"]:
		vu["talent " + nom] = snappedf(_joueur.talents.valeur(nom, 1.0), 0.0001)
	return vu


func _essayer(niveau: int, bisous: int) -> void:
	print("\n-- Niveau %d, %d bisou(s) --" % [niveau, bisous])
	_joueur.reinitialiser()
	_joueur.personnage.gagner_niveaux(niveau - _joueur.personnage.obtenir_niveau())
	for i in bisous:
		_joueur.recevoir_un_bisou()
	_joueur.actualiser_le_style()
	var avant_talents := _releve()
	var pris: Array[String] = []
	for tour in 3:
		for t: Dictionary in _joueur.talents.talents():
			var id := str(t["id"])
			if _joueur.talents.rang(id) == 0 and _joueur.talents.refus(id) == "" and _joueur.talents.mettre(id):
				pris.append(id)
	_joueur.actualiser_le_style()
	var place := _releve()
	print("        talents pris : %s" % [pris])
	print("        sans talents : %s" % [avant_talents])
	print("        placés       : %s" % [place])
	var relue: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(relue)
	_joueur.actualiser_le_style()
	var rouverte := _releve()
	print("        rouverte     : %s" % [rouverte])
	for cle: String in place:
		_verifier(place[cle] == rouverte[cle], "%s : %s placé, %s rouvert" % [cle, place[cle], rouverte[cle]])
	# Rouverte une deuxième fois : rien ne s'ajoute encore.
	relue = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(relue)
	_joueur.actualiser_le_style()
	_verifier(_releve() == rouverte, "rouverte deux fois : la même")
	# Retirer chaque point : on revient à la vie sans talents.
	_joueur.talents.vider()
	_joueur.actualiser_le_style()
	var vide := _releve()
	_verifier(vide["vie_max"] == avant_talents["vie_max"] and vide["mana_max"] == avant_talents["mana_max"],
		"points retirés : vie %d et mana %d, comme sans talents (%d, %d)" % [vide["vie_max"], vide["mana_max"],
		avant_talents["vie_max"], avant_talents["mana_max"]])
