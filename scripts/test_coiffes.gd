extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_coiffes.gd — Le critique du chapeau de magicien et de la couronne d'elfe
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coiffes.gd
## La règle avec chaque tenue et chaque couleur, le critique de chaque sort pour de
## vrai, la flèche dorée, ce qu'on voit et ce qu'on lit. La base (la carte, les
## squelettes) vient de test_pouvoirs.gd.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const ChiffresDegats := preload("res://scripts/chiffres_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const POUR_CENT := {"commun": 5, "peu_commun": 6, "rare": 8, "epique": 11, "legendaire": 15}
## Coiffe : [sa tenue, ce qu'elle augmente avec].
const COIFFES := {"chapeau_magicien": ["robe_magicien", "degats_magie"], "couronne_elfe": ["cape_elfe", "degats_arc"]}
const TENUES := ["", "cuirasse", "cape_elfe", "robe_magicien"]
## Tenue, arme, sorts qui blessent (le bond et le tourbillon ne font que déplacer).
const COUPS := [
	["cuirasse", "epee", ["coup_simple", "coup_brutal", "charge", "lancer_hache"]],
	["cape_elfe", "arc", ["tir_puissant", "tir_multiple", "coup_dague", "pluie_fleches"]],
	["cape_elfe", "arbalete", ["tir_rapide"]],
	["robe_magicien", "baton", ["boule_de_feu", "baiser_dragon", "pluie_meteores"]]]

var _portes := []  # [cible, sort, voulu, pris, critique]


func _lancer() -> void:
	await _ouvrir()
	_donnees.coup_donne.connect(func(cible: Node3D, sort: String, voulu: int, pris: int, _evite: String, critique: bool) -> void:
		_portes.append([cible, sort, voulu, pris, critique]))
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(10)
	await _la_regle()
	await _les_textes()
	await _chaque_sort()
	await _le_coup_automatique()
	await _une_chance_par_ennemi()
	await _la_fleche_doree()
	await _a_l_ecran()
	await _une_partie_relue()
	await _les_autres_cartes()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _mettre(emplacement: String, cle: String) -> void:
	if cle == "":
		_donnees.desequiper(emplacement)
	else:
		if not _donnees.inventaire.possede(cle):
			_donnees.inventaire.ajouter(cle)
		_donnees.equiper(emplacement, cle)
	await process_frame


func _la_regle() -> void:
	print("\n-- Du critique avec toute tenue, les dégâts avec la sienne --")
	_verifier(not Catalogue.systeme_actif("caracteristiques"), "les six caractéristiques restent éteintes")
	var fautes := []
	for coiffe: String in COIFFES:
		for rarete: String in POUR_CENT:
			await _mettre("casque", Butin.cle(coiffe, rarete))
			for tenue in TENUES:
				await _mettre("torse", tenue)
				var part: float = POUR_CENT[rarete] / 100.0
				for famille in ["degats_magie", "degats_arc", "degats_melee"]:
					var voulu: float = 1.0 + part if tenue == COIFFES[coiffe][0] and famille == COIFFES[coiffe][1] else 1.0
					if not is_equal_approx(Styles.valeur(_donnees, famille, 1.0), voulu):
						fautes.append("%s %s, %s : %s = %.3f" % [coiffe, rarete, tenue, famille, Styles.valeur(_donnees, famille, 1.0)])
				if not is_equal_approx(_donnees.personnage.chance_de_critique(), part):
					fautes.append("%s %s, %s : critique %.3f" % [coiffe, rarete, tenue, _donnees.personnage.chance_de_critique()])
	_verifier(fautes.is_empty(), "2 coiffes, 5 couleurs, 4 tenues %s" % [fautes.slice(0, 4)])
	var sans := []
	for coiffe in ["casque:legendaire", ""]:
		await _mettre("casque", coiffe)
		sans.append(_donnees.personnage.chance_de_critique())
	_verifier(sans == [0.0, 0.0], "un casque, ou rien sur la tête : aucun critique %s" % [sans])


func _les_textes() -> void:
	print("\n-- Ce que dit l'info-bulle --")
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var lus := {}
	for cas in [["chapeau_magicien:rare", "robe_magicien"], ["chapeau_magicien:rare", "cuirasse"], ["chapeau_magicien", ""],
			["couronne_elfe:legendaire", "cape_elfe"], ["couronne_elfe:legendaire", "robe_magicien"]]:
		await _mettre("torse", cas[1])
		lus["%s, %s" % cas] = fournisseur._effets(Catalogue.obtenir_objet(cas[0]))[0]
	var critique := "+%d %% de critique : %d %% de chance de faire le double de dégâts."
	_verifier(lus == {
		"chapeau_magicien:rare, robe_magicien": critique % [8, 8] + " Ta robe de magicien ajoute +8 % de dégâts magiques.",
		"chapeau_magicien:rare, cuirasse": critique % [8, 8] + " Avec une robe de magicien, tu aurais aussi +8 % de dégâts magiques.",
		"chapeau_magicien, ": critique % [5, 5] + " Avec une robe de magicien, tu aurais aussi +5 % de dégâts magiques.",
		"couronne_elfe:legendaire, cape_elfe": critique % [15, 15] + " Ta cape d'elfe ajoute +15 % de dégâts à l'arc.",
		"couronne_elfe:legendaire, robe_magicien": critique % [15, 15] + " Avec une cape d'elfe, tu aurais aussi +15 % de dégâts à l'arc.",
	}, "elle suit la tenue portée %s" % ["\n    ".join(lus.values())])


# Lance [param sort] sur deux solides, avec cette chance. Rend ses coups.
func _coups_de(sort: String, chance: float) -> Array:
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 2.2), 900000)
	await _poser(Vector3(0.6, 0.0, 8.5), 900000)
	_combat._charges = 4
	_pouvoirs._fleches = 0
	_pouvoirs.remplir_la_jauge()
	_donnees.personnage.definir_critique(chance)
	_portes.clear()
	if not _combat.lancer_case(_donnees.personnage.sorts.obtenir_barre().find(sort)):
		return []
	await _temps(4.0)
	_combat.interrompre()
	_pouvoirs.ultimes.arreter()
	await _temps(0.3)
	return _portes.filter(func(c: Array) -> bool: return c[1] == sort)


func _chaque_sort() -> void:
	print("\n-- Chaque sort peut être critique, et fait alors le double --")
	await _mettre("casque", "")
	for cas in COUPS:
		await _style(cas[0], cas[1])
		for sort: String in cas[2]:
			var sans := await _coups_de(sort, 0.0)
			var avec := await _coups_de(sort, 1.0)
			var forces := {}
			for coup in sans:
				forces[coup[2] * 2] = true
			_verifier(not sans.is_empty() and not avec.is_empty() and not sans.any(func(c: Array) -> bool: return c[4])
				and avec.all(func(c: Array) -> bool: return c[4] and c[3] == c[2] and forces.has(c[2])),
				"%s : %d coups, %s ; critiques : %d, %s" % [sort, sans.size(), forces.keys().map(func(f: int) -> int: return f / 2), avec.size(), avec.slice(0, 2).map(func(c: Array) -> int: return c[2])])


func _le_coup_automatique() -> void:
	print("\n-- L'arc qui tire tout seul --")
	await _style("cape_elfe", "arc")
	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, 8.0), 900000)
	_joueur.get_node("Ciblage").choisir(cible)
	_pouvoirs._fleches = 0
	_donnees.personnage.definir_critique(1.0)
	_portes.clear()
	await _temps(3.0)
	_verifier(not _portes.is_empty() and _portes.all(func(c: Array) -> bool: return c[4]), "ses flèches aussi (%d) %s" % [_portes.size(), _portes.slice(0, 2).map(func(c: Array) -> Array: return c.slice(1))])


func _une_chance_par_ennemi() -> void:
	print("\n-- Une chance par ennemi touché --")
	await _style("cuirasse", "epee")
	await _preparer()
	for i in 8:
		await _poser(Vector3(-1.4 + 0.4 * i, 0.0, 1.8), 900000)
	_donnees.personnage.definir_critique(0.5)
	seed(11)
	var melanges := 0
	var touches := 0
	for i in 12:
		for rang in 8:  # le coup d'avant les a repoussés
			_ennemis[rang].deplacer_poste(_joueur.global_position + Vector3(-1.4 + 0.4 * rang, 0.0, 1.8))
		await physics_frame
		_combat._recharges.clear()
		_combat.interrompre()
		_portes.clear()
		_combat.lancer("coup_simple")
		await _temps(0.7)
		var critiques := _portes.filter(func(c: Array) -> bool: return c[4]).size()
		melanges += int(critiques > 0 and critiques < _portes.size())
		touches += _portes.size()
	_verifier(melanges >= 8 and touches > 60, "dans un même coup d'épée, certains le prennent et d'autres non (%d coups sur 12, %d touchés)" % [melanges, touches])

	await _mettre("casque", "chapeau_magicien:legendaire")
	_donnees.actualiser_le_style()
	var cible: Node3D = _ennemis[0]
	_portes.clear()
	for i in 6000:
		CoupDonne.porter(cible, 1)
	var part: float = _portes.filter(func(c: Array) -> bool: return c[4]).size() / 6000.0
	_verifier(absf(part - 0.15) < 0.02, "chapeau orange, cuirasse et épée : 15 %% des coups (%.1f %%)" % (part * 100.0))
	await _mettre("casque", "")
	_portes.clear()
	for i in 500:
		CoupDonne.porter(cible, 1)
	_verifier(not _portes.any(func(c: Array) -> bool: return c[4]), "le chapeau ôté, plus un seul")


func _la_fleche_doree() -> void:
	print("\n-- La flèche dorée garde son double, jamais le quadruple --")
	await _style("cape_elfe", "arc")
	var forces := {}
	for chance in [0.0, 1.0]:
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 6.0), 9000000)
		_donnees.personnage.definir_critique(chance)
		var toutes_les := int(Styles.reglages()["fleche_doree"]["toutes_les"])
		for rang in [0, toutes_les - 1]:
			_pouvoirs._fleches = rang
			_combat._recharges.clear()
			_combat.interrompre()
			_donnees.personnage.restaurer_tout()
			_portes.clear()
			_combat.lancer("tir_puissant")
			await _temps(1.2)
			var siens := _portes.filter(func(c: Array) -> bool: return c[1] == "tir_puissant")
			forces["%s, %s" % ["dorée" if rang > 0 else "ordinaire", "critique" if chance > 0.0 else "sans"]] = [] if siens.is_empty() else [siens[0][2], siens[0][4]]
	var base: int = (forces["ordinaire, sans"] + [0])[0]
	_verifier(base > 0 and forces["ordinaire, critique"] == [base * 2, true] and forces["dorée, critique"] == forces["dorée, sans"]
		and absi(forces["dorée, sans"][0] - base * 2) <= 1 and not forces["dorée, critique"][1], "%s" % [forces])


func _a_l_ecran() -> void:
	print("\n-- On voit le critique, et lui seul --")
	var chiffres: Node = current_scene.get_node_or_null("ChiffresDegats")
	_verifier(chiffres != null, "le chiffre de la carte d'essai est là")
	if chiffres == null:
		return
	await _style("cuirasse", "epee")
	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, 2.0), 900000)
	await _temps(2.0)
	_donnees.personnage.definir_critique(0.0)
	CoupDonne.porter(cible, 100)
	var ordinaires: int = chiffres._actifs.size()
	_donnees.personnage.definir_critique(1.0)
	CoupDonne.porter(cible, 100)
	await process_frame
	var vus: Array = chiffres._actifs.map(func(c: RefCounted) -> Array: return [c.texte, c.critique, c.couleur.to_html(false)])
	_verifier(ordinaires == 0 and vus == [["200!", true, "ffe98a"]], "un coup ordinaire n'écrit rien (%d), un critique écrit %s" % [ordinaires, vus])
	await _temps(3.0)
	_verifier(chiffres._actifs.is_empty(), "puis il s'efface")


func _une_partie_relue() -> void:
	print("\n-- Partie relue, coiffe changée --")
	await _mettre("torse", "cuirasse")
	await _mettre("casque", "chapeau_magicien:epique")
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	await _mettre("casque", "")
	_donnees.charger_dictionnaire(partie)
	await process_frame
	_verifier(is_equal_approx(_donnees.personnage.chance_de_critique(), 0.11), "le chapeau violet relu donne ses 11 %% (%.2f)" % _donnees.personnage.chance_de_critique())


func _les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes --")
	for carte in ["essai", "jeu"]:
		var scene: String = Cartes.CARTES[carte]["scene"]
		change_scene_to_file(scene)
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == scene:
				break
		await _temps(0.5)
		var heros = _donnees.personnage
		var sienne: float = heros.caracteristique(Caracteristiques.CRITIQUE) if Caracteristiques.actif() else 0.0
		_verifier(not Styles.actif() and heros.chance_de_critique() == sienne, "%s : sa propre chance de critique, sans la coiffe (%.3f)" % [carte, sienne])
		var chiffres: Node = current_scene.get_node_or_null("ChiffresDegats")
		var voulus: bool = Catalogue.systeme_actif("chiffres_degats")
		_verifier((chiffres != null) == voulus and (chiffres == null or not chiffres.seulement_les_critiques), "%s : ses chiffres comme avant (%s)" % [carte, "tous" if voulus else "aucun"])
