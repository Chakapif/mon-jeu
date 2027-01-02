extends SceneTree
## =============================================================================
## galerie_lieux.gd — Quelques vraies photos d'un lieu, pour le choisir en galerie
## =============================================================================
##   godot --path . --fixed-fps 60 --resolution 1920x1080 -s res://outils/photos/galerie_lieux.gd -- <pont|bete|labyrinthe|combats> <dossier>
## « combats » : le chevalier et la bête en plein combat, de jour : le ciel et la lumière de
## la carte de jeu (le ciel spatial, sa lumière et les orages de la carte d'essai éteints).
## La carte d'essai, le héros du jeu, la lumière du jeu, sans interface. Rien n'est dessiné
## entre deux photos (comme outils/photos/pilotes.gd) : la carte graphique ne sert qu'aux photos.
## Une ligne par photo : « @@PHOTO VUE <fichier> : ce qu'on doit y voir ».

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const TAILLE := Vector2i(1920, 1080)
const SOMBRE := ["ciel_spatial", "lumiere_spatiale", "orage_electrique", "orage_des_iles", "lieu_orages", "dome_magique"]

var _dossier := ""
var _camera: Camera3D
var _heros: CharacterBody3D
var _rates := 0


func _initialize() -> void:
	create_timer(3300.0).timeout.connect(quit.bind(3))  # jamais bloqué sans fin
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	_dossier = a[1]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("meteorites", false)
	if a[0] == "combats":
		for systeme: String in SOMBRE:
			Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _secondes(1.5)
	root.get_node("Sauvegarde").actif = false
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		_rate("pas de héros sur la carte")
		quit(2)
		return
	root.get_node("Joueur").personnage.invulnerable = true
	_camera = Camera3D.new()
	_camera.far = 2500.0
	root.add_child(_camera)
	print("GALERIE : carte ouverte en %.0f s" % (Time.get_ticks_msec() / 1000.0))
	match a[0]:
		"pont": await _pont()
		"bete": await _bete()
		"labyrinthe": await _labyrinthe()
		"combats":
			await _combat_du_pont()
	print("GALERIE FINI %s : %d ratée(s)" % [a[0], _rates])
	quit(1 if _rates > 0 else 0)


# --- Le chevalier du pont (test_duelliste_carte.gd, test_lieu_duelliste.gd) ------------

func _pont() -> void:
	print("commande : ", Commandes.executer("/lieu duelliste").get_slice("\n", 0))
	await _secondes(2.0)
	var lieu: Node3D = load("res://scripts/lieux/lieu_vivant.gd").trouver(self, "duelliste")
	if lieu == null or lieu.chevalier == null:
		return _rate("pas de chevalier du pont sur la carte")
	_chasser_les_ennemis(lieu.global_position, lieu.chevalier)
	var lui: CharacterBody3D = lieu.chevalier
	var x := lieu.global_basis.x.normalized()   # le long du pont
	var z := lieu.global_basis.z.normalized()   # en travers
	var milieu := lieu.to_global(Vector3(0, 2.4, 0))
	# 1. Le pont en entier, le chevalier au milieu, le héros au bout.
	_poser(lieu.to_global(Vector3(-15.0, 2.6, 0.0)))
	await _secondes(1.0)
	await _vue("pont-1-en-entier", milieu - x * 22.0 + z * 26.0 + Vector3.UP * 7.0, milieu + x * 2.0, 50.0,
		"le pont en entier, le chevalier au bout")
	# Le duel : comme test_duelliste_carte.gd, « _engager ».
	_poser(lieu.to_global(Vector3(-9.0, 2.2, 0.0)))
	for i in 480:
		if lieu.engage and lui.en_duel():
			break
		await physics_frame
	for i in 300:
		if lui.duel == lui.Duel.GARDE:
			break
		await physics_frame
	lui._reste = 1000.0
	lui._loin = -1000.0
	print("duel engagé : %s, étape %s" % [lieu.engage, lieu.etape])
	_poser(lui.global_position - x * 3.0 + Vector3.UP * 0.3)
	_heros.cap = atan2(x.x, x.z)
	await _secondes(1.0)
	# 2. Le chevalier de près, de trois quarts (des deux côtés : on garde le meilleur).
	var buste := lui.global_position + Vector3.UP * 1.5
	var face := (lui.global_basis.z * Vector3(1, 0, 1)).normalized()
	for cote in [["a", 0.9], ["b", -0.9]]:
		var trois_quarts := (face + face.cross(Vector3.UP) * float(cote[1])).normalized()
		await _vue("pont-2-chevalier-" + cote[0], buste + trois_quarts * 3.6 + Vector3.UP * 0.25, buste - Vector3.UP * 0.25, 42.0,
			"le chevalier de près, de trois quarts")
	# 3. Un coup d'épée manqué arrache une dalle (test_lieu_duelliste.gd, « dalles »).
	lui._suite = ["fendant"]
	lui._coup_suivant()
	await _secondes(0.2)
	_poser(lui.global_position + lui._sens.cross(Vector3.UP) * 2.2 + Vector3.UP * 0.3)
	var images := 0
	while lieu.pont.trous.is_empty() and images < 240:
		await physics_frame
		images += 1
	await _secondes(0.15)
	print("dalle arrachée après %d images : %s" % [images, lieu.pont.trous])
	var coup := lui.global_position + Vector3.UP * 0.9
	var cote_du_coup: Vector3 = lui._sens.cross(Vector3.UP).normalized()
	await _vue("pont-3-coup-d-epee", coup - cote_du_coup * 4.5 + lui._sens * 2.5 + Vector3.UP * 1.6, coup + lui._sens * 1.2, 55.0,
		"un coup d'épée qui arrache une dalle")
	# 4. Le pont, plusieurs dalles tombées.
	for i in 6:
		for k in 3:
			lieu.pont.casser(lieu.to_global(Vector3(-4.0 + 1.6 * i, 2.2, -1.9 + 1.9 * k)), 0.0)
	_poser(lieu.to_global(Vector3(-13.0, 2.6, 0.0)))
	await _secondes(3.0)
	print("dalles tombées : %d" % lieu.pont.trous.size())
	await _vue("pont-4-dalles-tombees", milieu - x * 12.0 - z * 13.0 + Vector3.UP * 10.0, milieu - Vector3.UP * 0.8, 52.0,
		"le pont avec plusieurs dalles tombées")


# --- En combat, de jour ------------------------------------------------------------------

## Il frappe de face, la dalle se casse.
func _combat_du_pont() -> void:
	print("commande : ", Commandes.executer("/lieu duelliste").get_slice("\n", 0))
	await _secondes(2.0)
	var lieu: Node3D = load("res://scripts/lieux/lieu_vivant.gd").trouver(self, "duelliste")
	if lieu == null or lieu.chevalier == null:
		return _rate("pas de chevalier du pont sur la carte")
	_chasser_les_ennemis(lieu.global_position, lieu.chevalier)
	var lui: CharacterBody3D = lieu.chevalier
	_poser(lieu.to_global(Vector3(-9.0, 2.2, 0.0)))
	for i in 480:
		if lieu.engage and lui.en_duel():
			break
		await physics_frame
	for i in 300:
		if lui.duel == lui.Duel.GARDE:
			break
		await physics_frame
	lui._reste = 1000.0
	lui._loin = -1000.0
	var x := lieu.global_basis.x.normalized()
	_poser(lui.global_position - x * 3.0 + Vector3.UP * 0.3)
	_heros.cap = atan2(x.x, x.z)
	await _secondes(1.0)
	lui._suite = ["fendant"]
	lui._coup_suivant()
	await _secondes(0.2)
	var sens: Vector3 = (lui._sens * Vector3(1, 0, 1)).normalized()
	var cote := sens.cross(Vector3.UP).normalized()
	_poser(lui.global_position + cote * 2.2 + Vector3.UP * 0.3)
	var images := 0
	while lieu.pont.trous.is_empty() and images < 240:
		await physics_frame
		images += 1
	print("dalle arrachée après %d images : %s" % [images, lieu.pont.trous])
	# Le soleil de la carte tourné vers sa face (aucune lampe en plus) : de face, un peu de côté, haut.
	var vers_soleil := (sens.rotated(Vector3.UP, deg_to_rad(-30.0)) * cos(deg_to_rad(45.0)) + Vector3.UP * sin(deg_to_rad(45.0))).normalized()
	for soleil: DirectionalLight3D in current_scene.find_children("*", "DirectionalLight3D", true, false):
		if soleil.visible:
			soleil.look_at_from_position(soleil.global_position, soleil.global_position - vers_soleil, Vector3.UP)
	var torse := lui.global_position + Vector3.UP * 1.1
	await _vue("combat-chevalier-1", torse + sens * 3.4 - cote * 1.1 + Vector3.UP * 0.5, torse + sens * 0.9 - Vector3.UP * 0.35, 55.0,
		"il frappe de face, la dalle se casse")
	await _secondes(0.35)
	await _vue("combat-chevalier-2", torse + sens * 3.8 + cote * 1.4 + Vector3.UP * 0.8, torse + sens * 0.9 - Vector3.UP * 0.4, 55.0,
		"la dalle qui tombe, de l'autre côté")


## Le héros tient une lance sur son dos pendant qu'elle se secoue ; la bête entière.
func _combat_de_la_bete() -> void:
	var betes := get_nodes_in_group("vieille_bete")
	if betes.is_empty():
		return _rate("pas de vieille bête sur la carte")
	var bete: Node3D = betes[0]
	for i in 900:
		if bete.dos != null and bete.corde != null:
			break
		await physics_frame
	_chasser_les_ennemis(bete.global_position, null)
	print("commande : ", Commandes.executer("/bete neuve"))
	print("commande : ", Commandes.executer("/bete"))
	await _secondes(0.4)
	var lance: Node3D = bete.lances[0]
	for l: Node3D in bete.lances:
		if l.a_portee():
			lance = l
	print("il tient la lance : ", lance.clic_droit(), " ", lance.tenue_par == _heros)
	for i in 900:
		if bete.humeur == bete.Humeur.SECOUE:
			break
		await physics_frame
	await _secondes(0.3)
	print("humeur : %s, lance tenue : %s" % [bete.humeur, lance.tenue_par == _heros])
	var e: float = bete.echelle
	var gauche := bete.global_basis.x.normalized()
	var avant: Vector3 = bete.avant()
	var corps: Vector3 = bete.point_du_corps(Vector3(0, 2.6, 0.2))
	await _vue("combat-bete-1", corps + (gauche * 0.8 + avant * 0.55).normalized() * e * 11.0 + Vector3.UP * e * 1.6,
		corps - Vector3.UP * e * 0.2, 50.0, "elle se secoue, le héros tient une lance sur son dos ; la bête entière")
	var dos := _heros.global_position + Vector3.UP * 0.9
	await _vue("combat-bete-2", dos + gauche * 6.0 - avant * 5.0 + Vector3.UP * 3.0, dos, 55.0,
		"le héros cramponné à la lance pendant la secousse")


# --- La vieille bête (test_vieille_bete.gd) ------------------------------------------

func _bete() -> void:
	var betes := get_nodes_in_group("vieille_bete")
	if betes.is_empty():
		return _rate("pas de vieille bête sur la carte")
	var bete: Node3D = betes[0]
	for i in 900:
		if bete.dos != null and bete.corde != null:
			break
		await physics_frame
	await _secondes(1.0)
	var e: float = bete.echelle
	# 1. La bête entière, le héros à ses pieds.
	print("commande : ", Commandes.executer("/bete devant"))
	await _secondes(3.0)
	_chasser_les_ennemis(bete.global_position, null)
	var gauche := bete.global_basis.x.normalized()
	var avant: Vector3 = bete.avant()
	var corps: Vector3 = bete.point_du_corps(Vector3(0, 2.3, 0.4))
	await _vue("bete-1-entiere", corps + (gauche * 0.75 + avant * 0.65).normalized() * e * 13.0 + Vector3.UP * e * 0.2,
		corps - Vector3.UP * e * 0.3, 50.0, "la bête entière, le héros à ses pieds (%.0f m devant elle)" %
		_heros.global_position.distance_to(bete.global_position))
	# 2. Le héros qui grimpe à la corde.
	var corde: Node3D = bete.corde
	var pied: Vector3 = corde.bas()
	_poser(Vector3(pied.x, bete.sol(pied) + 0.1, pied.z) + bete.global_basis.x.normalized() * 1.2)
	await _secondes(0.1)
	print("il grimpe : ", corde.clic_droit())
	await _secondes(2.0)
	gauche = bete.global_basis.x.normalized()
	avant = bete.avant()
	var lui := _heros.global_position + Vector3.UP * 0.6
	await _vue("bete-2-corde", lui + gauche * 9.0 - avant * 4.0 + Vector3.UP * 1.5, lui + Vector3.UP * 1.5, 55.0,
		"le héros qui grimpe à la corde (il y est : %s)" % [corde.grimpeur != null])
	for i in 600:
		if corde.grimpeur == null:
			break
		await physics_frame
	await _secondes(0.5)
	# 3. Sur son dos, près des lances : « /bete » le pose à côté d'une lance plantée.
	print("commande : ", Commandes.executer("/bete neuve"))
	print("commande : ", Commandes.executer("/bete"))
	await _secondes(1.2)
	gauche = bete.global_basis.x.normalized()
	avant = bete.avant()
	var dos := _heros.global_position + Vector3.UP * 0.9
	var lance := Vector3.INF
	for l: Node3D in bete.lances:
		if lance == Vector3.INF or l.global_position.distance_to(dos) < lance.distance_to(dos):
			lance = l.global_position
	var entre := dos if lance == Vector3.INF else (dos + lance) / 2.0
	await _vue("bete-3-sur-le-dos", entre - avant * 6.5 + gauche * 4.5 + Vector3.UP * 4.5, entre, 55.0,
		"le héros sur son dos, près des lances (%d lances, porté : %s)" % [bete.lances.size(), bete.porte(_heros)])
	# 4. La tête de près (des deux côtés : on garde le meilleur).
	var tete: Vector3 = bete._os("Tete").origin
	avant = bete.avant()
	gauche = bete.global_basis.x.normalized()
	var devant := tete + avant * e * 0.6
	for cote in [["a", 0.7], ["b", -0.7]]:
		await _vue("bete-4-tete-" + cote[0], devant + (avant + gauche * float(cote[1])).normalized() * e * 5.5 + Vector3.UP * e * 0.4,
			devant - Vector3.UP * e * 0.35, 55.0, "la tête de près")


# --- Le labyrinthe (test_monde_labyrinthe.gd) -----------------------------------------

func _labyrinthe() -> void:
	var passage: Node = load("res://scripts/mondes/passage_monde.gd").de(_heros)
	print("commande : ", Commandes.executer("/monde labyrinthe"))
	for i in 1800:
		if passage.ailleurs() and not passage._en_route:
			break
		await physics_frame
	var monde: Node3D = passage.monde
	if monde == null or not passage.ailleurs():
		return _rate("le voyage au labyrinthe ne s'est pas fini")
	monde._avant = INF  # c'est nous qui le faisons mugir
	for ennemi: Node in monde.ennemis:
		ennemi.distance_detection = 0.0
	await _secondes(1.0)
	var murs: Node3D = monde.murs
	var la := func(p: Vector2, h: float) -> Vector3: return monde.to_global(Vector3(p.x, monde.terrain.hauteur(p.x, p.y) + h, p.y))
	# 1. D'en haut, avec la tour et son feu.
	var tour: Vector3 = monde.decor.to_global(monde.decor._centre("tour"))
	var haut := float(monde.decor._plan["tour_m"])
	await _vue("labyrinthe-1-d-en-haut", tour + Vector3(58.0, 88.0, 92.0), tour + Vector3.UP * haut * 0.35, 55.0,
		"d'en haut, avec la tour et son feu")
	await _vue("labyrinthe-1-tour-et-feu", tour + Vector3(26.0, haut + 16.0, 38.0), tour + Vector3.UP * haut * 0.75, 50.0,
		"la tour et son feu, de plus près")
	# 2. Un couloir avec le fil rouge.
	var fil: Node3D = monde.fil
	fil.couper()
	fil.nouer(Vector2(0, 58))
	var route: Array = murs.trajet(murs.case_de(0.0, 54.0), murs.case_de(0.0, -54.0)).slice(0, 6)
	for k in route.size() - 1:
		for i in 18:
			fil.suivre(murs.milieu(route[k]).lerp(murs.milieu(route[k + 1]), i / 18.0))
	var bout: Vector2 = murs.milieu(route[-1])
	var avant: Vector2 = murs.milieu(route[-2])
	_poser(la.call(bout.lerp(avant, 0.25), 0.1))
	await _secondes(1.0)
	var oeil: Vector2 = bout + (bout - avant).normalized() * 3.0  # derrière le héros, le fil qui revient vers l'entrée
	await _vue("labyrinthe-2-couloir-fil", la.call(oeil, 2.3), la.call(avant, 0.4), 62.0, "un couloir avec le fil rouge")
	# 3. Un mur qui sort de terre dans la poussière, près du héros (hors du fil, qui les tient).
	var tenues: Dictionary = fil.cases(murs)
	murs.mugir()
	var p3 := monde.to_local(_heros.global_position)
	var ici := Vector2(p3.x, p3.z)
	var choisi: RefCounted = null
	for p: RefCounted in murs.passages:
		if p.ouvert and not p.futur and not tenues.has(p.a) and not tenues.has(p.b) \
				and (choisi == null or p.ou.distance_to(ici) < choisi.ou.distance_to(ici)):
			choisi = p
	if choisi == null:
		return _rate("aucun mur ne va sortir de terre")
	print("le mur qui monte : %s, à %.1f m du héros" % [choisi.ou, choisi.ou.distance_to(ici)])
	# Le héros dans l'une des deux cases qu'il sépare, la caméra au fond de cette case.
	var case_heros: int = choisi.a if murs.milieu(choisi.a).distance_to(ici) < murs.milieu(choisi.b).distance_to(ici) else choisi.b
	var c: Vector2 = murs.milieu(case_heros)
	var de_cote := Vector2(1.0, 0.0) if choisi.travers else Vector2(0.0, 1.0)
	_poser(la.call(c.lerp(choisi.ou, 0.35) + de_cote * 2.6, 0.1))
	await _secondes(float(murs._reglages["annonce_s"]) + 1.1)
	var recul: Vector2 = c + (c - choisi.ou).normalized() * 2.6 - de_cote * 1.5
	await _vue("labyrinthe-3-mur-qui-sort", la.call(recul, 2.6), la.call(choisi.ou, 2.2), 66.0,
		"un mur qui sort de terre dans la poussière (sorti à %.0f %%)" % (choisi.haut * 100.0))
	for i in 600:
		if not murs.en_mouvement():
			break
		await physics_frame
	# 4. Un visage de marbre de près : le vivant (les deux faces : on garde la bonne).
	var bustes: Array = monde.decor.bustes
	if bustes.is_empty():
		return _rate("aucun visage de marbre")
	var buste: Node3D = bustes[0]
	for b: Node3D in bustes:
		if b.vivant:
			buste = b
	buste.set_physics_process(false)  # il ne se tourne plus pendant la photo
	var visage := buste.global_position + Vector3.UP * 0.9
	var vers := buste.global_basis.z.normalized()
	var flanc := buste.global_basis.x.normalized()
	_poser(visage + vers * 7.0 - Vector3.UP * 2.0)
	await _secondes(0.5)
	for cote in [["a", 1.0], ["b", -1.0]]:
		await _vue("labyrinthe-4-visage-" + cote[0], visage + vers * 2.6 * float(cote[1]) + flanc * 0.9 + Vector3.UP * 0.2, visage, 42.0,
			"un visage de marbre de près")


# --- Outils ------------------------------------------------------------------------------

func _poser(ou: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = ou
	_heros.reset_physics_interpolation()


## Un ennemi de la carte qui passe frapperait le héros ou entrerait dans l'image.
func _chasser_les_ennemis(pres_de: Vector3, sauf: Node) -> void:
	for ennemi: Node3D in get_nodes_in_group("ennemis"):
		if ennemi != sauf and ennemi.global_position.distance_to(pres_de) < 80.0:
			ennemi.queue_free()


func _secondes(s: float) -> void:
	for i in maxi(int(s * 60.0), 1):
		await physics_frame


func _rate(texte: String) -> void:
	_rates += 1
	print("GALERIE ECHEC : ", texte)


## Sans interface : ni calques 2D, ni textes posés dans le monde.
func _sans_interface() -> void:
	for n: Node in root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	# Les invites et les barres de vie au-dessus des têtes : leur code les rallume, on les rend transparentes.
	for n: Node in root.find_children("*", "Label3D", true, false):
		n.visible = false
		n.modulate.a = 0.0
		n.outline_modulate.a = 0.0
	for n: Node in root.find_children("*", "Sprite3D", true, false):
		if n.get_script() != null and "barre" in n.get_script().resource_path:
			n.visible = false
			n.modulate.a = 0.0
	for n: Node in root.get_children():
		if n is Control:
			n.visible = false


func _vue(nom: String, oeil: Vector3, vise: Vector3, champ: float, legende: String) -> void:
	var du_jeu := root.get_viewport().get_camera_3d()
	if du_jeu != null and du_jeu != _camera:
		_camera.environment = du_jeu.environment  # dans un autre monde, l'ambiance est sur la caméra du héros
		_camera.attributes = du_jeu.attributes
	_camera.fov = champ
	_camera.look_at_from_position(oeil, vise, Vector3.UP)
	_camera.make_current()
	_sans_interface()
	var t := Time.get_ticks_msec()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	if du_jeu != null and du_jeu != _camera and is_instance_valid(du_jeu):
		du_jeu.make_current()
	var chemin := _dossier.path_join(nom + ".jpg")
	if image == null or image.save_jpg(chemin, 0.92) != OK:
		return _rate("photo %s pas enregistrée" % nom)
	print("@@PHOTO VUE %s %s en %.1f s : %s" % [chemin, image.get_size(), (Time.get_ticks_msec() - t) / 1000.0, legende])
