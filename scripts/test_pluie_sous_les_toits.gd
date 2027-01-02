extends SceneTree
## =============================================================================
## test_pluie_sous_les_toits.gd — L'averse de la quête 1 ne tombe pas dans les salles couvertes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pluie_sous_les_toits.gd
## Sur la carte d'essai, au réveil : le héros posé devant le vieux roi, dans la tour de guet, dans les
## quatre tours du dôme et dans le tumulus ne voit plus une goutte ; sur leurs toits et dehors, il pleut.
## Une maison construite : test_construction.gd. L'église noire : test_porte_eglise.gd. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _pluie: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 240:
		await physics_frame
	_heros = get_first_node_in_group("joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	_heros.set_physics_process(false)  # il reste où on le pose
	_pluie = Acte.ici(carte).pluie
	_verifier(_pluie.tombe and _pluie.gouttes.visible, "au réveil, il pleut sur lui")

	var donjon: Node3D = carte.get_node("Chateau").find_child("DonjonOuvert", true, false)
	var devant: Node3D = donjon.get_node("Salle/Habillage/Trone/Devant")
	await _il_pleut(devant.global_position + Vector3.DOWN * 0.95, false, "devant le vieux roi")
	_verifier(_lignes.any(func(l: String) -> bool: return "le héros est à l'abri" in l), "au journal")
	await _il_pleut(_du_batiment(donjon, Vector3(0.0, 12.6, 0.0)), true, "sur le toit de la grande tour")
	await _il_pleut(_du_batiment(donjon, Vector3(0.0, 1.0, 11.0)), true, "devant sa porte")
	var tours := get_nodes_in_group("batiments_ouverts").filter(func(b: Node) -> bool: return b.has_node("Salle/Escalier") and b != donjon)
	_verifier(tours.size() == 5, "la tour de guet et les quatre tours du dôme (%d)" % tours.size())
	for tour: Node3D in tours:
		var escalier: Node3D = tour.get_node("Salle/Escalier")
		await _il_pleut(_du_batiment(tour, escalier.position + Vector3.UP * 0.05), false, "en bas de %s (%s)" % [tour.nom, tour.get_parent().name])
		await _il_pleut(_du_batiment(tour, escalier.position + Vector3.UP * (escalier.hauteur + 0.05)), true, "   à son sommet")
	var tumulus := Lieu.trouver(self, "tumulus")
	_heros.global_position = tumulus.to_global(Vector3(0.0, 1.0, 25.0))
	for i in 600:
		await physics_frame
		if tumulus.butte != null and not tumulus.butte.faces.is_empty():
			break
	await _il_pleut(tumulus.to_global(Vector3(0.0, 0.1, 4.0)), false, "dans la salle du tumulus")
	await _il_pleut(tumulus.to_global(Vector3(0.0, 0.1, 11.0)), false, "dans son couloir")
	await _il_pleut(tumulus.to_global(Vector3(0.0, 0.1, 22.0)), true, "devant son entrée")
	await _il_pleut(tumulus.to_global(Vector3(5.0, tumulus.butte.hauteur(5.0) + 0.1, 0.0)), true, "sur son herbe")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _du_batiment(ouvert: Node3D, ici: Vector3) -> Vector3:
	return (ouvert.get_parent() as Node3D).to_global(ici)


func _il_pleut(ou: Vector3, voulu: bool, quoi: String) -> void:
	_heros.global_position = ou
	for i in 3:
		await process_frame
	_verifier(_pluie.tombe and _pluie.gouttes.visible == voulu, "%s : %s" % [quoi, "il pleut" if voulu else "pas une goutte"])
