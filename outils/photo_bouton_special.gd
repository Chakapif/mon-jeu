extends SceneTree
## =============================================================================
## photo_bouton_special.gd — Le bouton de l'action du moment, allumé, au cercle des orages
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_bouton_special.gd -- planche.jpg
## Sur la carte d'essai, à côté d'une lance, avec tout l'écran du jeu : de jour (« Prendre la
## lance »), de nuit (pareil), puis la lance en main (« Planter la lance »). Trois vues en
## 1280x720, l'une sous l'autre, réduites de moitié. N'écrit que l'image demandée.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")

var _joueur: CharacterBody3D
var _clartes := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "bouton_special.jpg"
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	await _attendre(2.0)
	var fiche := LieuVivant.lire("orages")
	_joueur.global_position = Vector3(fiche["x"], 2.0, fiche["z"] + 30.0)
	await _attendre(4.0)
	var lances := get_nodes_in_group("objets_portes").filter(func(o: Node3D) -> bool: return o.sorte == "lance_orage")
	if lances.is_empty():
		push_error("aucune lance des orages sur la carte d'essai")
		quit(1)
		return
	var lance: Node3D = lances[0]
	var centre := Vector3(fiche["x"], lance.global_position.y, fiche["z"])
	var sens := (lance.global_position - centre).normalized()
	_joueur.global_position = lance.global_position + sens * 2.6 + Vector3.UP * 0.5
	_joueur.cap = atan2(-sens.x, -sens.z)
	await _attendre(1.5)
	var bouton := BoutonSpecial.de(_joueur)
	var planche := Image.create(TAILLE.x / 2, TAILLE.y / 2 * 3, false, Image.FORMAT_RGB8)
	var vues := []
	_faire_nuit(false)
	vues.append(await _photo("jour, " + bouton.texte()))
	_faire_nuit(true)
	await _attendre(0.5)
	vues.append(await _photo("nuit, " + bouton.texte()))
	_faire_nuit(false)
	Porteur.de(_joueur).prendre(lance)
	await _attendre(1.0)
	vues.append(await _photo("jour, en main, " + bouton.texte()))
	for i in vues.size():
		var image: Image = vues[i]
		image.resize(TAILLE.x / 2, TAILLE.y / 2, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, TAILLE / 2), Vector2i(0, TAILLE.y / 2 * i))
	planche.save_jpg(sortie, 0.88)
	# Le bouton de près, en vraie grandeur : la première vue, recadrée autour de lui.
	var rond: Rect2 = bouton.get_node("Racine/Bouton").get_global_rect().grow(70.0)
	var pres: Image = await _photo("de près")
	pres.get_region(Rect2i(rond)).save_jpg(sortie.get_basename() + "_pres.jpg", 0.9)
	print("planche : ", sortie)
	quit()


func _photo(quoi: String) -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	print("vue : ", quoi)
	return image


# Le soleil, le ciel et l'air baissés, comme photo_armes.gd.
func _faire_nuit(oui: bool) -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		if not _clartes.has(soleil):
			_clartes[soleil] = soleil.light_energy
		soleil.light_energy = _clartes[soleil] * (0.06 if oui else 1.0)
	var air: Environment = _joueur.get_world_3d().environment
	if air == null:
		return
	if not _clartes.has(air):
		_clartes[air] = [air.ambient_light_energy, air.background_energy_multiplier]
	air.ambient_light_energy = _clartes[air][0] * (0.25 if oui else 1.0)
	air.background_energy_multiplier = _clartes[air][1] * (0.15 if oui else 1.0)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
