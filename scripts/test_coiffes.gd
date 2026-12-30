extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_coiffes.gd — Le critique du chapeau de magicien, la vitesse de la couronne d'elfe
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coiffes.gd
## Aucune coiffe ne doit être inutile, même avec une épée. La règle avec chaque tenue,
## chaque arme et chaque couleur ; le critique de chaque sort pour de vrai, la flèche
## dorée, ce qu'on voit et ce qu'on lit ; la course avec chaque arme, contre les murs, et
## les distances. La base (la carte, les squelettes) vient de test_pouvoirs.gd.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Calques := preload("res://scripts/calques.gd")
const Butin := preload("res://scripts/butin.gd")
const POUR_CENT := {"commun": 5, "peu_commun": 6, "rare": 8, "epique": 11, "legendaire": 15}
## Coiffe : la tenue avec laquelle elle augmente tous les dégâts.
const COIFFES := {"chapeau_magicien": "robe_magicien", "couronne_elfe": "cape_elfe"}
const ARMES := ["dague_rouillee", "dague", "epee", "hache", "arc", "arbalete", "baton"]
const COURSE := 10.0  # m/s, sans rien
const COUR_DU_CHATEAU := Vector3(90.0, 0.0, 0.0)  # ses murs sont à 30 m tout autour
const TENUES := ["", "cuirasse", "cape_elfe", "robe_magicien"]
## Tenue, arme, sorts qui blessent (le bond et le tourbillon ne font que déplacer).
const COUPS := [
	["cuirasse", "epee", ["coup_simple", "coup_brutal", "charge", "lancer_hache"]],
	["cape_elfe", "arc", ["tir_puissant", "fleche_explosive", "coup_dague", "pluie_fleches"]],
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
	await _le_chapeau_avec_chaque_arme()
	await _la_couronne_avec_chaque_arme()
	await _changer_en_courant()
	await _contre_les_murs()
	await _les_pieds_et_les_distances()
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
	print("\n-- Un bonus avec toute tenue, un de plus avec la sienne --")
	_verifier(not Catalogue.systeme_actif("caracteristiques"), "les six caractéristiques restent éteintes")
	var fautes := []
	var vus := 0
	for arme in ARMES:
		await _mettre("arme", arme)
		for coiffe: String in COIFFES:
			for rarete: String in POUR_CENT:
				await _mettre("casque", Butin.cle(coiffe, rarete))
				for tenue in TENUES:
					await _mettre("torse", tenue)
					vus += 1
					var part: float = POUR_CENT[rarete] / 100.0
					var degats := 1.0 + part if tenue == COIFFES[coiffe] else 1.0
					var voulus := {"degats_magie": degats, "degats_arc": degats, "degats_melee": degats, "vitesse": 1.15 if tenue == "cape_elfe" else 1.0}
					if coiffe == "couronne_elfe":
						voulus["vitesse"] *= 1.0 + part
					for nom: String in voulus:
						if not is_equal_approx(Styles.valeur(_donnees, nom, 1.0), voulus[nom]):
							fautes.append("%s %s, %s, %s : %s = %.3f" % [coiffe, rarete, tenue, arme, nom, Styles.valeur(_donnees, nom, 1.0)])
					if not is_equal_approx(_donnees.personnage.chance_de_critique(), part if coiffe == "chapeau_magicien" else 0.0):
						fautes.append("%s %s, %s, %s : critique %.3f" % [coiffe, rarete, tenue, arme, _donnees.personnage.chance_de_critique()])
					if not is_equal_approx(_joueur.vitesse, COURSE * voulus["vitesse"]):
						fautes.append("%s %s, %s, %s : court à %.2f" % [coiffe, rarete, tenue, arme, _joueur.vitesse])
	_verifier(vus == 280 and fautes.is_empty(), "2 coiffes, 5 couleurs, 4 tenues, 7 armes %s" % [fautes.slice(0, 4)])
	await _mettre("torse", "")
	var sans := []
	for coiffe in ["casque:legendaire", ""]:
		await _mettre("casque", coiffe)
		sans.append([_donnees.personnage.chance_de_critique(), _joueur.vitesse])
	_verifier(sans == [[0.0, COURSE], [0.0, COURSE]], "un casque, ou rien sur la tête : ni critique ni vitesse %s" % [sans])


func _les_textes() -> void:
	print("\n-- Ce que dit l'info-bulle --")
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var lus := {}
	for cas in [["chapeau_magicien:rare", "robe_magicien"], ["chapeau_magicien:rare", "cuirasse"], ["chapeau_magicien", ""],
			["couronne_elfe:legendaire", "cape_elfe"], ["couronne_elfe:peu_commun", "cuirasse"], ["couronne_elfe", ""]]:
		await _mettre("torse", cas[1])
		lus["%s, %s" % cas] = fournisseur._effets(Catalogue.obtenir_objet(cas[0]))[0]
	var critique := "+%d %% de critique : %d %% de chance de faire le double de dégâts."
	_verifier(lus == {
		"chapeau_magicien:rare, robe_magicien": critique % [8, 8] + " Ta robe de magicien ajoute +8 % de dégâts avec toute arme.",
		"chapeau_magicien:rare, cuirasse": critique % [8, 8] + " Avec une robe de magicien, tu aurais aussi +8 % de dégâts avec toute arme.",
		"chapeau_magicien, ": critique % [5, 5] + " Avec une robe de magicien, tu aurais aussi +5 % de dégâts avec toute arme.",
		"couronne_elfe:legendaire, cape_elfe": "Tu cours 15 % plus vite. Ta cape d'elfe ajoute +15 % de dégâts avec toute arme.",
		"couronne_elfe:peu_commun, cuirasse": "Tu cours 6 % plus vite. Avec une cape d'elfe, tu aurais aussi +6 % de dégâts avec toute arme.",
		"couronne_elfe, ": "Tu cours 5 % plus vite. Avec une cape d'elfe, tu aurais aussi +5 % de dégâts avec toute arme.",
	}, "elle suit la tenue portée\n    %s" % "\n    ".join(lus.values()))


# --- Le chapeau et la couronne, sans robe ni cape ---------------------------------------

# Le vrai chapeau orange et ses 15 %, sur le premier sort de l'arme, jusqu'au premier
# critique ; puis chaque autre sort qui blesse, critique à coup sûr.
func _le_chapeau_avec_chaque_arme() -> void:
	print("\n-- Le chapeau sert avec chaque arme, sans la robe --")
	for arme in ARMES:
		for tenue in ["cuirasse", ""]:
			await _mettre("bouclier", "")
			await _mettre("torse", tenue)
			await _mettre("arme", arme)
			await _mettre("casque", "chapeau_magicien:legendaire")
			await _preparer()
			for i in 5:
				await _poser(Vector3(-1.0 + 0.5 * i, 0.0, 1.9), 9000000)
			var barre: Array = _donnees.personnage.sorts.obtenir_barre()
			_portes.clear()
			var essais := 0
			while essais < 60 and not [true, false].all(func(voulu: bool) -> bool:
					return _portes.any(func(c: Array) -> bool: return c[4] == voulu and c[1] == barre[0])):
				essais += 1
				for rang in 5:
					_ennemis[rang].deplacer_poste(_joueur.global_position + Vector3(-1.0 + 0.5 * rang, 0.0, 1.9))
				_combat.interrompre()
				_combat._recharges.clear()
				_donnees.personnage.restaurer_tout()
				_combat.lancer_case(0)
				await _temps(1.7 if arme == "baton" else 0.7)
			var coups := _portes.filter(func(c: Array) -> bool: return c[1] == barre[0])
			var premier := coups.any(func(c: Array) -> bool: return c[4]) and coups.any(func(c: Array) -> bool: return not c[4])
			var sorts := {}
			for id: String in barre.slice(1):
				if id != "" and Catalogue.obtenir_capacite(id).has("degats"):
					var siens := await _coups_de(id, 1.0)
					sorts[id] = not siens.is_empty() and siens.all(func(c: Array) -> bool: return c[4])
			await _mettre("casque", "")
			_verifier(premier and sorts.size() >= 1 and not false in sorts.values(), "%s, %s : %s critique en %d coups ; puis %s" % [
				arme, tenue if tenue != "" else "sans tenue", barre[0], coups.size(), sorts])


# Court [param secondes] tout droit, la touche avancer tenue. Rend les mètres par seconde.
func _courir(secondes := 1.0) -> float:
	await _preparer()
	Input.action_press("avancer")
	await _temps(0.2)
	var depart := _joueur.global_position
	await _temps(secondes)
	Input.action_release("avancer")
	return _a_plat(_joueur.global_position - depart) / secondes


func _la_couronne_avec_chaque_arme() -> void:
	print("\n-- La couronne sert avec chaque arme, sans la cape --")
	for arme in ARMES:
		await _mettre("arme", arme)
		var allures := {}
		for tenue in ["", "cuirasse", "robe_magicien"]:
			await _mettre("torse", tenue)
			for coiffe in ["", "couronne_elfe", "couronne_elfe:legendaire"]:
				await _mettre("casque", coiffe)
				allures["%s %s" % [tenue, coiffe]] = snappedf(await _courir(), 0.1)
		_verifier(allures.values() == [10.0, 10.5, 11.5, 10.0, 10.5, 11.5, 10.0, 10.5, 11.5], "%s : 10 m/s, 10,5 en blanc, 11,5 en orange %s" % [arme, allures.values()])
	await _mettre("arme", "arc")
	await _mettre("torse", "cape_elfe")
	var elfe := []
	for coiffe in ["", "couronne_elfe:legendaire"]:
		await _mettre("casque", coiffe)
		elfe.append(snappedf(await _courir(), 0.01))
	_verifier(absf(elfe[0] - 11.5) < 0.05 and absf(elfe[1] - 13.225) < 0.05, "avec la cape : %.2f m/s, puis %.2f avec la couronne orange" % elfe)


func _changer_en_courant() -> void:
	print("\n-- Changer de coiffe en courant --")
	await _mettre("arme", "epee")
	await _mettre("torse", "cuirasse")
	await _mettre("casque", "")
	await _preparer()
	var allures := []
	Input.action_press("avancer")
	await _temps(0.3)
	for coiffe in ["", "couronne_elfe:legendaire", "couronne_elfe", "chapeau_magicien:legendaire", "couronne_elfe:rare", "casque", "couronne_elfe:epique", ""]:
		await _mettre("casque", coiffe)
		await physics_frame
		await physics_frame
		allures.append(snappedf(Vector2(_joueur.velocity.x, _joueur.velocity.z).length(), 0.01))
	Input.action_release("avancer")
	_verifier(allures == [10.0, 11.5, 10.5, 10.0, 10.8, 10.0, 11.1, 10.0], "aussitôt, dans les deux sens, sans rien garder %s" % [allures])


# À chaque image, rien de solide entre là où il était et là où il est, et la caméra le
# garde à l'écran.
func _contre_les_murs(cape := "cape_elfe", gestes := ["", "esquive"]) -> void:
	print("\n-- Au plus vite contre les murs --")
	await _style(cape, "arc")
	await _mettre("casque", "couronne_elfe:legendaire")
	await _preparer()
	var monde: PhysicsDirectSpaceState3D = _joueur.get_world_3d().direct_space_state
	var traverses := []
	var perdus := []
	var heurts := 0
	var courses := 0
	var murs := {}
	var plus_vite := 0.0
	for i in 36:
		var vers := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 36.0)
		var rayon := PhysicsRayQueryParameters3D.create(COUR_DU_CHATEAU - vers * 45.0 + Vector3.UP * 1.2, COUR_DU_CHATEAU + Vector3.UP * 1.2, Calques.DECOR, [_joueur.get_rid()])
		var mur: Dictionary = monde.intersect_ray(rayon)
		if mur.is_empty() or absf(mur.normal.y) > 0.3:  # une pente n'est pas un mur
			continue
		var depart: Vector3 = mur.position - vers * 6.0
		var sol: Dictionary = monde.intersect_ray(PhysicsRayQueryParameters3D.create(depart + Vector3.UP, depart + Vector3.DOWN * 4.0, Calques.DECOR))
		if sol.is_empty():
			continue
		courses += 1
		murs[String(mur.collider.name)] = true
		for geste: String in gestes:
			await _preparer()
			_joueur.global_position = sol.position + Vector3.UP * 0.1
			_joueur.cap = atan2(vers.x, vers.z)
			_joueur.get_node("CameraPivot").rotation.y = _joueur.cap + PI
			await _temps(0.2)
			if geste != "" and not _combat.lancer(geste):
				traverses.append("%s refusé" % geste)
			var avant := _joueur.global_position
			Input.action_press("avancer")
			for image in 100:
				await physics_frame
				var ici := _joueur.global_position
				plus_vite = maxf(plus_vite, Vector2(ici.x - avant.x, ici.z - avant.z).length() * 60.0)
				var passage := PhysicsRayQueryParameters3D.create(avant + Vector3.UP * 1.2, ici + Vector3.UP * 1.2, Calques.DECOR, [_joueur.get_rid()])
				if avant.distance_to(ici) > 0.001 and not monde.intersect_ray(passage).is_empty():
					traverses.append("direction %d %s" % [i, geste])
					break
				if not root.get_camera_3d().is_position_in_frustum(ici + Vector3.UP):
					perdus.append("direction %d %s" % [i, geste])
				heurts += int(_joueur.is_on_wall() and image > 20)
				avant = ici
			Input.action_release("avancer")
	_verifier(courses >= 30 and heurts > 2000 and traverses.is_empty(), "château : %d courses vers un mur, jusqu'à %.0f m/s, aucun traversé (%d images contre un mur) %s %s" % [courses * gestes.size(), plus_vite, heurts, murs.keys(), traverses.slice(0, 4)])
	_verifier(perdus.is_empty(), "la caméra le garde à l'écran à chaque image %s" % [perdus.slice(0, 4)])


func _les_pieds_et_les_distances() -> void:
	print("\n-- Les pieds, la charge, l'esquive et le double saut --")
	var arbre: Node = _joueur.get_node("ArbreAnimation")
	var mesures := {}
	for cas in [["cuirasse", "epee", ""], ["cuirasse", "epee", "couronne_elfe:legendaire"], ["cape_elfe", "arc", ""], ["cape_elfe", "arc", "couronne_elfe:legendaire"]]:
		await _style(cas[0], cas[1])
		await _mettre("casque", cas[2])
		await _preparer()
		Input.action_press("avancer")
		await _temps(0.5)
		var cadence: float = arbre.get("parameters/foulee/scale")
		var course := arbre.tree_root.get_node("course") as AnimationNodeBlendSpace2D
		var clip := String((course.get_blend_point_node(course.find_blend_point_by_name("avant")) as AnimationNodeAnimation).animation).get_file()
		var glisse: float = _joueur.vitesse / (cadence * float(arbre._allures[clip]))
		# Un double saut : le second au sommet du premier.
		var depart := _joueur.global_position
		var sommet := 0.0
		Input.action_press("sauter")
		await physics_frame
		await physics_frame
		Input.action_release("sauter")
		var images := 0
		while images < 200 and (images < 5 or not _joueur.is_on_floor()):
			if images == 24:
				Input.action_press("sauter")
			elif images == 26:
				Input.action_release("sauter")
			await physics_frame
			images += 1
			sommet = maxf(sommet, _joueur.global_position.y - depart.y)
		var saut := _a_plat(_joueur.global_position - depart)
		Input.action_release("avancer")
		await _preparer()
		var special := "charge" if cas[0] == "cuirasse" else "esquive"
		depart = _joueur.global_position
		if special == "esquive":
			Input.action_press("avancer")
		_combat.lancer(special)
		await _temps(1.0)
		Input.action_release("avancer")
		mesures[" ".join(cas)] = {"glisse": snappedf(glisse, 0.01), "sommet": snappedf(sommet, 0.1), "saut": snappedf(saut / _joueur.vitesse, 0.01), special: snappedf(_a_plat(_joueur.global_position - depart), 0.1)}
		print("  %s : %.2f m/s, pieds à %.2f de cadence (%s), double saut de %.1f m de haut et %.1f m de long, %s de %.1f m%s" % [
			" ".join(cas), _joueur.vitesse, cadence, clip, sommet, saut, special, _a_plat(_joueur.global_position - depart), " en 1 s" if special == "esquive" else ""])
	var m: Array = mesures.values()
	_verifier(m.all(func(x: Dictionary) -> bool: return absf(x["glisse"] - 1.0) < 0.02), "les pieds suivent le sol dans les quatre cas")
	_verifier(absf(m[0]["charge"] - m[1]["charge"]) < 0.3 and m[0]["charge"] > 12.0, "la charge garde sa distance (%.1f et %.1f m)" % [m[0]["charge"], m[1]["charge"]])
	_verifier(absf(m[2]["esquive"] * 1.15 - m[3]["esquive"]) < 1.0, "l'esquive suit la course, sans plus (%.1f et %.1f m)" % [m[2]["esquive"], m[3]["esquive"]])
	_verifier(absf(m[0]["sommet"] - m[1]["sommet"]) < 0.15 and absf(m[2]["sommet"] - m[3]["sommet"]) < 0.15 and absf(m[0]["saut"] - m[1]["saut"]) < 0.05 and absf(m[2]["saut"] - m[3]["saut"]) < 0.05,
		"le double saut monte aussi haut et dure aussi longtemps %s" % [m])


# Lance [param sort] sur deux solides, avec cette chance. Rend ses coups.
func _coups_de(sort: String, chance: float) -> Array:
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 2.2), 900000)
	await _poser(Vector3(0.6, 0.0, 8.5), 900000)
	_combat._charges = 4
	_pouvoirs._fleches.clear()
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
	_pouvoirs._fleches.clear()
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
		var toutes_les := Styles.fleche_doree_toutes_les("cape_elfe")
		for rang in [0, toutes_les - 1]:
			_pouvoirs._fleches = {"tir_puissant": rang}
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
	print("\n-- On distingue le critique --")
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
	await process_frame
	var ordinaires: Array = chiffres._actifs.map(func(c: RefCounted) -> Array: return [c.texte, c.critique, c.couleur.to_html(false)])
	await _temps(3.0)
	_donnees.personnage.definir_critique(1.0)
	CoupDonne.porter(cible, 100)
	await process_frame
	var vus: Array = chiffres._actifs.map(func(c: RefCounted) -> Array: return [c.texte, c.critique, c.couleur.to_html(false)])
	_verifier(ordinaires == [["100", false, "ffffff"]] and vus == [["200!", true, "ffe98a"]], "un coup ordinaire écrit %s, un critique %s" % [ordinaires, vus])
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
	await _mettre("casque", "couronne_elfe:epique")
	partie = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	await _mettre("casque", "")
	_donnees.charger_dictionnaire(partie)
	await process_frame
	_verifier(is_equal_approx(_joueur.vitesse, 11.1) and _donnees.personnage.chance_de_critique() == 0.0, "la couronne violette, sa vitesse (%.1f m/s)" % _joueur.vitesse)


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
