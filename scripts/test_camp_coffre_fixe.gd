extends "res://scripts/test_elephant.gd"
## =============================================================================
## test_camp_coffre_fixe.gd — Le coffre du camp de l'ouest : sa pièce fixe, une fois par partie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camp_coffre_fixe.gd
## Carte d'essai, système « camps ». Sans combat : le camp est pris d'un appel.
## - ce qu'il donne est écrit dans les données (butin.json, « sans_hasard »), sans légendaire ;
## - deux parties neuves, sous deux hasards différents, y trouvent exactement la même chose ;
## - une partie qui l'a vidé, enregistrée puis rouverte, le retrouve vide ;
## - le camp repris par les ennemis puis repris par le héros : toujours vide ;
## - une ligne au journal du jeu quand il est ouvert.
## Code 1 si échec.

const PointsTenus := preload("res://scripts/points_tenus.gd")
const CoffreDeCamp := preload("res://scripts/coffre_de_camp.gd")
const Butin := preload("res://scripts/butin.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const SOURCE := "coffre:camp_ouest"
const CHEMIN := "user://test_camp_coffre_fixe.json"

var _points: Node3D
var _camp: Dictionary
var _lignes: Array[String] = []


func _tout_tester() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.actif = false
	_personnage = root.get_node("Joueur").personnage
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("camps", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)

	print("-- Écrit dans les données --")
	var ecrits: Array = GainsFixes.reglages().get("sources", {}).get(SOURCE, {}).get("objets", [])
	_verifier(ecrits.size() == 1 and str(ecrits[0].get("rarete", "")) in ["rare", "epique"],
		"une pièce, bleue ou violette, jamais légendaire : %s" % [ecrits])

	print("-- Deux parties neuves --")
	var premiere := await _partie_neuve(1)
	var seconde := await _partie_neuve(987654)
	_verifier(not premiere["propose"].is_empty() and premiere == seconde,
		"la même chose dans les deux : %s / %s" % [premiere, seconde])
	_verifier(not ecrits.is_empty() and premiere["propose"].all(func(cle: String) -> bool:
		var piece := Butin.objet_possede(cle)
		return piece["id"] == ecrits[0]["objet"] and piece["rarete"] == ecrits[0]["rarete"]),
		"la pièce écrite, rien d'autre : %s" % [premiere["propose"]])

	print("-- Enregistrée, puis rouverte --")
	auto.chemin = CHEMIN
	_verifier(auto.sauvegarder(Vector3.ZERO, root.get_node("Joueur")), "la partie s'écrit")
	root.get_node("Joueur").reinitialiser()
	auto.camps_pris = {}
	auto.charger(root.get_node("Joueur"))
	await _ouvrir_le_camp()
	var coffre: StaticBody3D = _camp["coffre_3d"]
	_verifier(not _camp["tenu"] and coffre.etat == CoffreDeCamp.Etat.VIDE and not coffre.clic_droit(),
		"le camp est pris, son coffre vide")
	_verifier(root.get_node("Joueur").inventaire.compter(premiere["recu"]) == 1, "la pièce reçue est dans le sac, une seule")

	print("-- Repris par les ennemis, puis repris par le héros --")
	auto.camps_pris[_camp["id"]]["retour_s"] = 1.0
	_aller(150.0, 0.0)
	var repris := await _attendre(func() -> bool: return _camp["tenu"], 4.0)
	_verifier(repris >= 0.0 and coffre.etat == CoffreDeCamp.Etat.GARDE, "le camp est repris, son coffre refermé")
	_points._prendre(_camp)
	_verifier(coffre.etat == CoffreDeCamp.Etat.VIDE and coffre.objets().is_empty() and not coffre.clic_droit(),
		"repris par le héros : rien de plus pour cette partie")
	_verifier(auto.camps_pris.get(_camp["id"], {}).get("coffre", false), "et le camp pourra être repris plus tard")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)

	print("-- Au journal --")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("[camp]") and l.contains("coffre du camp ouvert")),
		"une ligne quand il est ouvert")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("gagné une fois par ce héros : " + SOURCE)),
		"une ligne quand il est vidé")


# Un héros neuf, sous un hasard donné : il prend le camp et garde la première pièce proposée.
func _partie_neuve(graine: int) -> Dictionary:
	seed(graine)
	root.get_node("Joueur").reinitialiser()
	root.get_node("Sauvegarde").camps_pris = {}
	await _ouvrir_le_camp()
	_points._prendre(_camp)
	var coffre: StaticBody3D = _camp["coffre_3d"]
	_aller(0.0, 1.8)
	var propose: Array[String] = coffre.objets().duplicate()
	_verifier(coffre.etat == CoffreDeCamp.Etat.OUVRABLE and coffre.clic_droit() and coffre.fenetre.est_ouverte(),
		"partie %d : le camp pris, un clic droit ouvre le coffre" % graine)
	if propose.is_empty() or coffre.fenetre.choix.boutons.is_empty():
		return {"propose": propose, "recu": ""}
	var bouton: Button = coffre.fenetre.choix.boutons[0]
	bouton.button_pressed = true
	var cle: String = bouton.get_meta("cle")
	coffre.fenetre._prendre()
	_verifier(root.get_node("Joueur").inventaire.compter(cle) == 1 and coffre.etat == CoffreDeCamp.Etat.VIDE,
		"partie %d : la pièce dans le sac, le coffre vide" % graine)
	return {"propose": propose, "recu": cle}


func _ouvrir_le_camp() -> void:
	await _ouvrir("essai")
	_personnage = root.get_node("Joueur").personnage
	_personnage.invulnerable = true
	_points = get_first_node_in_group(PointsTenus.GROUPE)
	_camp = _points.camps[0]


func _aller(x: float, z: float) -> void:
	_joueur.global_position = _points._place(_camp, x, z) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
