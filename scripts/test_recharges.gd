extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_recharges.gd — L'anneau elfique et la potion de mana : tout revient plus vite
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_recharges.gd
## Chaque touche avec chaque arme et chaque tenue, les recharges chronométrées en
## jeu, et l'anneau mis ou ôté en pleine recharge. La potion : ce qu'elle rend, ce
## qu'elle laisse, et quand elle refuse. La base vient de test_six_sorts.gd.

const EN_MOINS := {"commun": 15, "peu_commun": 17, "rare": 19, "epique": 22, "legendaire": 25}
const ANNEAU := "anneau_elfique:legendaire"
const POTION := "potion_mana"

var _butin: Node


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _chaque_touche()
	await _chronometre()
	await _la_touche_gardee()
	await _mis_ou_ote_en_route()
	await _la_parade_et_l_anneau()
	await _le_bouclier_rond()
	await _a_l_ecran()
	_butin = current_scene.get_node("ButinJoueur")
	await _la_potion_rend_les_sorts()
	await _boire_en_jeu()
	await _jamais_gaspillee()
	await _les_protections_se_paient()
	await _vingt_secondes_entre_deux()
	await _l_attente_a_l_ecran()
	await _rien_ne_l_efface()
	await _ce_que_dit_la_potion()
	await _la_potion_des_autres_cartes()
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
		_donnees.personnage.restaurer_tout()
		if _combat.lancer(id):
			departs.append(image / 60.0)
			if departs.size() == 3:
				break
		await physics_frame
	return (departs[2] - departs[0]) / 2.0 if departs.size() == 3 else INF


func _chronometre() -> void:
	print("\n-- Chronométré en jeu, la touche tenue --")
	for cas in [["epee", "cuirasse", "coup_simple", 0.7], ["epee", "cuirasse", "coup_brutal", 6.0], ["dague", "cuirasse", "coup_simple", 0.42], ["hache", "cuirasse", "coup_simple", 1.12],
			["epee", "cuirasse", "charge", 8.0], ["arc", "cuirasse", "tir_puissant", 1.0], ["arbalete", "cape_elfe", "tir_rapide", 2.0], ["arc", "cape_elfe", "bond", 10.0], ["baton", "robe_magicien", "baiser_dragon", 6.0],
			["baton", "cuirasse", "boule_de_feu", 1.0]]:  # 0,4 s de préparation, puis 0,6 s
		_s_equiper({"arme": cas[0], "torse": cas[1], "bouclier": ""})
		var sans := await _entre_deux(cas[2])
		_s_equiper({"bouclier": ANNEAU})
		var avec := await _entre_deux(cas[2])
		var part := 0.7 if cas[1] == "cape_elfe" else 0.75
		_verifier(absf(sans - cas[3]) < 0.04 and absf(avec - cas[3] * part) < 0.04, "%s, %s : %.2f s, puis %.2f avec l'anneau orange" % [cas[0], cas[2], sans, avec])


func _la_touche_gardee() -> void:
	print("\n-- La touche 1 gardée enfoncée, l'arc tire plus vite aussi --")
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_1
	touche.keycode = KEY_1
	var parties := [0]
	var compter := func(_capacite: Dictionary) -> void: parties[0] += 1
	_combat.capacite_lancee.connect(compter)
	var tirs := []
	for cas in [["cuirasse", ""], ["cuirasse", ANNEAU], ["cape_elfe", ANNEAU]]:
		_s_equiper({"arme": "arc", "torse": cas[0], "bouclier": cas[1]})
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 6.0), 9000000)
		_joueur.get_node("Ciblage").choisir(_ennemis[0])
		await _temps(1.0)
		parties[0] = 0
		touche.pressed = true
		Input.parse_input_event(touche.duplicate())
		await _temps(20.0)
		tirs.append(parties[0])
		touche.pressed = false
		Input.parse_input_event(touche.duplicate())
	_combat.capacite_lancee.disconnect(compter)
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


# Il protège deux fois moins que l'écu, et la touche 5 revient en 28 s au lieu de 40.
func _le_bouclier_rond() -> void:
	print("\n-- Le bouclier rond : moins solide, la garde revient plus vite --")
	_donnees.personnage.invulnerable = true
	var parts := {}
	var gardes := {}
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var dits := {}
	for rarete in ["commun", "legendaire"]:
		for id in ["ecu", "bouclier_rond"]:
			var cle: String = "%s:%s" % [id, rarete] if rarete != "commun" else id
			_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": cle})
			await _preparer()
			parts[cle] = roundi(Styles.armure_de(cle) * 10000.0)
			var garde := _adaptee(_barre()[4])
			gardes[cle] = [garde["id"], garde["duree_blocage"], snappedf(garde["delai_recharge"], 0.001)]
			dits[cle] = "\n".join(fournisseur._effets(Catalogue.obtenir_objet(cle)))
	_verifier(parts == {"ecu": 450, "bouclier_rond": 225, "ecu:legendaire": 650, "bouclier_rond:legendaire": 325}, "coups arrêtés, blanc puis orange %s" % [parts])
	_verifier(gardes == {"ecu": ["blocage", 4.0, 36.0], "bouclier_rond": ["blocage", 4.0, 24.0], "ecu:legendaire": ["blocage", 4.0, 36.0], "bouclier_rond:legendaire": ["blocage", 4.0, 24.0]},
		"4 s de garde chacun, puis 36 s ou 24 s %s" % [gardes])
	_verifier("Arrête 2,3 % des coups" in dits["bouclier_rond"] and "25 % de chances que l'autre reste allumée" in dits["bouclier_rond"] and "40 % de chances" in dits["ecu:legendaire"] and "protège 4 s au lieu de 2 s" in dits["bouclier_rond"] and "toutes les 28 s au lieu de 40 s avec un écu" in dits["bouclier_rond"]
		and "Arrête 4,5 % des coups" in dits["ecu"] and "toutes les 40 s" in dits["ecu"] and "Deux fois plus solide qu'un bouclier rond" in dits["ecu"] and not "28" in dits["ecu"], "chacun dit ce qu'il donne %s" % [dits])
	_verifier("Recharge : 28 s" in current_scene.get_node("Hud").emplacements_sorts[4]._get_tooltip(Vector2.ZERO), "la touche 5 dit 28 s avec le bouclier rond")

	# En changer en pleine recharge ne compte que pour le temps où il est porté.
	var echanges := {}
	for cas in [["bouclier_rond", "ecu"], ["ecu", "bouclier_rond"], ["bouclier_rond", ""], ["", "bouclier_rond"], ["bouclier_rond", ANNEAU]]:
		_s_equiper({"bouclier": cas[0]})
		await _preparer()
		_combat._recharges["charge"] = 8.0
		_combat.lancer_case(4)
		_combat._baisser_le_bouclier()
		var avant: float = _combat.recharge_restante("blocage")
		_s_equiper({"bouclier": cas[1]})
		echanges["%s puis %s" % cas] = [snappedf(avant, 0.1), snappedf(_combat.recharge_restante("blocage"), 0.1), snappedf(_combat.recharge_restante("parade"), 0.1), snappedf(_combat.recharge_restante("charge"), 0.1)]
	_verifier(echanges == {"bouclier_rond puis ecu": [24.0, 36.0, 36.0, 8.0], "ecu puis bouclier_rond": [36.0, 24.0, 24.0, 8.0], "bouclier_rond puis ": [24.0, 36.0, 36.0, 8.0],
		" puis bouclier_rond": [36.0, 24.0, 24.0, 8.0], "bouclier_rond puis " + ANNEAU: [24.0, 27.0, 27.0, 6.0]}, "changer de bouclier : la garde suit, les autres sorts non %s" % [echanges])
	_s_equiper({"bouclier": "bouclier_rond"})
	await _preparer()
	_combat.lancer_case(4)
	await _temps(0.2)
	_s_equiper({"bouclier": "ecu"})  # en pleine garde
	await _temps(0.1)
	var tenue: bool = _combat.bouclier_leve()
	_combat._baisser_le_bouclier()
	_verifier(tenue and is_equal_approx(_combat.recharge_restante("blocage"), 36.0), "levé avec le rond, fini avec l'écu : 36 s (%.1f)" % _combat.recharge_restante("blocage"))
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
	_verifier(textes == ["Toutes tes touches et ton coup ultime reviennent en 25 % de temps en moins, et la boule de feu se prépare aussi plus vite (cape d'elfe : 30 %)",
		"Toutes tes touches et ton coup ultime reviennent en 30 % de temps en moins, et la boule de feu se prépare aussi plus vite (cape d'elfe : 30 %)"], "l'info-bulle : « %s »" % "\n    ".join(textes))
	_s_equiper({"torse": "cuirasse"})
	await _temps(0.1)
	var case: Control = current_scene.get_node("Hud").emplacements_sorts[2]
	_combat.lancer_case(2)
	await _temps(0.1)
	_verifier(is_equal_approx(case.sort_actuel["temps_recharge"], 6.0) and absf(case.sort_actuel["temps_recharge_restant"] - 5.9) < 0.1,
		"la touche 3 compte sur 6 s (%s, reste %.1f)" % [case.sort_actuel["temps_recharge"], case.sort_actuel["temps_recharge_restant"]])
	_verifier("Recharge : 6 s" in str(fournisseur._prix_du_sort(Catalogue.obtenir_capacite("charge"))), "et son explication aussi %s" % [fournisseur._prix_du_sort(Catalogue.obtenir_capacite("charge"))])


# --- La potion de mana -------------------------------------------------------------------

# Boit une potion, sans attendre les 20 s. Vrai si elle est partie du sac.
func _boire() -> bool:
	_donnees.attentes.clear()
	return _reboire()


# La même, avec l'attente.
func _reboire() -> bool:
	if not _donnees.inventaire.possede(POTION):
		_donnees.inventaire.ajouter(POTION, 5)
	var avant: int = _donnees.inventaire.compter(POTION)
	_butin.utiliser(POTION)
	return _donnees.inventaire.compter(POTION) == avant - 1


func _dernier_message() -> String:
	var lignes: Node = _butin._messages
	return lignes.get_child(-1).text if lignes.get_child_count() > 0 else ""


func _la_potion_rend_les_sorts() -> void:
	print("\n-- La potion rend tous les sorts, sauf la touche 5 et le coup ultime --")
	var fautes := []
	for arme: String in ARMES:
		for tenue: String in TENUES + [""]:
			for gauche in ["ecu", ""]:
				_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche})
				await _preparer()
				_pouvoirs._remplir(0.4)
				var voulu := {}
				for id: String in _barre().filter(func(x: String) -> bool: return x != ""):
					var fiche := Catalogue.obtenir_capacite(id)
					_combat._recharges[id] = 20.0
					voulu[id] = 20.0 if fiche.get("survie", false) or fiche.get("ultime", false) else 0.0
				var jauge: float = _pouvoirs.jauge
				var bue := _boire()  # le mana est plein
				var restes := {}
				for id: String in voulu:
					restes[id] = _combat.recharge_restante(id)
				if not bue or restes != voulu or _pouvoirs.jauge != jauge:
					fautes.append("%s, %s, %s : bue %s, %s" % [arme, tenue, gauche, bue, restes])
	_verifier(fautes.is_empty(), "7 armes, avec et sans tenue, avec et sans bouclier, le mana plein %s" % [fautes.slice(0, 3)])
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ""})
	await _preparer()
	_donnees.personnage.modifier_mana(-1000)
	var mana: int = _donnees.personnage.obtenir_mana()
	_verifier(_boire() and _donnees.personnage.obtenir_mana() == mana + 600, "elle rend toujours 600 de mana")


# Chaque sort lancé, la potion, puis le même sort aussitôt.
func _boire_en_jeu() -> void:
	print("\n-- En jeu : lancer, boire, relancer --")
	var suites := {}
	for cas in [["epee", "cuirasse", [1, 2, 3]], ["arc", "cape_elfe", [1, 2, 3]], ["baton", "robe_magicien", [1, 2, 3]]]:
		_s_equiper({"arme": cas[0], "torse": cas[1], "bouclier": ""})
		for case: int in cas[2]:
			await _preparer()
			await _poser(Vector3(0.0, 0.0, 2.5), 9000000)
			var id: String = _barre()[case]
			var essais := [_combat.lancer_case(case)]
			await _temps(3.6)  # plantée, la flèche explosive sauterait au lieu de se refuser
			essais.append(_combat.lancer_case(case))
			essais.append(_boire())
			await _temps(0.05)
			var voile: Control = current_scene.get_node("Hud").emplacements_sorts[case].voile
			essais.append(voile.visible)
			_ennemis[0].deplacer_poste(_joueur.global_position + Vector3(0.0, 0.0, 2.5))
			essais.append(_combat.lancer_case(case))
			suites[id] = essais
	_verifier(suites.size() == 9 and suites.values().all(func(e: Array) -> bool: return e == [true, false, true, false, true]), "les 9 sorts partent, se refusent, reviennent et repartent %s" % [suites])
	# Les touches 2 et 4 allumées mettent leur attente de côté : elle aussi est rendue.
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ""})
	await _preparer()
	var quatre: Node = _pouvoirs.quatre_coups
	quatre.faits = 2
	_combat._recharges["coup_brutal"] = 5.0
	quatre.allumer()
	var bue := _boire()
	quatre.eteindre()
	_verifier(bue and _combat.recharge_restante("coup_brutal") == 0.0 and quatre.faits == 2, "bue pendant que c'est allumé : plus d'attente à la fin, et les coups déjà donnés restent")
	await _preparer()
	_combat._recharges["coup_brutal"] = 4.0
	quatre.allumer()
	_s_equiper({"bouclier": ANNEAU})
	quatre.eteindre()
	_verifier(is_equal_approx(_combat.recharge_restante("coup_brutal"), 3.0), "l'anneau orange mis pendant que c'est allumé raccourcit aussi cette attente (%.1f s)" % _combat.recharge_restante("coup_brutal"))
	_s_equiper({"bouclier": ""})


func _jamais_gaspillee() -> void:
	print("\n-- Elle n'est pas gaspillée --")
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ""})
	var refus := {}
	# Baiser de dragon : resté en recharge après avoir rangé le bâton.
	for cas in ["rien", "parade", "geant", "coup_simple", "baiser_dragon"]:
		await _preparer()
		if cas != "rien":
			_combat._recharges[cas] = 0.5
		refus["%s en recharge" % cas] = [_boire(), _dernier_message()]
	_verifier(refus.values().all(func(x: Array) -> bool: return x == [false, "Tes sorts sont prêts et ton mana est plein"]), "mana plein, elle reste dans le sac %s" % [refus])
	await _preparer()
	_donnees.personnage.modifier_mana(-50)
	_verifier(_boire(), "sorts prêts mais mana entamé : elle se boit, comme avant")
	await _preparer()
	_combat._recharges["charge"] = 5.0
	_donnees.personnage.modifier_pv(-999999)
	_verifier(not _boire(), "mort, il ne boit pas")
	await _revenir()


# Une potion par seconde (sans les 20 s d'attente), touche 5 martelée : la protection
# doit durer et revenir comme s'il n'en buvait aucune.
func _les_protections_se_paient() -> void:
	print("\n-- Boire sans arrêt ne rend pas la touche 5 --")
	_donnees.personnage.invulnerable = true
	for cas in [["cuirasse", "ecu", 4.0 + 36.0], ["cuirasse", "bouclier_rond", 28.0], ["cuirasse", "", 2.0 + 36.0], ["cuirasse", ANNEAU, 2.0 + 27.0], ["cape_elfe", "", 30.0], ["cape_elfe", ANNEAU, 21.0],
			["robe_magicien", "", 30.0], ["robe_magicien", ANNEAU, 22.5], ["robe_magicien:legendaire", ANNEAU, 19.125]]:
		_s_equiper({"arme": "epee", "torse": cas[0], "bouclier": cas[1]})
		await _preparer()
		_donnees.inventaire.ajouter(POTION, 60)
		var bues := 0
		var protege := 0
		var departs := []
		for image in 2700:
			if _combat.lancer_case(4):
				departs.append(image / 60.0)
				if departs.size() == 2:
					break
			if image % 60 == 30:  # une première fois en pleine protection
				_combat._recharges[_barre()[2]] = 5.0
				bues += int(_boire())
			await physics_frame
			protege += int(_combat.bouclier_leve() or _pouvoirs.protege())
		var retour: float = departs[1] - departs[0] if departs.size() == 2 else INF
		_verifier(bues >= 18 and absf(retour - cas[2]) < 0.1, "%s, %s : %s revient en %.1f s malgré %d potions, protégé %.1f s" % [cas[0], cas[1] if cas[1] != "" else "rien en main gauche", _barre()[4], retour, bues, protege / 60.0])
		_combat.interrompre()
		_combat._baisser_le_bouclier()
	_donnees.personnage.invulnerable = false


func _vingt_secondes_entre_deux() -> void:
	print("\n-- 20 secondes entre deux potions de mana --")
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ""})
	await _preparer()
	var p: Personnage = _donnees.personnage
	_combat._recharges["charge"] = 100.0
	_verifier(_boire() and _combat.recharge_restante("charge") == 0.0, "la première se boit")
	_combat._recharges["charge"] = 100.0
	_verifier(not _reboire() and _combat.recharge_restante("charge") == 100.0 and _dernier_message() == "Prochaine potion de mana dans 20 s",
		"trop tôt : elle reste dans le sac, « %s »" % _dernier_message())
	_donnees.inventaire.ajouter("potion_vie", 5)
	var vies := []
	for i in 2:
		p.definir_pv(1)
		_butin.utiliser("potion_vie")
		vies.append(p.obtenir_pv() > 1)
	_verifier(vies == [true, true] and absf(_donnees.attente_de(Catalogue.obtenir_objet(POTION)).x - 20.0) < 0.1, "deux potions de vie de suite pendant ce temps, sans toucher à l'attente %s" % [vies])
	_donnees.attentes.clear()
	p.definir_pv(1)
	_butin.utiliser("potion_vie")
	_verifier(_reboire(), "une potion de vie ne fait pas attendre celle de mana")

	# Entre deux potions, la touche martelée.
	var temps := {}
	for cas in ["sans anneau", "anneau orange et cape", "tenue, arme et anneau changés sans arrêt"]:
		_s_equiper({"arme": "epee", "torse": "cape_elfe", "bouclier": ANNEAU if "cape" in cas else ""})
		await _preparer()
		p.modifier_mana(-50)
		temps[cas] = INF
		for image: int in range(1, 1500) if _boire() else []:
			if "changés" in cas and image % 30 == 0:
				var tour := image / 30
				_s_equiper({"arme": ["epee", "arc", "baton"][tour % 3], "torse": TENUES[tour % TENUES.size()], "bouclier": ["", ANNEAU][tour % 2]})
			p.modifier_mana(-50)  # toujours une raison de boire
			await process_frame
			if _reboire():
				temps[cas] = image / 60.0
				break
	_verifier(temps.values().all(func(t: float) -> bool: return absf(t - 20.0) < 0.1), "la suivante part après %s" % [temps])


func _l_attente_a_l_ecran() -> void:
	print("\n-- L'attente se voit sur la case --")
	_s_equiper({"arme": "epee", "torse": "cuirasse", "bouclier": ""})
	await _preparer()
	_donnees.inventaire.ajouter("potion_vie", 1)
	_donnees.poser_dans_barre(0, "potion_vie")
	_donnees.poser_dans_barre(1, POTION)
	_combat._recharges["charge"] = 100.0
	_boire()
	for i in 3:
		await process_frame
	var hud: CanvasLayer = current_scene.get_node("Hud")
	var voiles := []
	for case in 2:
		var voile: Control = hud._barre_objets.get_child(case)._image.get_node_or_null("Voile")
		voiles.append([voile.etiquette.text, voile.ratio > 0.98] if voile != null and voile.visible else [])
	_verifier(voiles == [[], ["20s", true]], "rien sur la potion de vie, « 20s » sur celle de mana %s" % [voiles])
	_donnees.attentes[POTION] = 5.0
	for i in 2:
		await process_frame
	var voile: Control = hud._barre_objets.get_child(1)._image.get_node("Voile")
	_verifier(voile.etiquette.text == "5s" and absf(voile.ratio - 0.25) < 0.01, "à 5 s : « %s », %.2f du voile" % [voile.etiquette.text, voile.ratio])
	_donnees.attentes.clear()
	for i in 2:
		await process_frame
	_verifier(not voile.visible, "prête : plus de voile")


func _rien_ne_l_efface() -> void:
	print("\n-- Mourir ou quitter la partie ne la remet pas à zéro --")
	await _preparer()
	_donnees.attentes[POTION] = 1000.0  # plus que la scène de mort
	var debut := Engine.get_process_frames()
	_donnees.personnage.modifier_pv(-999999)
	await _revenir()
	var ecoule := (Engine.get_process_frames() - debut) / 60.0
	var reste: float = _donnees.attentes.get(POTION, 0.0)
	_verifier(_donnees.personnage.est_vivant() and reste >= 1000.0 - ecoule - 0.1 and reste < 1000.0, "mort et revenu en %.1f s : il reste %.1f s sur 1000" % [ecoule, reste])

	var sauvegarde: Node = root.get_node("Sauvegarde")
	var avant: String = sauvegarde.chemin
	sauvegarde.chemin = "user://test_recharges.json"
	var lus := {}
	for cas in [["12 s", {POTION: 12.0}, {POTION: 12.0}], ["aucune", {}, {}], ["abîmée", {POTION: 900.0, "potion_vie": 9.0, "inconnue": 9.0}, {POTION: 20.0}], ["négative", {POTION: -3.0}, {}]]:
		_donnees.attentes = cas[1]
		var ecrite: bool = sauvegarde.sauvegarder(PLAINE, _donnees)
		_donnees.reinitialiser()
		var vide: bool = _donnees.attentes.is_empty()
		lus[cas[0]] = ecrite and vide and sauvegarde.charger(_donnees)["reussite"] and _donnees.attentes == cas[2]
	_donnees.attentes = {POTION: 7.0}
	_donnees.relire_donnees()
	lus["réglages relus"] = _donnees.attentes == {POTION: 7.0}
	for fichier in [sauvegarde.chemin, sauvegarde.chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = avant
	_donnees.attentes = {}
	_verifier(lus.values().all(func(bon: bool) -> bool: return bon), "partie quittée puis reprise : l'attente revient telle quelle, 20 s au plus %s" % [lus])


func _ce_que_dit_la_potion() -> void:
	print("\n-- Ce que dit la potion --")
	var objet := Catalogue.obtenir_objet(POTION)
	var detail: String = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)._detail(objet)
	_verifier(objet["description"] == "Fait revenir tous tes sorts d'un coup, sauf la touche 5 et le coup ultime. Rend aussi 600 points de mana.", "description : « %s »" % objet["description"])
	_verifier(detail == "Tous tes sorts reviennent d'un coup,\nsauf la touche 5 et le coup ultime\nRend 600 de mana\nUne seule toutes les 20 s\nClic droit : boire", "info-bulle : « %s »" % detail.replace("\n", " / "))


func _la_potion_des_autres_cartes() -> void:
	print("\n-- Sur les autres cartes, rien ne change --")
	for carte in ["essai", "jeu"]:
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		await process_frame
		await process_frame
		while current_scene == null or not current_scene.has_node("ButinJoueur"):
			await process_frame
		await _temps(1.0)
		_butin = current_scene.get_node("ButinJoueur")
		_joueur = current_scene.get_node("Player")
		_combat = _joueur.get_node("CombatJoueur")
		_donnees.personnage.restaurer_tout()
		_combat._recharges["coup_puissant"] = 4.0
		var refusee := not _boire()
		_verifier(refusee and _dernier_message() == "Déjà au maximum" and _combat.recharge_restante("coup_puissant") > 3.0
			and "sorts" not in Catalogue.obtenir_objet(POTION)["description"], "%s : mana plein, elle se refuse ; « %s »" % [carte, Catalogue.obtenir_objet(POTION)["description"]])
		_donnees.personnage.modifier_mana(-1000)
		var commune: float = Catalogue.reglages_butin()["attente_potion_s"]
		_verifier(_reboire() and _donnees.attentes.is_empty() and _donnees.attente_potion == commune and not _donnees.vers_dictionnaire().has("attentes"), "%s : mana entamé, elle se boit, avec l'attente d'avant (%d s)" % [carte, commune])
