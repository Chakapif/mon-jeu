extends SceneTree
## =============================================================================
## photo_barres_plates.gd — Les barres de vie à plat, en photos et mesurées
## =============================================================================
##   godot --fixed-fps 60 --path . --resolution 1280x720 -s res://outils/photo_barres_plates.gd -- <dossier>
## Carte d'essai. /barres_essai (douze squelettes serrés), puis vingt-huit de plus, de 6 à
## 30 m : quarante ennemis, immobiles, la caméra fixe derrière le héros.
##   douze.jpg : les douze serrés seuls ; vague.jpg : les quarante, aucune cible ;
##   cible.jpg : le Tisseombre en a maudit trois, la cible en est un, un squelette à la
##               hache prépare son coup ;
##   mesures.txt : appels de dessin, objets, triangles et temps par image, avec les barres
##               3D d'avant (un quad par ennemi) puis avec les barres à plat.
## Les deux images vont au juge (a-juger) ; rien d'autre n'est écrit. Sur le serveur, l'image
## est dessinée par le processeur (plusieurs secondes chacune) : rien n'est dessiné pendant la
## mise en place, seulement DESSINEES images avant chaque photo et chaque mesure. Les temps par
## image n'y veulent rien dire ; les appels de dessin et les triangles, si. Le temps de calcul
## du nœud des barres est mesuré à part, sans dessin : tout immobile, la caméra qui tourne,
## et les quarante qui bougent (toutes les places refaites à chaque passe) ; puis le dessin
## seul, quand il est refait.

const TAILLE := Vector2i(1280, 720)
const MESURE_IMAGES := 4
const DESSINEES := 3
const IMAGES_CHRONO := 600

var _dossier := "photos_barres"
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else _dossier
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	seed(5)
	root.get_node("Sauvegarde").actif = false
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 1500:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	await _attendre(3.0)
	var joueur := root.get_node("Joueur")
	joueur.personnage.definir_niveau(60)
	joueur.personnage.invulnerable = true
	var heros := get_first_node_in_group("joueur") as Node3D
	var barres: CanvasLayer = get_first_node_in_group("barres_plates")
	var ciblage: Node = get_first_node_in_group("ciblage")
	if barres == null or heros == null:
		print("ECHEC : pas de barres à plat ou pas de héros")
		quit(1)
		return
	var deja: Array = get_nodes_in_group("ennemis")
	var commandes := load("res://scripts/commandes_terminal.gd")
	print("/barres_essai → ", commandes.executer("/barres_essai"))
	await _attendre(1.0)
	for ennemi: Node in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		if not ennemi in deja:
			ennemi.personnage.modifier_pv(-int(ennemi.personnage.obtenir_pv_max() * randf_range(0.0, 0.7)))
	await _attendre(1.5)
	await _photo("douze", barres)
	# Vingt-huit de plus, épars, de 6 à 30 m devant.
	var camera := root.get_camera_3d()
	var devant := (-camera.global_basis.z * Vector3(1, 0, 1)).normalized()
	var cote := devant.cross(Vector3.UP).normalized()
	for i in 28:
		var ennemi = load("res://scripts/apparition.gd").creer(["squelette_guerrier", "squelette_hache", "squelette_bretteur"][i % 3])
		ennemi.set_meta("poste_bulle", true)
		current_scene.add_child(ennemi)
		var loin := 10.0 + 20.0 * float(i) / 27.0
		ennemi.global_position = barres._au_sol(heros, heros.global_position + devant * loin + cote * randf_range(-loin * 0.5, loin * 0.5))
		ennemi.poste = ennemi.global_position
	await _attendre(1.0)
	var quarante: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return not e in deja)
	for ennemi: Node in quarante.slice(12):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		ennemi.personnage.modifier_pv(-int(ennemi.personnage.obtenir_pv_max() * randf_range(0.0, 0.7)))
	# Les autres ennemis de la carte restent à leur place, sans bouger.
	for ennemi: Node in deja:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	print("ennemis posés : %d" % quarante.size())
	await _attendre(1.5)
	await _photo("vague", barres)
	# La cible, maudite, et un coup qui se prépare.
	var facons := current_scene.get_node_or_null("FaconsDeJouer")
	var tisse: Node = null
	if facons != null and facons.has_method("prendre"):
		facons.prendre("tisseombre")
		await _attendre(0.5)
		tisse = facons.get_node_or_null("Tisseombre")
	var proches := quarante.slice(0, 12)
	if tisse != null:
		for e: Node in [proches[4], proches[5], proches[9]]:
			tisse._maudire(e)
	ciblage.choisir(proches[5])
	for e: Node in proches:
		var coup := e.get_node_or_null("CoupAnnonce")
		if coup != null:
			coup.annonce = float(coup.fiche["annonce_s"]) * 0.45
			break
	await _attendre(1.0)
	await _photo("cible", barres)
	# Les mesures : les barres 3D d'avant, puis les barres à plat.
	ciblage.perdre()
	if tisse != null:
		tisse._maudits.clear()
	await _attendre(0.5)
	_lignes.append("%d ennemis sur la carte, %d gens ; " % [get_nodes_in_group("ennemis").size(), get_nodes_in_group("pnj_amicaux").size()])
	_lignes.append("%d ennemis à l'écran, %d barres à plat montrées, %dx%d, rendu %s" % [quarante.size(),
		barres.montrees().size(), TAILLE.x, TAILLE.y, RenderingServer.get_video_adapter_name()])
	_chronometrer(barres)
	_mesurer_les_anciennes(true, barres)
	await _attendre(0.2)
	await _mesurer("avant (barres 3D au-dessus des corps)")
	_mesurer_les_anciennes(false, barres)
	await _attendre(0.5)
	await _mesurer("après (barres à plat)")
	var redessins: int = barres.dessins_faits
	await _attendre(1.0)
	_lignes.append("en jeu une seconde, les ennemis figés (les gens du village marchent) : %d redessins sur 60 images" % (barres.dessins_faits - redessins))
	await _chronometrer_dessin(barres)
	var fichier := FileAccess.open(_dossier.path_join("mesures.txt"), FileAccess.WRITE)
	fichier.store_string("\n".join(_lignes) + "\n")
	fichier.close()
	print("\n".join(_lignes))
	quit()


# Avant : chaque BarreVie redevient visible aux caméras, et le dessin à plat s'arrête.
func _mesurer_les_anciennes(anciennes: bool, barres: CanvasLayer) -> void:
	for vie: Node in root.find_children("BarreVie", "", true, false):
		if vie is VisualInstance3D:
			vie.layers = 1 if anciennes else 0
	barres.visible = not anciennes
	barres.process_mode = Node.PROCESS_MODE_DISABLED if anciennes else Node.PROCESS_MODE_INHERIT


# Les appels de dessin, objets et triangles des dernières images dessinées.
func _mesurer(quoi: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	var dessins := 0
	var objets := 0
	var triangles := 0
	for i in MESURE_IMAGES:
		await RenderingServer.frame_post_draw
		dessins += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		objets += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		triangles += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	RenderingServer.render_loop_enabled = false
	var n := float(MESURE_IMAGES)
	_lignes.append("%s : %.1f appels de dessin, %.1f objets, %d triangles par image" % [quoi, dessins / n, objets / n,
		triangles / MESURE_IMAGES])


# Ce que coûte le nœud des barres au processeur, sans le dessin : une passe de placement
# (frequence_hz par seconde) et le glissement de chaque image.
func _chronometrer(barres: CanvasLayer) -> void:
	var camera := root.get_camera_3d()
	var ennemis: Array = get_nodes_in_group("ennemis")
	var places: Array = ennemis.map(func(e: Node3D) -> Vector3: return e.global_position)
	var tourne := camera.rotation
	for cas: String in ["tout immobile", "la caméra tourne", "les quarante bougent"]:
		var refaits: int = barres.empilements
		var gardes: int = barres.empilements_gardes
		var temps := 0
		barres.chrono = {}
		barres.chronometre = true
		for i in IMAGES_CHRONO:
			if cas == "la caméra tourne":
				camera.rotation = tourne + Vector3(0.0, 0.12 * sin(i * 0.03), 0.0)
			elif cas == "les quarante bougent":
				for k in ennemis.size():
					ennemis[k].global_position = places[k] + Vector3(cos(i * 0.05 + k), 0.0, sin(i * 0.05 + k)) * 0.6
			var debut := Time.get_ticks_usec()
			barres._process(1.0 / 60.0)
			temps += Time.get_ticks_usec() - debut
		barres.chronometre = false
		camera.rotation = tourne
		for k in ennemis.size():
			ennemis[k].global_position = places[k]
		_lignes.append("nœud des barres, processeur, %s : %.3f ms par image (moyenne sur %d images à 60 par seconde ; empilements refaits %d, gardés %d)"
			% [cas, float(temps) / IMAGES_CHRONO / 1000.0, IMAGES_CHRONO, barres.empilements - refaits,
			barres.empilements_gardes - gardes])
		var parts: Array = []
		for partie: String in barres.chrono:
			parts.append("%s %.3f" % [partie, float(barres.chrono[partie]) / IMAGES_CHRONO / 1000.0])
		_lignes.append("    par partie, ms par image : " + ", ".join(parts))
	for i in 30:
		barres._process(1.0 / 60.0)


# Le dessin, quand il est refait : quatre images redessinées de force.
func _chronometrer_dessin(barres: CanvasLayer) -> void:
	RenderingServer.render_loop_enabled = true
	var us: int = barres.dessin_us
	var faits: int = barres.dessins_faits
	for i in MESURE_IMAGES:
		barres.dessin.queue_redraw()
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var n: int = barres.dessins_faits - faits
	_lignes.append("dessin des barres, quand il est refait : %.3f ms (%d images)" % [
		float(barres.dessin_us - us) / maxf(n, 1.0) / 1000.0, n])


func _photo(nom: String, barres: CanvasLayer) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var chemin := _dossier.path_join(nom + ".jpg")
	print("%s : %s ; %d barres à l'écran" % [chemin, "ok" if image.save_jpg(chemin, 0.9) == OK else "erreur", barres.montrees().size()])
	RenderingServer.render_loop_enabled = false


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await process_frame
