extends SceneTree
## =============================================================================
## test_effets_heros.gd — Ce qu'on voit des coups du héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_heros.gd
## Vérifie qui paraît, où, et que tout se retire. L'allure, elle, se juge à l'œil.

const BancCombat := preload("res://scripts/banc_combat.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const CLES := {
	"eclat": ["duree_s", "taille_m", "allonge", "force", "couleur"],
	"etincelles": ["nombre", "vitesse_m_s", "ouverture_degres", "vie_s", "taille_m", "couleur", "couleur_fin",
		"vers_haut", "rebours", "autour_m", "retard_s", "pose_s", "frein", "gravite", "force"],
	"debris": ["forme", "nombre", "vitesse_m_s", "ouverture_degres", "vie_s", "taille_m", "couleur", "vers_haut",
		"rebours", "autour_m", "retard_s", "frein", "gravite"],
	"poussiere": ["nombre", "vitesse_m_s", "ouverture_degres", "vie_s", "taille_m", "couleur", "opacite", "image",
		"vers_haut", "rebours", "au_ras_du_sol", "autour_m", "retard_s", "frein", "montee"],
}


## Un gros boss, vu par le héros : il sait seulement être blessé.
class GrosBoss extends CharacterBody3D:
	var recus := 0

	func subir_degats(degats: int) -> void:
		recus += degats

	func est_vivant() -> bool:
		return true

	func distance_bord(point: Vector3) -> float:
		return global_position.distance_to(point) - 3.0


var _echecs := 0
var _banc := BancCombat.new()
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Effets du héros ===")
	root.add_child(_banc)
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ailleurs()
	await _banc.ouvrir("essai")
	_verifier(EffetsHeros.actifs(), "allumés sur la carte d'essai")
	await _banc.vider()
	await _banc.secondes(2.0)
	_verifier(_effets().is_empty(), "rien ne traîne après la préparation")
	_donnees()
	await _chacun()
	await _epee()
	await _tir("arc", "fleche")
	await _tir("arbalete", "carreau")
	await _dash()
	await _parade()
	await _annonce()
	await _boss()
	await _traces()
	DirAccess.remove_absolute(_journal._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _effets(nom := "") -> Array:
	return get_nodes_in_group(EffetsHeros.GROUPE).filter(func(e: Node) -> bool:
		return not e.is_queued_for_deletion() and (nom == "" or str(e.name).begins_with("Effet_" + nom)))


func _trainees(nom: String) -> Array:
	return _banc.scene.get_children().filter(func(e: Node) -> bool:
		return str(e.name).begins_with("Trainee_" + nom) or e is EffetsHeros.Trainee and nom == "")


func _attendre(condition: Callable, limite: float) -> bool:
	for i in roundi(limite * 60.0):
		if condition.call():
			return true
		await process_frame
	return false


# --- Les autres cartes ---------------------------------------------------------

func _ailleurs() -> void:
	print("-- Carte de jeu, puis une carte qui hérite de la carte d'essai : rien ne change --")
	for carte: String in ["jeu", "essai"]:
		if carte == "essai":
			CarteHeritiere.preparer()
		await _banc.ouvrir(carte)
		await _banc.vider()
		_banc.choisir(_banc.poser(Vector3(0.0, 0.0, 2.0)))
		_banc.combat.lancer("coup_puissant")
		await _banc.secondes(1.0)
		_banc.combat.lancer("dash")
		await _banc.secondes(0.3)
		_verifier(not EffetsHeros.actifs() and _effets().is_empty() and _trainees("").is_empty(), "système éteint, aucun effet")
	CarteHeritiere.ranger()


# --- Les réglages ---------------------------------------------------------------

func _donnees() -> void:
	print("-- Les réglages --")
	var r := EffetsHeros.reglages()
	var inconnus := []
	for nom: String in r["effets"]:
		for morceau: String in r["effets"][nom]:
			if not CLES.has(morceau):
				inconnus.append("%s.%s" % [nom, morceau])
				continue
			for cle: String in r["effets"][nom][morceau]:
				if not cle in CLES[morceau]:
					inconnus.append("%s.%s.%s" % [nom, morceau, cle])
			var image: String = r["effets"][nom][morceau].get("image", "")
			if image != "" and not ResourceLoader.exists(image):
				inconnus.append(image)
	_verifier(inconnus.is_empty(), "aucune clé ni image inconnue %s" % [inconnus])
	var manquants := []
	for matiere: String in r["matieres"].values() + ["corps", "decor"]:
		if not r["effets"].has("impact_" + matiere):
			manquants.append("impact_" + matiere)
	for nom: String in r["tirs"]["par_geste"].values() + [r["tirs"]["autre"], "lame", "dash"]:
		if not r["trainees"].has(nom):
			manquants.append(nom)
	for arme in ["arc", "arbalete"]:
		for sort in ["coup_rapide", "coup_puissant"]:
			var nom := EffetsHeros.nom_du_tir(Catalogue.capacite_selon_arme(sort, arme))
			if not r["trainees"].has(nom):
				manquants.append(nom)
	_verifier(manquants.is_empty(), "chaque matière et chaque tir a son effet %s" % [manquants])


func _chacun() -> void:
	print("-- Chaque effet, une fois --")
	var point := BancCombat.SOL + Vector3(0.0, 1.0, 0.0)
	for nom: String in EffetsHeros.reglages()["effets"]:
		var effet := EffetsHeros.jouer(_banc.scene, nom, point, Vector3.BACK, BancCombat.SOL.y)
		var fiche: Dictionary = EffetsHeros.reglages()["effets"][nom]
		var d_os := int(fiche.get("debris", {}).get("forme", "") == "os")  # ceux-là volent dans effets_os.gd
		_verifier(effet.get_child_count() == fiche.size() - d_os and effet.duree_s <= 1.5,
			"%s : %d dessins, %.2f s" % [nom, effet.get_child_count(), effet.duree_s])
	var maximum := int(EffetsHeros.reglages()["maximum"])
	for i in maximum * 2:
		EffetsHeros.jouer(_banc.scene, "impact_os", point)
	_verifier(_effets().size() == maximum, "jamais plus de %d à la fois" % maximum)
	await _banc.secondes(1.6)
	_verifier(_effets().is_empty(), "tous retirés")


# --- Les coups -------------------------------------------------------------------

func _epee() -> void:
	print("-- L'épée --")
	await _banc.vider()
	var e := _banc.poser(Vector3(0.0, 0.0, 2.0))
	await _banc.images(5)
	_banc.choisir(e)
	var lame: Node3D = _banc.joueur.get_node("Impact")._lame
	_verifier(lame.longueur() == 0, "au repos, la lame ne laisse rien")
	_banc.combat.lancer("coup_puissant")
	var plus := [0]
	var releve := []
	var impact: Node = _banc.joueur.get_node("Impact")
	var vu: bool = await _attendre(func() -> bool:
		plus[0] = maxi(plus[0], lame.longueur())
		releve.append([snappedf(impact._trainee_de, 0.01), snappedf(impact._trainee_reste, 0.01), impact._la_lame(), lame.longueur()])
		return not _effets("impact").is_empty(), 1.5)
	_verifier(vu and plus[0] >= 3, "la lame laisse un ruban (%d points)" % plus[0])
	if plus[0] < 3:
		print("     image par image : ", releve)
	if vu:
		var effet: Node3D = _effets("impact")[0]
		var loin: float = (effet.global_position - e.global_position).length()
		_verifier(str(effet.name).begins_with("Effet_impact_os_fort"), "gros coup sur un squelette : %s" % effet.name)
		_verifier(loin < 1.7 and effet.global_position.z < e.global_position.z,
			"au point touché, côté héros (%.2f m)" % loin)
	var cubes := _banc.scene.get_children().filter(func(n: Node) -> bool: return str(n.name).begins_with("Eclat"))
	_verifier(cubes.is_empty(), "les anciens cubes ont disparu %s" % [cubes])
	# L'ancien nuage est créé par le code : il ne vient d'aucune scène. L'éléphant et le rocher, eux, en ont un dans la leur.
	var nuages := root.find_children("Poussiere*", "", true, false).filter(
		func(n: Node) -> bool: return n.owner == null and n.scene_file_path == "")
	_verifier(_effets("glissade").size() == 1 and nuages.is_empty(),
		"projeté, il soulève la terre, sans l'ancien nuage")
	await _banc.secondes(1.4)
	_verifier(lame.longueur() == 0 and _effets().is_empty(), "tout s'efface")
	# Le gros coup l'a projeté : un autre, à portée.
	await _banc.vider()
	e = _banc.poser(Vector3(0.0, 0.0, 2.0))
	await _banc.images(5)
	_banc.choisir(e, true)
	plus[0] = 0
	vu = await _attendre(func() -> bool:
		plus[0] = maxi(plus[0], lame.longueur())
		return not _effets("impact").is_empty(), 1.5)
	_verifier(vu and plus[0] >= 3 and not str(_effets("impact")[0].name).begins_with("Effet_impact_os_fort"),
		"coup simple : un ruban aussi (%d points), et un impact plus léger" % plus[0])
	_banc.choisir(e, false)
	await _banc.secondes(1.4)


func _tir(arme: String, nom: String) -> void:
	print("-- %s --" % arme.capitalize())
	await _banc.vider(arme)
	var e := _banc.poser(Vector3(0.0, 0.0, 12.0))
	await _banc.images(5)
	_banc.choisir(e)
	_banc.combat.lancer("coup_puissant")
	var vu: bool = await _attendre(func() -> bool: return not _trainees(nom).is_empty(), 1.5)
	_verifier(vu, "une traînée suit le tir")
	if not vu:
		return
	var trainee: Node3D = _trainees(nom)[0]
	_verifier(str(trainee.name).begins_with("Trainee_%s_fort" % nom), "celle du gros tir : %s" % trainee.name)
	var touche: bool = await _attendre(func() -> bool: return not _effets("impact_os").is_empty(), 1.5)
	_verifier(touche and _effets("impact_os")[0].global_position.distance_to(e.global_position + Vector3.UP) < 1.6,
		"l'impact paraît sur la cible")
	_verifier(is_instance_valid(trainee), "la traînée survit un instant à la flèche")
	await _banc.secondes(0.6)
	_verifier(not is_instance_valid(trainee), "puis se retire")


func _dash() -> void:
	print("-- Le dash --")
	await _banc.vider()
	_banc.combat.lancer("dash")
	await _banc.images(6)
	var filets: int = EffetsHeros.reglages()["dash_filets"].size()
	_verifier(_effets("dash").size() == 1 and _trainees("dash").size() == filets, "poussière et %d filets d'air" % filets)
	var depart: Vector3 = _effets("dash")[0].global_position
	await _attendre(func() -> bool: return not _effets("dash_arrivee").is_empty(), 0.6)
	var arrivee := _effets("dash_arrivee")
	_verifier(arrivee.size() == 1 and arrivee[0].global_position.distance_to(_banc.joueur.global_position) < 0.7,
		"poussière aussi là où il freine")
	_verifier(absf(_banc.joueur.global_position.distance_to(depart) - Catalogue.obtenir_capacite("dash")["distance"]) < 0.4,
		"le mouvement ne change pas : %.1f m" % _banc.joueur.global_position.distance_to(depart))
	await _banc.secondes(1.6)
	_verifier(_effets().is_empty() and _trainees("dash").is_empty(), "tout s'efface")
	await _banc.secondes(1.0)
	Input.action_press("sauter")
	await _banc.images(8)
	Input.action_release("sauter")
	_banc.combat.lancer("dash")
	await _banc.images(6)
	_verifier(not _banc.joueur.is_on_floor() and _effets("dash").is_empty() and _trainees("dash").size() == filets,
		"en l'air : l'air fendu, sans poussière")
	await _banc.secondes(1.6)


func _parade() -> void:
	print("-- La parade --")
	await _banc.vider()
	_verifier(not _banc.combat.bloque_le_coup() and _effets("parade").is_empty(), "bouclier baissé : rien")
	_banc.combat.lancer("blocage")
	await _banc.images(5)
	_verifier(_banc.combat.bloque_le_coup() and _effets("parade").size() == 1, "coup arrêté : une gerbe")
	_verifier(root.find_children("Etincelle*", "Node3D", true, false).filter(func(n: Node) -> bool:
		return not "Canon" in str(n.get_path())).is_empty(), "l'ancienne étincelle ne s'ajoute pas")  # le canon a les siennes
	await _banc.secondes(1.0)


# Le héros prévient par son propre signal : rien à brancher du côté d'un boss.
func _annonce() -> void:
	print("-- Un gros coup annoncé --")
	for parable: bool in [true, false]:
		await _banc.vider()
		var coup: Node = _banc.poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true).get_node("CoupAnnonce")
		coup.fiche = coup.fiche.merged({"parable": parable}, true)
		if not await _attendre(func() -> bool: return coup.annonce > 0.0, 8.0):
			_verifier(false, "le squelette à la hache annonce un gros coup")
			return
		await _banc.images(2)
		var zones := get_nodes_in_group("annonce_sol")
		_verifier(zones.size() == 1 and zones[0].layers == 0 and zones[0].is_visible_in_tree(),
			"la zone est toujours là pour ceux qui la cherchent, mais son disque n'est plus dessiné")
		var relief := _annonce_en_relief()
		_verifier(relief != null and relief.geste == ("parer" if parable else "esquiver") and is_equal_approx(relief.portee, coup.fiche["rayon_m"]),
			"%s : le sol cède, à la taille exacte de ce qui touche" % ("à parer" if parable else "à esquiver"))
		if relief == null:
			continue
		await _attendre(func() -> bool: return coup.annonce < 0.05, 1.5)
		_verifier(relief._part > 0.85, "presque au bout quand le coup tombe (%.2f)" % relief._part)
		await _attendre(func() -> bool: return coup.annonce <= 0.0, 0.5)
		await _banc.images(2)
		_verifier(get_nodes_in_group("annonce_sol").is_empty() and relief.age >= 0.0 and _effets("choc_sol").size() == 1,
			"le coup tombé, la terre se soulève")
		await _banc.secondes(1.6)
		_verifier(_annonce_en_relief() == null, "    puis il ne reste rien")
	await _banc.vider()
	var coupe: Node = _banc.poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true).get_node("CoupAnnonce")
	if await _attendre(func() -> bool: return coupe.annonce > 0.5, 8.0):
		await _banc.images(5)
		ControlesEnnemi.de(coupe.get_parent()).interrompre()
		await _banc.images(3)
		_verifier(_annonce_en_relief() == null, "coup coupé : l'annonce disparaît aussitôt")


func _annonce_en_relief() -> Node3D:
	for noeud in root.find_children("*", "Node3D", true, false):
		if noeud.get_script() == Annonce and not noeud.is_queued_for_deletion():
			return noeud
	return null


func _boss() -> void:
	print("-- Un gros corps qui n'est pas un ennemi ordinaire --")
	await _banc.vider()
	var boss := GrosBoss.new()
	_banc.scene.add_child(boss)
	boss.global_position = BancCombat.SOL + Vector3(0.0, 0.0, 4.5)
	root.get_node("Joueur").coup_donne.emit(boss, "coup_puissant", 10, 10, "", false)
	var vus := _effets("impact_corps_fort")
	_verifier(vus.size() == 1 and vus[0].global_position.distance_to(_banc.joueur.global_position) < 3.0,
		"touché : l'effet paraît sur son bord, devant le héros")
	var avant := _effets().size()  # la terre du gros coup d'avant retombe peut-être encore
	root.get_node("Joueur").coup_donne.emit(boss, "coup_puissant", 10, 0, "déjà mort", false)
	root.get_node("Joueur").coup_donne.emit(boss, "foudre", 10, 10, "", false)
	_verifier(_effets().size() == avant, "ni sur un mort, ni pour la foudre, qui a son dessin")
	boss.queue_free()
	await _banc.secondes(1.0)


func _traces() -> void:
	print("-- Dans le fichier de partie --")
	await process_frame
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	_verifier(texte.count("effet vu : parade") == 1 and "effet vu : impact_os_fort" in texte, "« effet vu », une fois par effet")
