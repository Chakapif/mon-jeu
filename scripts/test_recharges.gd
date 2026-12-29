extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_recharges.gd — L'anneau elfique : tout revient plus vite
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_recharges.gd
## Chaque touche avec chaque arme et chaque tenue, les recharges chronométrées en
## jeu, et l'anneau mis ou ôté en pleine recharge. La base vient de test_six_sorts.gd.

const EN_MOINS := {"commun": 15, "peu_commun": 17, "rare": 19, "epique": 22, "legendaire": 25}
const ANNEAU := "anneau_elfique:legendaire"


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _chaque_touche()
	await _chronometre()
	await _le_tir_automatique()
	await _mis_ou_ote_en_route()
	await _la_parade_et_l_anneau()
	await _a_l_ecran()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _chaque_touche() -> void:
	print("\n-- L'anneau raccourcit chaque touche --")
	var fautes := []
	var annulees := []
	var vues := 0
	for arme: String in ARMES:
		for tenue: String in TENUES + [""]:
			_s_equiper({"arme": arme, "torse": tenue, "bouclier": ""})
			var sans := _barre().filter(func(id: String) -> bool: return id != "").map(_adaptee)
			for rarete: String in EN_MOINS:
				_s_equiper({"bouclier": "anneau_elfique:" + rarete})
				var part: float = 1.0 - (EN_MOINS[rarete] + (5 if tenue == "cape_elfe" else 0)) / 100.0
				for avant: Dictionary in sans:
					var apres := _adaptee(avant["id"])
					vues += 1
					if not is_equal_approx(apres["delai_recharge"], avant["delai_recharge"] * part):
						fautes.append("%s, %s, %s, %s : %.2f s puis %.2f" % [arme, tenue, rarete, avant["id"], avant["delai_recharge"], apres["delai_recharge"]])
					if apres.get("duree_action", 0.0) > apres["delai_recharge"] + 0.001:
						annulees.append("%s, %s, %s : geste de %.2f s, recharge de %.2f" % [arme, tenue, avant["id"], apres["duree_action"], apres["delai_recharge"]])
	_verifier(vues > 700 and fautes.is_empty(), "%d cas, de 15 à 30 %% de temps en moins %s" % [vues, fautes.slice(0, 4)])
	_verifier(annulees.is_empty(), "aucun geste ne dure plus que sa recharge %s" % [annulees.slice(0, 4)])


func _adaptee(id: String) -> Dictionary:
	return _pouvoirs.adapter(_donnees.capacite(id))


# Secondes entre deux départs du même sort, la touche tenue.
func _entre_deux(id: String) -> float:
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 6.0 if Styles.famille(_donnees.personnage.equipement.obtenir("arme")) != "melee" else 2.0), 9000000)
	_joueur.get_node("Ciblage").choisir(_ennemis[0])
	_lances.clear()
	var departs := []
	for image in 2400:
		_ennemis[0].deplacer_poste(_joueur.global_position + Vector3(0.0, 0.0, 6.0 if id in ["tir_puissant", "tir_rapide", "boule_de_feu"] else 2.0))
		_combat._charges = 4
		_donnees.personnage.restaurer_tout()
		if _combat.lancer(id):
			departs.append(image / 60.0)
			if departs.size() == 3:
				break
		await physics_frame
	return (departs[2] - departs[0]) / 2.0 if departs.size() == 3 else INF


func _chronometre() -> void:
	print("\n-- Chronométré en jeu, la touche tenue --")
	for cas in [["epee", "cuirasse", "coup_simple", 0.7], ["epee", "cuirasse", "coup_brutal", 1.0], ["dague", "cuirasse", "coup_simple", 0.42], ["hache", "cuirasse", "coup_simple", 1.05],
			["epee", "cuirasse", "charge", 8.0], ["arc", "cuirasse", "tir_puissant", 2.5], ["arbalete", "cape_elfe", "tir_rapide", 2.0], ["arc", "cape_elfe", "bond", 10.0], ["baton", "robe_magicien", "baiser_dragon", 6.0]]:
		_s_equiper({"arme": cas[0], "torse": cas[1], "bouclier": ""})
		var sans := await _entre_deux(cas[2])
		_s_equiper({"bouclier": ANNEAU})
		var avec := await _entre_deux(cas[2])
		var part := 0.7 if cas[1] == "cape_elfe" else 0.75
		_verifier(absf(sans - cas[3]) < 0.04 and absf(avec - cas[3] * part) < 0.04, "%s, %s : %.2f s, puis %.2f avec l'anneau orange" % [cas[0], cas[2], sans, avec])


func _le_tir_automatique() -> void:
	print("\n-- L'arc tire seul, plus vite aussi --")
	var automatique: Node = _combat.get_node("CoupAutomatique")
	var tirs := []
	for cas in [["cuirasse", ""], ["cuirasse", ANNEAU], ["cape_elfe", ANNEAU]]:
		_s_equiper({"arme": "arc", "torse": cas[0], "bouclier": cas[1]})
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 6.0), 9000000)
		_joueur.get_node("Ciblage").choisir(_ennemis[0])
		await _temps(1.0)
		var compte := 0
		var avant: float = automatique._attente
		for image in 1200:
			await physics_frame
			compte += int(automatique._attente > avant)
			avant = automatique._attente
		tirs.append(compte)
	_verifier(absf(tirs[0] - 20) <= 1 and absf(tirs[1] - 20 / 0.75) <= 1.0 and absf(tirs[2] - 20 / 0.7) <= 1.0, "flèches en 20 s : sans, avec l'anneau, avec la cape en plus %s" % [tirs])


# Le temps que met la charge (8 s) à revenir, l'anneau changé à ces images.
func _retour_de_la_charge(gauche: String, changements: Dictionary) -> float:
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": gauche})
	await _preparer()
	if changements.has(-1):  # à l'image même du départ, sans attendre la fin de l'image
		_donnees.equiper("bouclier", changements[-1])
	_combat.lancer("charge")
	for image in 700:
		if changements.has(image):
			_s_equiper({"bouclier": changements[image]})
		await physics_frame
		if _combat.recharge_restante("charge") == 0.0:
			return image / 60.0
	return INF


func _mis_ou_ote_en_route() -> void:
	print("\n-- Mettre ou ôter l'anneau en pleine recharge : seul le temps porté compte --")
	var temps := {
		"jamais porté": [await _retour_de_la_charge("", {}), 8.0],
		"toujours porté": [await _retour_de_la_charge(ANNEAU, {}), 6.0],
		"porté au départ seulement": [await _retour_de_la_charge(ANNEAU, {1: ""}), 8.0],
		"mis et sort lancé dans la même image, puis ôté": [await _retour_de_la_charge("", {-1: ANNEAU, 1: ""}), 8.0],
		"mis et sort lancé dans la même image, puis gardé": [await _retour_de_la_charge("", {-1: ANNEAU}), 6.0],
		"mis après 4 s": [await _retour_de_la_charge("", {240: ANNEAU}), 7.0],
		"ôté après 3 s": [await _retour_de_la_charge(ANNEAU, {180: ""}), 7.0],
		"mis et ôté dix fois": [await _retour_de_la_charge("", range(20).reduce(func(tout: Dictionary, i: int) -> Dictionary: return tout.merged({i * 12: ANNEAU if i % 2 == 0 else ""}), {})), 7.33],
	}
	for cas: String in temps:
		_verifier(absf(temps[cas][0] - temps[cas][1]) < 0.06, "%s : %.2f s" % [cas, temps[cas][0]])


func _la_parade_et_l_anneau() -> void:
	print("\n-- Le bouclier et la parade gardent une seule recharge --")
	_donnees.personnage.invulnerable = true
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ANNEAU})
	await _preparer()
	_combat.lancer_case(4)
	await _temps(0.2)
	_combat._baisser_le_bouclier()
	var apres_parade := [_combat.recharge_restante("parade"), _combat.recharge_restante("blocage")]
	_verifier(is_equal_approx(apres_parade[0], 27.0) and apres_parade[0] == apres_parade[1], "la parade avec l'anneau : 27 s au lieu de 36, pour les deux %s" % [apres_parade])
	_s_equiper({"bouclier": "ecu"})
	_verifier(is_equal_approx(_combat.recharge_restante("blocage"), 36.0) and is_equal_approx(_combat.recharge_restante("parade"), 36.0)
		and not _combat.lancer_case(4), "l'écu à la place : 36 s pour les deux, et rien ne part (%.1f)" % _combat.recharge_restante("blocage"))
	await _preparer()
	_combat.lancer_case(4)
	await _temps(0.2)
	_s_equiper({"bouclier": ANNEAU})  # en pleine garde
	await _temps(0.1)
	var gardes := [_combat.recharge_restante("parade"), _combat.recharge_restante("blocage")]
	_verifier(absf(gardes[0] - 27.0) < 0.2 and gardes[0] == gardes[1] and not _combat.bouclier_leve(), "l'anneau mis derrière l'écu levé : 27 s, une seule fois compté %s" % [gardes])
	_donnees.personnage.invulnerable = false


func _a_l_ecran() -> void:
	print("\n-- Ce qu'on lit --")
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ANNEAU})
	await _preparer()
	await process_frame
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var textes := []
	for tenue in ["cuirasse", "cape_elfe"]:
		_s_equiper({"torse": tenue})
		textes.append(fournisseur._effets(Catalogue.obtenir_objet(ANNEAU))[0])
	_verifier(textes == ["Toutes tes touches et ton coup ultime reviennent en 25 % de temps en moins (cape d'elfe : 30 %)",
		"Toutes tes touches et ton coup ultime reviennent en 30 % de temps en moins (cape d'elfe : 30 %)"], "l'info-bulle : « %s »" % "\n    ".join(textes))
	_s_equiper({"torse": "cuirasse"})
	await _temps(0.1)
	var case: Control = current_scene.get_node("Hud").emplacements_sorts[2]
	_combat.lancer_case(2)
	await _temps(0.1)
	_verifier(is_equal_approx(case.sort_actuel["temps_recharge"], 6.0) and absf(case.sort_actuel["temps_recharge_restant"] - 5.9) < 0.1,
		"la touche 3 compte sur 6 s (%s, reste %.1f)" % [case.sort_actuel["temps_recharge"], case.sort_actuel["temps_recharge_restant"]])
	_verifier("Recharge : 6 s" in str(fournisseur._prix_du_sort(Catalogue.obtenir_capacite("charge"))), "et son explication aussi %s" % [fournisseur._prix_du_sort(Catalogue.obtenir_capacite("charge"))])
