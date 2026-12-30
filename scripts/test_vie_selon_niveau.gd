extends SceneTree
## =============================================================================
## test_vie_selon_niveau.gd — Cethiel dure deux minutes, le dragon vert trois vols
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vie_selon_niveau.gd
##
## Calcul sur les données de la carte d'essai, aux niveaux 1, 10, 30 et 60.

const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Cible := preload("res://scripts/dragon_cible.gd")
const Butin := preload("res://scripts/butin.gd")
const NIVEAUX := [1, 10, 30, 60]

var _echecs := 0


func _initialize() -> void:
	var capacites := {}
	for fichier in ["res://scripts/bdd/data/capacites.json", "res://scripts/bdd/data/essai/capacites.json"]:
		for fiche in _lire(fichier):
			capacites.get_or_add(fiche["id"], {}).merge(fiche, true)
	var par_niveau := 0.1
	for classe in _lire("res://scripts/bdd/data/essai/classes.json"):
		par_niveau = classe.get("gain_degats_par_niveau", par_niveau)
	var dragon: Dictionary = _lire("res://scripts/bdd/data/dragon_combat.json")
	var au_sol_s: float = _lire("res://scripts/bdd/data/dragon_attaques.json")["pique"]["au_sol_s"]
	var part := VieSelonNiveau.reglage("part_reelle")
	for niveau in NIVEAUX:
		var fiches: Array = []
		for fiche in capacites.values():
			if fiche.has("degats"):
				var copie: Dictionary = fiche.duplicate()
				copie["degats"] = roundi(fiche["degats"] * (1.0 + par_niveau * (niveau - 1)))
				fiches.append(copie)
		var contact := VieSelonNiveau.reglage("part_contact")
		var possible := _possible(fiches, 120.0, contact)
		var deux_minutes := part * possible.x + contact * possible.y
		var pv := roundi(deux_minutes)
		var duree := pv / (deux_minutes / 120.0)
		_verifier(duree >= 105.0 and duree <= 135.0,
				"niveau %d : Cethiel %d PV, %.0f s à chaque combat" % [niveau, pv, duree])
		var en_vol := VieSelonNiveau.reglage("part_contact_en_vol")
		var degats := _possible(fiches, VieSelonNiveau.reglage("dragon_vol_s"), en_vol)
		var vol := degats.x + en_vol * degats.y
		var a_70 := VieSelonNiveau.reglage("dragon_part_du_vol") * degats.x + en_vol * degats.y
		var vie := roundi(3.0 * a_70)
		var vols := _vols(dragon, vie, vol, 0, 0.0)
		var a_la_part := _vols(dragon, vie, a_70 + 1.0, 0, 0.0)
		_verifier(vols == 3 and a_la_part == 3,
				"niveau %d : dragon %d PV, 3 vols à 70 %% (%d) comme à 100 %% (%d), sans coup au sol"
				% [niveau, vie, a_la_part, vols])
		# Un piqué toutes les 10 s, sur la montée (105 s) et le combat au sol.
		var sol := _possible(fiches, au_sol_s, contact)
		var coup := part * sol.x + contact * sol.y
		for cas in [["sans coup au sol", 0], ["avec les piqués", int((105.0 + 120.0) / 10.0)]]:
			vols = _vols(dragon, vie, part * degats.x + en_vol * degats.y, cas[1], coup)
			# Une montée par vol, et Cethiel à relever avant chacun.
			print("niveau %d, joueur à %d %%, %s : %d vols, environ %.0f min"
					% [niveau, roundi(part * 100.0), cas[0], vols, vols * (120.0 + 105.0 + 30.0) / 60.0])
			_verifier(vols >= 3, "niveau %d : jamais moins de trois vols" % niveau)
	_tester_auto_comptee.call_deferred()


# x : la barre ; y : l'auto-attaque au contact permanent, quand son système est
# allumé sur la carte d'essai.
func _possible(fiches: Array, duree: float, contact: float) -> Vector2:
	var systemes: Dictionary = _lire("res://scripts/bdd/data/essai/systemes.json")
	var degats := 0.0
	var intervalle := 1.0
	if systemes.get(VieSelonNiveau.SYSTEME_AUTO, false):
		var reglages: Dictionary = _lire("res://scripts/bdd/data/reglages.json")
		reglages.merge(_lire("res://scripts/bdd/data/essai/reglages.json"), true)
		degats = reglages["auto_attaque_degats"]
		intervalle = reglages["auto_attaque_intervalle_s"]
	var compte := {}
	var total := VieSelonNiveau.enchainer(fiches, duree, compte, contact * degats / intervalle)
	return Vector2(total, VieSelonNiveau.auto_attaques(int(degats), intervalle,
			duree - compte.get("incantation_s", 0.0)))


# La vraie fonction, sur la carte d'essai : l'auto-attaque allumée doit changer
# la vie calculée.
func _tester_auto_comptee() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	for i in 10:
		await physics_frame
	var joueur: Node = scene.get_node("Player")
	var avec := VieSelonNiveau.vie_pour(joueur, 120.0, "rare")
	Catalogue._systemes[VieSelonNiveau.SYSTEME_AUTO] = false
	var sans := VieSelonNiveau.vie_pour(joueur, 120.0, "rare")
	Catalogue._systemes[VieSelonNiveau.SYSTEME_AUTO] = true
	_verifier(avec > sans, "l'auto-attaque allumée compte : %d PV contre %d sans elle" % [avec, sans])
	var perso: Personnage = root.get_node("Joueur").personnage
	for niveau in NIVEAUX:
		perso.gagner_niveaux(niveau - perso.obtenir_niveau())
		perso.equipement.equiper_objet("arme", Butin.cle("epee", "rare", niveau, "force"))
		var pv := VieSelonNiveau.vie_pour(joueur, 120.0, "rare")
		var duree := _combattre(joueur, pv)
		_verifier(duree >= 110.0 and duree <= 130.0,
				"niveau %d : combat simulé, Cethiel (%d PV) tombe en %.0f s" % [niveau, pv, duree])
	_tester_barre_sans_effet(joueur, perso)
	_tester_boss_blesses(scene, perso)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ranger ou vider sa barre avant un boss ne doit pas l'affaiblir.
func _tester_barre_sans_effet(joueur: Node, perso: Personnage) -> void:
	var cethiel := VieSelonNiveau.vie_pour(joueur, 120.0, "rare")
	var dragon := VieSelonNiveau.vie_dragon(joueur, "rare")
	var barre := perso.sorts.obtenir_barre()
	perso.sorts.deplacer_dans_barre(0, barre[5])
	var rangee := VieSelonNiveau.vie_pour(joueur, 120.0, "rare")
	for i in barre.size():
		perso.sorts.retirer_de_la_barre(i)
	_verifier(rangee == cethiel and VieSelonNiveau.vie_pour(joueur, 120.0, "rare") == cethiel
			and VieSelonNiveau.vie_dragon(joueur, "rare") == dragon,
			"barre rangée ou vide : Cethiel garde %d PV (%d, %d), le dragon %d (%d)" % [cethiel, rangee,
			VieSelonNiveau.vie_pour(joueur, 120.0, "rare"), dragon, VieSelonNiveau.vie_dragon(joueur, "rare")])
	for i in barre.size():
		perso.sorts.placer_dans_barre(i, barre[i])


# Boss blessés à 40 % : ils y restent quand le héros gagne des niveaux. La vie du
# dragon volant suit ; celle de Cethiel est fixée à son arrivée.
func _tester_boss_blesses(scene: Node, perso: Personnage) -> void:
	var vol: Node = scene.get_node("Essais/DragonVolant/Combat")
	var evenement := get_first_node_in_group("evenement_manche")
	var cethiel: Node3D = evenement._corps_du_boss()
	perso.perdre_les_niveaux()
	vol._regler_la_vie()
	evenement._regler_la_vie(cethiel)
	for boss: Node3D in [vol.cible, cethiel]:
		var vie: Personnage = boss.personnage
		var au_depart := vie.obtenir_pv_max()
		vie.definir_pv(roundi(au_depart * 0.4))
		var ecart := 0.0
		for niveau in Catalogue.niveau_max() - 1:
			perso.gagner_niveaux(1)
			vol._regler_la_vie()  # à chaque image, en jeu
			ecart = maxf(ecart, absf(vie.obtenir_pv() / float(vie.obtenir_pv_max()) - 0.4))
		_verifier(ecart < 0.01 and (vie.obtenir_pv_max() > au_depart) == (boss == vol.cible),
				"%s : de %d à %d PV en %d niveaux, il reste à 40 %% (au pire %.1f point d'écart)" % [
				vie.obtenir_nom(), au_depart, vie.obtenir_pv_max(), Catalogue.niveau_max() - 1, ecart * 100.0])
		perso.perdre_les_niveaux()
		vol._regler_la_vie()


# Secondes pour retirer « pv », pas à pas : la barre enchaînée (la capacité
# prête qui rend le plus par seconde de geste), à "part_reelle" de ses dégâts ;
# l'auto-attaque à son rythme, au contact "part_contact" de chaque tranche de
# 10 s, et jamais pendant une incantation.
func _combattre(joueur: Node, pv: int) -> float:
	var perso: Personnage = root.get_node("Joueur").personnage
	var bonus: int = joueur.get_node("CombatJoueur").bonus_degats
	var part := VieSelonNiveau.reglage("part_reelle")
	var contact := VieSelonNiveau.reglage("part_contact")
	var coup := perso.degats_de(int(Catalogue.reglage("auto_attaque_degats")), bonus, perso.caracteristique_de({}))
	var intervalle := Catalogue.reglage("auto_attaque_intervalle_s")
	var reste := float(pv)
	var temps := 0.0
	var geste := 0.0       # fin du geste en cours
	var incante := 0.0     # fin de l'incantation en cours
	var au_contact := 0.0  # temps passé au contact depuis le dernier coup
	var pret := {}
	const PAS := 0.05
	while reste > 0.0 and temps < 600.0:
		if temps >= geste - 0.001:
			var choix := {}
			var meilleur := 0.0
			for id in _lire(VieSelonNiveau.CHEMIN)["barre_de_reference"]:
				var fiche := VieSelonNiveau.fiche_de_reference(id)
				if not fiche.has("degats") or pret.get(id, 0.0) > temps + 0.001:
					continue
				var long := maxf(float(fiche.get("duree_action", 0.0))
						+ float(fiche.get("incantation_s", 0.0)), 0.1)
				var gain := perso.degats_de(int(fiche["degats"]), bonus, perso.caracteristique_de(fiche)) / long
				if gain > meilleur:
					meilleur = gain
					choix = fiche
			if not choix.is_empty():
				var cast := float(choix.get("incantation_s", 0.0))
				incante = temps + cast
				geste = temps + maxf(float(choix.get("duree_action", 0.0)) + cast, 0.1)
				pret[choix["id"]] = incante + float(choix.get("delai_recharge", 0.0))
				reste -= part * perso.degats_de(int(choix["degats"]), bonus, perso.caracteristique_de(choix))
		if temps >= incante - 0.001 and fmod(temps, 10.0) < 10.0 * contact:
			au_contact += PAS
			if au_contact >= intervalle - 0.001:
				au_contact = 0.0
				reste -= coup
		temps += PAS
	return temps


# Vols jusqu'à la mort : avant chacun, « piques » coups au sol de « coup » dégâts.
func _vols(dragon: Dictionary, vie: int, par_vol: float, piques: int, coup: float) -> int:
	var cible: CharacterBody3D = Cible.new({"points_de_vie": vie})
	cible.touchable = true
	var vols := 0
	while cible.personnage.obtenir_pv() > 0 and vols < 20:
		var sol: Array = dragon["paliers_au_sol_sixiemes"]
		cible.plancher = maxi(roundi(vie * float(sol[mini(vols, sol.size() - 1)]) / 6.0), 1)
		for i in piques:
			cible.subir_degats(roundi(coup))
		var air: Array = dragon["paliers_en_vol_sixiemes"]
		cible.plancher = roundi(vie * float(air[mini(vols, air.size() - 1)]) / 6.0)
		cible.subir_degats(roundi(par_vol))
		vols += 1
	cible.free()
	return vols


func _lire(chemin: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
