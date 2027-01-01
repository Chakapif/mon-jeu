extends SceneTree
## =============================================================================
## test_reference_equipement.gd — Pour quel équipement un ennemi est réglé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reference_equipement.gd
## Règle de l'utilisateur : un ennemi normal est réglé pour un héros de ce niveau
## en équipement complet peu commun, un boss pour un rare, le Sorcier pour un
## épique (data/regle_degats.json, « equipement_de_reference »). Affiche le tableau
## des durées de combat, par niveau et par qualité.
## Ce système est réservé à la carte d'essai : la carte de jeu et une carte qui
## reprend les réglages d'essai (Jeanzantest) gardent leurs vies et leurs coups.

const Regle := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const NIVEAUX := [10, 30, 60]
const RARETES := ["commun", "peu_commun", "rare", "epique", "legendaire"]

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_verifier(Regle.reference_active(), "carte d'essai : les ennemis sont réglés pour un équipement donné")
	_table()
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _images(20)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_perso = root.get_node("Joueur").personnage
	# Le héros est né avant le choix de la carte d'essai : il prend la barre de sa
	# classe d'essai, comme au chargement d'une partie.
	_perso.apprendre_capacites_de_classe()
	for niveau: int in NIVEAUX:
		_perso.perdre_les_niveaux()
		_perso.gagner_niveaux(niveau - 1)
		await _un_niveau(niveau)
	await _ailleurs()
	await _essai_sans_reference()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _table() -> void:
	print("\n-- Une rareté par ennemi --")
	for cas in [["squelette_guerrier", "peu_commun"], ["squelette_mage_feu", "peu_commun"], ["gardien_ogre", "rare"],
			["dragon_boss", "rare"]]:
		var pnj := Catalogue.obtenir_pnj(cas[0])
		_verifier(Regle.rarete_de_reference(pnj["id"], pnj["famille"]) == cas[1], "%s : %s" % [pnj["nom"], cas[1]])
	_verifier(Regle.rarete_de_reference("dragon_volant", "dragon") == "rare", "dragon vert : rare")
	_verifier(Regle.rarete_de_reference("esprit_du_vent", "miniboss") == "rare"
		and Regle.rarete_de_reference("sorcier") == "epique", "miniboss : rare ; Sorcier : épique")
	var part := Regle.avant_armure(0.43, "rare")
	_verifier(part < 1.0 and part > 0.43, "sans armure, un coup annoncé 1,6 s laisse vivant (%.0f %% de la vie)" % (part * 100.0))


# Un objet de cette rareté à chaque emplacement : la protection la plus forte, et
# aux emplacements sans armure celui qui donne le plus de vie. Comme en jeu, tout a la
# tendance de son arme (sans les caractéristiques, elle ne change rien).
func _tout_equiper(rarete: String, niveau: int) -> void:
	for emplacement in Catalogue.lister_emplacements():
		if rarete == "":
			_perso.equipement.retirer_objet(emplacement["id"])
			continue
		var mieux := {}
		for objet in Catalogue.filtrer_objets(func(o) -> bool: return o["emplacement"] == emplacement["accepte"]):
			if mieux.is_empty() or objet["armure"] + objet["pv_max"] > mieux["armure"] + mieux["pv_max"]:
				mieux = objet
		if emplacement["id"] == "arme":
			mieux = Catalogue.obtenir_objet("epee")
		_perso.equipement.equiper_objet(emplacement["id"],
			Butin.cle(mieux["id"], rarete, niveau, Caracteristiques.de_l_arme("epee")))


func _un_niveau(niveau: int) -> void:
	print("\n-- Niveau %d --" % niveau)
	var guerrier := await _squelette("squelette_guerrier")
	var hache := await _squelette("squelette_hache")
	var vies := {}
	var lignes := PackedStringArray()
	var durees := []
	for rarete: String in [""] + RARETES:
		_tout_equiper(rarete, niveau)
		await _images(3)
		var cethiel := VieSelonNiveau.vie_pour(_joueur, VieSelonNiveau.reglage("cethiel_duree_s"),
			Regle.rarete_de_reference("dragon_boss", "dragon"))
		var vert := VieSelonNiveau.vie_dragon(_joueur, Regle.rarete_de_reference("dragon_volant", "dragon"))
		vies[[guerrier.pv_max, hache.pv_max, cethiel, vert]] = true
		if rarete != "":
			# Son équipement entier, compté comme si l'arme faisait tout : voir arme_de_reference().
			var tout_compris := (_facteur() - Regle.facteur_du_niveau(niveau)) * Regle.reglage("budget_par_seconde")
			_verifier(absf(tout_compris - Regle.arme_de_reference(rarete, niveau)) <= 0.5
				and absf(_perso.reduction_armure() - Regle.armure_de_reference(rarete)) < 0.01,
				"%s : la référence est bien ce que donne l'équipement complet (arme %d, armure %.0f %%)" % [
					rarete, tout_compris, _perso.reduction_armure() * 100.0])
		var ligne := {"rarete": rarete, "guerrier": guerrier.pv_max / _par_seconde(), "hache": hache.pv_max / _par_seconde(),
			"cethiel": cethiel / _contre_un_boss(), "vert": vert / _en_vol(), "survie": _survie(guerrier)}
		durees.append(ligne)
		if rarete == "peu_commun":
			_part_retiree("squelette guerrier", _un_coup(guerrier), Regle.part_reguliere(guerrier.cadence_attaque))
			_part_retiree("gros coup annoncé du porteur de hache", _un_gros_coup(hache), hache.donnees["geste_annonce"]["degats_part"])
		if rarete == "rare":
			_part_retiree("griffe de Cethiel", _une_griffe(), AutoAttaque.part())
			_verifier(absf(ligne["cethiel"] - 120.0) <= 1.0 and absf(ligne["vert"] - 30.0) <= 0.5,
				"en rare : Cethiel %.0f s, dragon vert %.1f vols" % [ligne["cethiel"], ligne["vert"] / 10.0])
		lignes.append("| %s | %.1f s | %.1f s | %.0f s | %.1f vols | %.0f s |" % [rarete if rarete != "" else "rien", ligne["guerrier"],
			ligne["hache"], ligne["cethiel"], ligne["vert"] / 10.0, ligne["survie"]])
	_verifier(vies.size() == 1, "changer d'équipement ne change la vie d'aucun ennemi : guerrier %d, hache %d, Cethiel %d, dragon vert %d" % vies.keys()[0])
	var mieux := true
	for i in range(1, durees.size()):
		for quoi in ["guerrier", "hache", "cethiel", "vert"]:
			mieux = mieux and durees[i][quoi] < durees[i - 1][quoi]
		mieux = mieux and durees[i]["survie"] > durees[i - 1]["survie"]
	_verifier(mieux, "mieux équipé : chaque combat est plus court, et on tient plus longtemps")
	print("| Équipement | Guerrier | Porteur de hache | Cethiel | Dragon vert | Survie, 4 guerriers |\n|---|---|---|---|---|---|")
	print("\n".join(lignes))
	_coups_pour_tuer(niveau)
	guerrier.free()
	hache.free()


# Avec ce qu'il porte maintenant : combien de fois lancer la même attaque.
func _coups_pour_tuer(niveau: int) -> void:
	print("| En légendaire, coups pour tuer | Vie | Boule de feu | Foudre | Tir puissant | Tir automatique |\n|---|---|---|---|---|---|")
	for id in ["squelette_bretteur", "squelette_arbaletrier", "squelette_mage_feu", "squelette_guerrier",
			"squelette_hache_bouclier", "squelette_hache"]:
		var pnj := Catalogue.obtenir_pnj(id)
		var vie := roundi(Regle.vie(pnj["tient_s"], niveau, Regle.rarete_de_reference(id, pnj["famille"])))
		var coups := ["boule_de_feu", "foudre", "tir_puissant"].map(func(sort) -> float:
			return _coup(int(Catalogue.obtenir_capacite(sort)["degats"]), Catalogue.obtenir_capacite(sort)))
		coups.append(_coup(int(Catalogue.reglage("auto_attaque_degats_distance"))))
		print("| %s | %d | %s |" % [pnj["nom"], vie, " | ".join(PackedStringArray(
			coups.map(func(coup) -> String: return str(ceili(vie / coup)))))])


func _squelette(id: String) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	ennemi.global_position = _joueur.global_position + Vector3(1.0, 0.0, 0.0)
	ennemi._joueur = _joueur
	await _images(1)
	return ennemi


# Un vrai coup de cette attaque (« {} » : l'arme), critiques et hâte comptés en moyenne.
func _coup(base: int, attaque := {}) -> float:
	var coup := float(_perso.degats_de(base, _perso.bonus_de_degats(), _perso.caracteristique_de(attaque)))
	if not Caracteristiques.actif():
		return coup
	return coup * (1.0 + _perso.caracteristique(Caracteristiques.CRITIQUE)
		* (float(Caracteristiques.reglage("critique_multiplie")) - 1.0)) * (1.0 + _perso.hate())


# Par combien il multiplie la base d'un coup de son arme. Sans l'arrondi d'un petit coup.
func _facteur() -> float:
	return _coup(1000000) / 1000000.0


# Au rythme de l'arc, sur une cible : la touche 1 dès qu'elle est prête et l'arme qui tire seule.
func _par_seconde() -> float:
	var tir := Catalogue.obtenir_capacite("tir_puissant")
	return _coup(int(tir["degats"])) / float(tir["delai_recharge"]) \
		+ _coup(int(Catalogue.reglage("auto_attaque_degats_distance"))) / Catalogue.reglage("auto_attaque_intervalle_distance_s")


# Le joueur moyen de vie_selon_niveau.gd et ses quatre sorts (sans points de talent, un
# héros en connaît moins), avec l'arme vraiment portée.
func _contre_un_boss() -> float:
	var duree := VieSelonNiveau.reglage("cethiel_duree_s")
	var contact := VieSelonNiveau.reglage("part_contact")
	var degats := _portes(duree, contact)
	return (VieSelonNiveau.reglage("part_reelle") * degats.x + contact * degats.y) / duree


func _en_vol() -> float:
	var duree := VieSelonNiveau.reglage("dragon_vol_s")
	var contact := VieSelonNiveau.reglage("part_contact_en_vol")
	var degats := _portes(duree, contact)
	return (VieSelonNiveau.reglage("dragon_part_du_vol") * degats.x + contact * degats.y) / duree


func _portes(duree: float, contact: float) -> Vector2:
	var fiches := []
	for id: String in VieSelonNiveau._reglages()["barre_de_reference"]:
		var fiche := Catalogue.obtenir_capacite(id).duplicate()
		if fiche.has("degats"):
			fiche["degats"] = _coup(int(fiche["degats"]), fiche)
			fiches.append(fiche)
	var auto := int(_coup(int(Catalogue.reglage("auto_attaque_degats"))))
	var intervalle := Catalogue.reglage("auto_attaque_intervalle_s")
	var compte := {}
	var barre := VieSelonNiveau.enchainer(fiches, duree, compte, contact * auto / intervalle)
	return Vector2(barre, VieSelonNiveau.auto_attaques(auto, intervalle, duree - compte.get("incantation_s", 0.0)))


# --- Ce que retirent leurs coups ------------------------------------------------

func _un_coup(ennemi: CharacterBody3D) -> float:
	_perso.restaurer_tout()
	ennemi._impact_dans = 0.0
	ennemi._attaquer(0.1, Vector3.LEFT, true)
	return float(_perso.obtenir_pv_max() - _perso.obtenir_pv())


func _un_gros_coup(ennemi: CharacterBody3D) -> float:
	_perso.restaurer_tout()
	var geste := ennemi.get_node("CoupAnnonce")
	geste._annoncer()
	geste.centre = _joueur.global_position
	geste.annonce = 0.0
	geste._abattre()
	return float(_perso.obtenir_pv_max() - _perso.obtenir_pv())


func _une_griffe() -> float:
	_perso.restaurer_tout()
	AutoAttaque.frapper(_joueur, Regle.rarete_de_reference("dragon_boss", "dragon"))
	return float(_perso.obtenir_pv_max() - _perso.obtenir_pv())


func _part_retiree(nom: String, perdus: float, voulue: float) -> void:
	var part := perdus / _perso.pv_max_sans_equipement()
	_verifier(absf(part - voulue) < 0.001, "%s : avec l'équipement de référence, un vrai coup retire %.2f %% de la vie (voulu %.2f %%)" % [
		nom, part * 100.0, voulue * 100.0])


# Un héros immobile et quatre guerriers : un vrai coup, répété à leur cadence.
func _survie(guerrier: CharacterBody3D) -> float:
	return _perso.obtenir_pv_max() / (4.0 * _un_coup(guerrier) / guerrier.cadence_attaque)


# --- Les autres cartes ----------------------------------------------------------

func _ailleurs() -> void:
	print("\n-- Une carte qui reprend les réglages de la carte d'essai : rien ne change --")
	CarteHeritiere.preparer()
	_verifier(Regle.active() and Regle.vie_active() and not Regle.reference_active()
		and Regle.rarete_de_reference("dragon_boss", "dragon") == "", "elle a la règle des dégâts, pas l'équipement de référence")
	for niveau: int in NIVEAUX:
		_perso.perdre_les_niveaux()
		_perso.gagner_niveaux(niveau - 1)
		await _comme_avant(niveau)
	await _vague_comme_avant()
	_tout_equiper("", 60)
	var hache := await _squelette("squelette_hache")
	_verifier(not hache.has_node("CoupAnnonce"), "pas de gros coup annoncé : il est réservé à la carte d'essai")
	hache.free()
	_verifier([0.02, 0.24, 0.43, 0.95, 1.5].all(func(part: float) -> bool: return Regle.avant_armure(part, "") == part),
		"un coup de boss, de gardien ou de dragon garde sa part écrite")
	await _images(3)
	print("\n-- La carte de jeu : rien ne change --")
	Catalogue.choisir_reglages("")
	_verifier(not Regle.reference_active() and Regle.avant_armure(0.02, "rare") == 0.02, "ni règle, ni équipement de référence")
	for id in ["squelette_guerrier", "squelette_hache"]:
		var ennemi := await _squelette(id)
		var fiche := Catalogue.obtenir_pnj(id)
		_verifier(ennemi.pv_max == int(fiche["points_de_vie"]) and ennemi._degats_du_coup() == int(fiche["degats"]),
			"%s : %d PV, un coup de %d, comme sa fiche" % [fiche["nom"], ennemi.pv_max, ennemi._degats_du_coup()])
		ennemi.free()
	CarteHeritiere.ranger()
	Catalogue.choisir_reglages("essai")


# Les formules d'avant l'équipement de référence, écrites ici une seconde fois : la
# vie d'un squelette suit le niveau du héros, celle d'un boss aussi son arme, et
# aucun coup ne compte l'armure.
func _comme_avant(niveau: int) -> void:
	var cethiels := []
	for rarete: String in ["", "legendaire"]:
		_tout_equiper(rarete, niveau)
		await _images(3)
		var porte := "sans équipement" if rarete == "" else "en légendaire"
		var guerrier := await _squelette("squelette_guerrier")
		var vie := roundi(float(guerrier.donnees["tient_s"]) * 80.0 * _perso.facteur_de_degats())
		var coup: int = _perso.degats_subis(guerrier.degats)
		_verifier(guerrier.pv_max == vie and guerrier._degats_du_coup() == coup,
			"niveau %d, %s : guerrier %d PV (avant : %d), un coup de %d (avant : %d)" % [
				niveau, porte, guerrier.pv_max, vie, guerrier._degats_du_coup(), coup])
		guerrier.free()
		_perso.restaurer_tout()
		var griffe := AutoAttaque.frapper(_joueur, Regle.rarete_de_reference("dragon_boss", "dragon"))
		var griffe_avant := roundi(_perso.pv_max_sans_equipement() * AutoAttaque.part())
		_perso.restaurer_tout()
		var cethiel := VieSelonNiveau.vie_pour(_joueur, VieSelonNiveau.reglage("cethiel_duree_s"), "")
		var cethiel_avant := _contre_un_boss() * VieSelonNiveau.reglage("cethiel_duree_s")
		var vert := VieSelonNiveau.vie_dragon(_joueur, "")
		var vert_avant := 3.0 * _en_vol() * VieSelonNiveau.reglage("dragon_vol_s")
		_verifier(griffe == griffe_avant and absf(cethiel - cethiel_avant) <= 1.0 and absf(vert - vert_avant) <= 1.0,
			"niveau %d, %s : Cethiel %d PV (avant : %.0f), sa griffe %d (avant : %d), dragon vert %d PV (avant : %.0f)" % [
				niveau, porte, cethiel, cethiel_avant, griffe, griffe_avant, vert, vert_avant])
		cethiels.append(cethiel)
	_verifier(cethiels[1] > cethiels[0], "niveau %d : la vie de Cethiel suit encore l'arme portée (%d, puis %d)" % [
		niveau, cethiels[0], cethiels[1]])


# Sur la carte d'essai, l'équipement de référence éteint : le gros coup annoncé (système
# « controles ») retire la part écrite, sans la force en plus d'une vague.
func _essai_sans_reference() -> void:
	print("\n-- La carte d'essai, l'équipement de référence éteint --")
	Catalogue.forcer_systeme(Regle.SYSTEME_REFERENCE, false)
	var hache := await _squelette("squelette_hache")
	hache.force = 1.4
	var perdus := _un_gros_coup(hache)
	var voulu := roundi(_perso.pv_max_sans_equipement() * float(hache.donnees["geste_annonce"]["degats_part"]))
	_verifier(perdus == float(voulu), "le gros coup d'une vague retire %d (avant : %d)" % [perdus, voulu])
	hache.free()
	Catalogue.forcer_systeme(Regle.SYSTEME_REFERENCE, true)


# Dans une vague, chaque squelette frappe à pleine force, comme avant.
func _vague_comme_avant() -> void:
	var vagues := get_first_node_in_group("vagues")
	vagues.lancer(1)
	for i in 600:
		await physics_frame
		if not vagues.ennemis_vivants().is_empty():
			break
	var vivants: Array = vagues.ennemis_vivants()
	_verifier(not vivants.is_empty() and vivants.all(func(e) -> bool: return e.part_du_coup == 1.0),
		"vague : %d squelette(s), à pleine force (sur la carte d'essai : %.0f %%)" % [
			vivants.size(), float(Catalogue.reglages_vagues()["part_du_coup"]) * 100.0])
	vagues.arreter()
	await _images(10)
