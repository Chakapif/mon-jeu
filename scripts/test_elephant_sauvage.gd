extends "res://scripts/test_elephant.gd"
## =============================================================================
## test_elephant_sauvage.gd — L'éléphant sauvage : son corps, et étourdi contre un mur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant_sauvage.gd
## Système « elephant_sauvage », carte d'essai seulement. Ses coups, sa vitesse et sa vie
## sont ceux de test_elephant.gd, rejoués ici avec le nouveau corps. Code 1 si échec.

const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const SAUVAGE := "elephant_sauvage"
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")


func _tout_tester() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	print("-- Ailleurs : son allure d'avant --")
	Catalogue.choisir_reglages("")
	_ailleurs("carte de jeu")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages("essai")
	_ailleurs("une carte qui reprend les réglages d'essai (Jeanzantest)")
	CarteHeritiere.ranger()

	print("-- Carte d'essai --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(Catalogue.systeme_actif(SAUVAGE), "allumé sur la carte d'essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_ouvrir_le_journal()
	await _ouvrir("essai")
	_tester_le_poste()
	_tester_ses_forces()
	_poser_la_dalle()
	await _tester_le_corps()
	await _tester_touche()
	await _tester_esquive()
	await _tester_sonne_contre_un_mur()
	await _tester_colle_au_mur()
	await _tester_coups()
	await _tester_mort()
	_fermer_le_journal()


func _ailleurs(carte: String) -> void:
	Catalogue.forcer_systeme(SAUVAGE, true)  # même de force
	var lui: CharacterBody3D = Apparition.creer(ID)
	root.add_child(lui)
	_verifier(not Catalogue.systeme_actif(SAUVAGE) and lui._vue == null
		and lui.chemin_modele == Catalogue.obtenir_pnj(ID)["modele"] and is_equal_approx(lui.reglages["sonne_s"]["mur"], 4.0)
		and is_equal_approx(lui._part_de_la_charge(), 0.4),
		"%s : ni son corps, ni son étourdissement, ni sa force ne changent" % carte)
	lui.charger(lui.avant(), 12.0)
	_verifier(lui._zone is MeshInstance3D and lui._zone.material_override.albedo_color.is_equal_approx(lui.ROUGE)
		and lui.find_children("CouloirDeCharge", "", true, false).is_empty(), "%s : sa charge garde son couloir" % carte)
	lui.free()


# Ni sa vie ni sa vitesse ne changent, et la zone reste la même.
func _tester_ses_forces() -> void:
	var avant: Dictionary = Catalogue.obtenir_pnj(ID)["elephant"]
	var cles: Array = avant["sauvage"].keys()
	cles.sort()
	_verifier(cles == ["charge", "equipage", "modele", "sonne_s"] and avant["sauvage"]["charge"].keys() == ["marge_mur_m", "degats_part_max"]
		and avant["sauvage"]["sonne_s"].keys() == ["mur"] and avant["sauvage"]["equipage"].keys() == ["places_m"],
		"seuls changent son corps, le plancher des archers, sa marge devant un mur, l'étourdissement contre lui et le plafond de sa charge")


func _tester_le_corps() -> void:
	print("-- Son corps --")
	_avec_ses_archers = true
	await _neuf(Vector3(0, 0, 45))
	_avec_ses_archers = false
	var squelette: Skeleton3D = _elephant.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.find_bone("Tete") >= 0 and squelette.find_bone(_elephant.OS_NACELLE) >= 0, "les os dont le jeu se sert")
	var archers: Array = _elephant.equipage.filter(func(a: Variant) -> bool: return is_instance_valid(a))
	var bas_du_bois := INF
	for maille: MeshInstance3D in _elephant.modele_racine.find_children("Nacelle*", "MeshInstance3D", true, false):
		var boite := maille.global_transform * maille.get_aabb()
		bas_du_bois = minf(bas_du_bois, boite.position.y)
	_verifier(not archers.is_empty() and archers.all(func(a: Node3D) -> bool:
		return absf(a.global_position.y - (bas_du_bois + 0.22)) < 0.15),
		"les archers sont debout sur le plancher de la tour : pieds à %s m, dessous à %.2f m" % [
			archers.map(func(a: Node3D) -> float: return snappedf(a.global_position.y - DALLE.y, 0.01)),
			bas_du_bois - DALLE.y])


func _tester_sonne_contre_un_mur() -> void:
	print("-- Sonné contre un mur --")
	var mur := _boite(DALLE + Vector3(0, 3, 20), Vector3(20, 6, 2))
	await _neuf(Vector3(0, 0, 14))
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	var pierre: float = mur.global_position.z - 1.0
	var couloir: EffetZone = _elephant._vue._couloir
	var bout: float = _elephant.global_position.z + _elephant._longueur + _elephant._museau()
	_verifier(couloir.jusqu_au_bord(Vector3(0, 0, pierre - 0.5 - _elephant.global_position.z)) > 0.0
		and couloir.jusqu_au_bord(Vector3(0, 0, pierre + 0.1 - _elephant.global_position.z)) < 0.0,
		"la terre se fend jusqu'au mur, pas derrière (sans mur : %.1f m de plus)" % (bout - pierre))
	_joueur.global_position += Vector3(8, 0, 0)
	await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
	var reste: float = pierre - _elephant.global_position.z - _elephant._butoir()
	_verifier(_fins == [["mur", mur]] and absf(reste) < 0.1, "arrêté un peu avant la pierre : %.2f m" % reste)
	_verifier(_elephant._etoiles == null and _elephant.find_children("Etoile*", "", true, false).is_empty(), "aucune étoile")
	var effets: Node3D = _elephant.get_node("Vue")._effets
	_verifier(effets.get_node("Crane/Eclats").emitting and effets.get_node("Crane/Poussiere").emitting,
		"la pierre et la poussière tombent de son crâne")
	var plus_loin := -INF
	var debut := Engine.get_physics_frames()
	var squelette: Skeleton3D = _elephant.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	while _elephant.charge == _elephant.Charge.SONNE and Engine.get_physics_frames() - debut < 60 * 9:
		var tete := squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone("Tete"))
		plus_loin = maxf(plus_loin, (tete * Vector3(0.0, 0.0, 1.2)).z)
		await physics_frame
	var duree := (Engine.get_physics_frames() - debut) / 60.0
	_verifier(absf(duree - 6.0) < 0.15, "sonné %.1f s (4 avant) : le temps de le frapper" % duree)
	_verifier(plus_loin < pierre, "son front ne passe jamais dans la pierre : %.2f m avant" % (pierre - plus_loin))
	_verifier(not effets.find_children("*", "CPUParticles3D").any(func(p: CPUParticles3D) -> bool: return p.emitting),
		"relevé : plus rien ne tombe")
	mur.free()


func _tester_touche() -> void:
	print("-- Un héros immobile --")
	await _neuf(Vector3(0, 0, 16))
	_elephant.force = 2.0  # une vague très avancée
	var fiche: Dictionary = _elephant.reglages["charge"]
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	var couloir: EffetZone = _elephant._vue._couloir
	_verifier(_elephant._zone == null and couloir != null and couloir.boss == "terre" and couloir.geste == "esquiver",
		"plus de couloir rouge : la terre se fend devant lui")
	_verifier(_dessin_exact(couloir), "la terre fendue est exactement celle où il touche")
	await _images(30)
	_verifier(couloir._blocs != null and couloir._blocs.visible and couloir._part > 0.1, "elle se soulève de plus en plus")
	couloir = null
	var attente := await _attendre(_phase(_elephant.Charge.COURSE), 4.0)
	_verifier(absf(attente + 0.5 - float(fiche["annonce_s"])) < 0.1, "prévenu %.2f s, comme avant" % (attente + 0.5))
	await _attendre(_phase(_elephant.Charge.SONNE), 5.0)
	var perdu := 1.0 - float(_personnage.obtenir_pv()) / _personnage.obtenir_pv_max()
	_verifier(perdu > 0.2 and perdu <= 0.25 + 0.005, "touché : %.0f %% de la vie, même deux fois plus fort (25 au plus)" % (perdu * 100.0))
	var sonne := await _attendre(_phase(_elephant.Charge.AUCUNE), 5.0)
	_verifier(sonne >= 0.0 and sonne < 1.3, "il se reprend vite après avoir touché")
	_verifier(_elephant.find_children("CouloirDeCharge*", "", true, false).is_empty(), "la terre est retombée")


# Partout autour, loin du bord de plus de 3 cm : fendu si et seulement si sa course y touche.
func _dessin_exact(couloir: EffetZone) -> bool:
	var devant: Vector3 = _elephant.avant()
	var travers := devant.cross(Vector3.UP)
	for i in 600:
		var ici := devant * randf_range(-3.0, _elephant._longueur + _elephant._museau() + 3.0) + travers * randf_range(-6.0, 6.0)
		var bord := couloir.jusqu_au_bord(ici)
		if absf(bord) > 0.03 and (bord > 0.0) != _elephant._balaye(_elephant.global_position + ici, _elephant.global_position, _elephant._longueur):
			return false
	return true


func _tester_esquive() -> void:
	print("-- Un pas de côté --")
	await _neuf(Vector3(0, 0, 16))
	var pv := _personnage.obtenir_pv()
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_joueur.global_position += Vector3(_elephant._demi_couloir() + 0.5, 0, 0)
	await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
	_verifier(_personnage.obtenir_pv() == pv and _fins == [["vide", null]], "hors du chemin, indemne : %s" % [_fins])
	var sonne := await _attendre(_phase(_elephant.Charge.AUCUNE), 8.0)
	_verifier(absf(sonne - 2.5) < 0.1, "manqué : sonné %.1f s, comme avant" % sonne)
