extends "res://scripts/test_metiers.gd"
## =============================================================================
## test_cristal.gd — Ouvrir un filon, graver une rune, et la voir partir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cristal.gd
## Les gestes se font à la souris, avec de vrais clics et de vrais mouvements.

const GesteVeine := preload("res://scripts/geste_veine.gd")
const GesteTrace := preload("res://scripts/geste_trace.gd")
const Runes := preload("res://scripts/runes.gd")

var _prospecteur: Node
var _graveur: Node
var _pierre: Node3D
var _runes: Node
var _filon: StaticBody3D


func _lancer() -> void:
	await process_frame
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _recues.append(ligne))
	Catalogue.choisir_reglages("essai")
	_tester_les_donnees_du_cristal()
	_tester_la_veine()
	_tester_la_rune()
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.remove_from_group("ennemis")
	await _tester_les_filons_poses()
	await _tester_un_filon()
	await _tester_l_eclatement()
	await _tester_les_refus()
	await _tester_la_pierre()
	await _tester_la_gravure()
	await _tester_les_effets()
	await _tester_la_sauvegarde()
	auto.actif = false
	auto._automatique = false
	await _tester_les_autres_cartes()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _trouver() -> void:
	super()
	_prospecteur = _scene.get_node_or_null("Prospecteur")
	_graveur = _scene.get_node_or_null("Graveur")
	_pierre = _scene.get_node_or_null("PierreAGraver")
	_runes = _scene.get_node_or_null("Runes")


# --- Sans la carte ------------------------------------------------------------------

func _tester_les_donnees_du_cristal() -> void:
	print("\n-- Les réglages --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	var reglages := Metiers.reglages("graveur")
	var manquants: Array = []
	for element: Dictionary in reglages["elements"].values():
		for id: String in element["matieres"]:
			var objet := Catalogue.obtenir_objet(id)
			if objet.is_empty() or not ResourceLoader.exists(str(objet["icone"])):
				manquants.append(id)
	_verifier(manquants.is_empty(), "chaque matière existe et a son icône %s" % [manquants])
	_verifier(reglages["elements"].values().all(func(e: Dictionary) -> bool: return e["matieres"].has("cristal")),
		"chaque rune demande du cristal : le prospecteur sert au graveur")
	var toutes := {}
	var croises: Array = []
	for element: String in reglages["elements"]:
		for geste: String in reglages["gestes"]:
			var rune := Runes.rune_de(element, geste)
			toutes[str(rune)] = true
			for i in range(1, rune.size()):
				for point in GesteTrace.POINTS:
					if point == int(rune[i - 1]) or point == int(rune[i]):
						continue
					var pres := Geometry2D.get_closest_point_to_segment(GesteTrace.place(point),
						GesteTrace.place(int(rune[i - 1])), GesteTrace.place(int(rune[i])))
					if pres.distance_to(GesteTrace.place(point)) < float(reglages["trace"]["rayon_point"]) * 1.3:
						croises.append([element, geste, point])
	_verifier(toutes.size() == 9, "neuf runes, toutes différentes")
	_verifier(croises.is_empty(), "aucun trait ne passe sur un autre point %s" % [croises])


func _veine(graine := 3) -> GesteVeine:
	var tirage := RandomNumberGenerator.new()
	tirage.seed = graine
	return GesteVeine.new(Metiers.reglages("prospecteur")["veine"], Vector2(1.0, 0.8), tirage)


func _tester_la_veine() -> void:
	print("\n-- Le geste du prospecteur --")
	var veine := _veine()
	_verifier(veine.frapper(0.05) == "parfaite" and veine.frapper(0.05) == "", "en plein sur la lueur : parfait, et un seul coup compte")
	while veine.en_pause():
		veine.avancer(0.01)
	_verifier(veine.frapper(0.2) == "bonne", "à côté de vingt centimètres : bien")
	while veine.en_pause():
		veine.avancer(0.01)
	_verifier(veine.frapper(0.6) == "ratee" and not veine.en_levier, "à soixante centimètres : raté, et rien à faire éclater")
	while veine.en_pause():
		veine.avancer(0.01)
	_verifier(veine.fini() and veine.fissure.size() == 2 and not veine.eclate, "trois coups, et c'est fini")
	veine = _veine()
	var duree := 0.0
	while not veine.fini() and duree < 40.0:
		veine.avancer(0.02)
		duree += 0.02
	_verifier(veine.notes == ["ratee", "ratee", "ratee"], "sans frapper, la lueur s'éteint trois fois (%.1f s)" % duree)
	# Le levier.
	for cas: Array in [[0.4, false], [1.2, true]]:
		veine = _veine()
		for coup in 3:
			while veine.en_pause():
				veine.avancer(0.01)
			veine.frapper(0.0)
			if coup < 2:
				veine.lacher()
		var tenu := 0.0
		while tenu < cas[0]:
			veine.avancer(0.01)
			tenu += 0.01
		veine.lacher()
		while veine.en_pause():
			veine.avancer(0.01)
		_verifier(veine.fini() and veine.eclate == cas[1], "clic gardé %.1f s : %s" % [cas[0], "le filon éclate" if cas[1] else "récolte sûre"])
	# La lueur reste sur la face, et jamais là où c'est interdit.
	var dehors := 0
	var chemin := 0.0
	for graine in 40:
		var tirage := RandomNumberGenerator.new()
		tirage.seed = graine
		veine = GesteVeine.new(Metiers.reglages("prospecteur")["veine"], Vector2(1.0, 0.8), tirage,
			func(place: Vector2) -> bool: return absf(place.x) > 0.3)
		for i in 200:
			var avant := veine.pointe
			veine.avancer(0.02)
			chemin += avant.distance_to(veine.pointe)
			dehors += 1 if (veine.pointe / Vector2(1.0, 0.8)).length() > 1.001 or absf(veine.pointe.x) <= 0.3 else 0
	_verifier(dehors == 0, "la lueur ne sort jamais de la roche et ne passe pas derrière le héros")
	# Le héros s'est mis devant elle : elle ressort tout de suite.
	veine = _veine()
	veine.pointe = Vector2.ZERO
	veine.libre = func(place: Vector2) -> bool: return absf(place.x) > 0.3
	veine.avancer(0.02)
	_verifier(absf(veine.pointe.x) > 0.3, "cachée par le héros, elle ressort à côté de lui")
	_verifier(chemin / (40 * 200 * 0.02) > 0.25, "elle court vraiment (%.2f m/s)" % (chemin / (40 * 200 * 0.02)))


func _rune(element := "givre", geste := "dash") -> GesteTrace:
	var trace := GesteTrace.new(Metiers.reglages("graveur")["trace"], Runes.rune_de(element, geste))
	while trace.en_lecon():
		trace.avancer(0.01)
	return trace


func _tester_la_rune() -> void:
	print("\n-- Le geste du graveur --")
	var trace := GesteTrace.new(Metiers.reglages("graveur")["trace"], Runes.rune_de("givre", "dash"))
	trace.glisser(GesteTrace.place(trace.rune[0]))
	_verifier(trace.passes == 0 and trace.fautes == 0, "pendant la leçon, la main ne grave rien")
	for element: String in Metiers.reglages("graveur")["elements"]:
		for geste: String in Metiers.reglages("graveur")["gestes"]:
			trace = _rune(element, geste)
			for point: int in trace.rune:
				trace.glisser(GesteTrace.place(point))
			_verifier(trace.notes == ["parfaite"], "%s, %s : refaite en %d grands gestes, parfaite" % [element, geste, trace.rune.size()])
	trace = _rune("terre", "saut")
	trace.glisser(GesteTrace.place(trace.rune[0]))
	trace.lever()
	trace.glisser(GesteTrace.place(6))
	trace.glisser(GesteTrace.place(6) * 1.05)
	_verifier(trace.fautes == 1 and trace.mauvais == 6, "un point de travers : une seule faute, même si on y reste")
	trace.lever()
	for point: int in trace.rune.slice(1):
		trace.glisser(GesteTrace.place(point))
	_verifier(trace.notes == ["bonne"], "une faute, puis la suite : la rune tient")
	trace = _rune()
	for point in [3, 5, 6]:
		trace.lever()
		trace.glisser(GesteTrace.place(point))
	trace.lever()
	for point: int in trace.rune:
		trace.glisser(GesteTrace.place(point))
	_verifier(trace.notes == ["ratee"], "trois fautes : elle ne tient pas")
	trace = _rune()
	for i in 800:
		trace.avancer(0.01)
	_verifier(trace.notes == ["ratee"] and trace.fini(), "trop lent : elle s'éteint")


# --- Le filon -----------------------------------------------------------------------

func _souris(ou: Vector2) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)


func _droit_a(enfonce: bool, ou: Vector2) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = enfonce
	clic.position = ou
	root.push_input(clic, true)


func _tester_les_filons_poses() -> void:
	print("\n-- Les filons de la carte --")
	await _secondes(0.5)
	var filons: Array = _prospecteur.filons()
	_verifier(filons.size() == Metiers.reglages("prospecteur")["filons"].size(), "%d filons posés" % filons.size())
	var genes: Array = []
	var espace := _joueur.get_world_3d().direct_space_state
	for filon: StaticBody3D in filons:
		var forme := CylinderShape3D.new()
		forme.radius = 2.4
		forme.height = 1.6
		var requete := PhysicsShapeQueryParameters3D.new()
		requete.shape = forme
		requete.transform.origin = filon.global_position + Vector3.UP * 1.7
		requete.collision_mask = 1 | 4
		requete.exclude = [filon.get_rid(), _joueur.get_rid()]
		var touches := espace.intersect_shape(requete, 4)
		var hauteurs: Array = []
		for i in 8:
			var ou := filon.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * 2.4
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 8.0, ou + Vector3.DOWN * 8.0, 1, [filon.get_rid(), _joueur.get_rid()]))
			hauteurs.append(sol.get("position", Vector3.DOWN * 99.0).y)
		print("   filon %s : %.1f m de haut, sol de %.2f à %.2f, autour : %s" % [filon.global_position.snappedf(0.1), filon.hauteur(),
			hauteurs.min() - filon.global_position.y, hauteurs.max() - filon.global_position.y, touches.map(func(t: Dictionary) -> String: return str(t["collider"].name))])
		if not touches.is_empty() or hauteurs.max() - hauteurs.min() > 1.2:
			genes.append(filon.global_position.snappedf(0.1))
	_verifier(genes.is_empty(), "chacun est au sol, sur du plat, rien contre lui %s" % [genes])
	_filon = filons[0]
	_verifier(_filon.hauteur() > 1.6 and _filon.hauteur() < 3.2 and _filon.demi_largeur(Vector3.RIGHT) > 0.9, "une roche plus haute que le héros")


func _au_filon(filon := _filon) -> void:
	await _place(filon.global_position + Vector3(0.0, 0.0, 3.0))
	_viser(filon)
	await _images(2)


func _viser(filon: Node3D) -> void:
	var camera := root.get_camera_3d()
	camera.set_process(false)
	camera.get_parent().set_process(false)
	camera.get_parent().set_physics_process(false)
	camera.global_position = _joueur.global_position + Vector3(0.0, 2.6, 4.0)
	camera.look_at(filon.centre())


# Frappe chaque fois en plein sur la lueur. [param garder] : le dernier clic reste tenu.
func _bien_piocher(garder: bool, ecart := 0.0) -> int:
	var images := 0
	var camera := root.get_camera_3d()
	while _prospecteur.au_travail() and images < 1800:
		var geste: RefCounted = _prospecteur.geste
		if not geste.en_pause() and not geste.en_levier and geste.notes.size() < geste.coups():
			var ou := camera.unproject_position(_prospecteur._pointe + camera.global_basis.x * ecart)
			_droit_a(true, ou)
			if not garder or geste.notes.size() < geste.coups():
				_droit_a(false, ou)
		await physics_frame
		images += 1
	return images


func _tester_un_filon() -> void:
	print("\n-- Ouvrir un filon --")
	await _au_filon()
	if _sac.compter("pioche") == 0:
		_verifier(not _prospecteur.ouvrir(_filon), "sans pioche, rien")
		_sac.ajouter("pioche", 1)
	await _secondes(0.4)
	_verifier(_filon.has_node("SigneButin") and _filon.get_node("SigneButin/Invite").visible
		and "ouvrir le filon" in _filon.get_node("SigneButin/Invite").text, "tout près, l'invite dit : ouvrir le filon")
	var avant := _sac.compter("cristal")
	_recues.clear()
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(root.get_camera_3d().unproject_position(_filon.centre()))
	_verifier(_prospecteur.au_travail(), "un clic droit dessus : le geste commence")
	await _images(25)
	_verifier(_geste_joue("Pickaxing"), "la pioche est levée : %s" % _joueur.get_node("AnimationPlayer").current_animation)
	_verifier(_filon.roche.material_overlay != null and float(_filon._peinture.get_shader_parameter("lueur")) > 0.3, "la lueur brille dans la roche")
	var pointe: Vector3 = _prospecteur._pointe
	_verifier(_filon.distance_bord(pointe) < 0.6 and pointe.y > _filon.global_position.y, "elle est sur la roche")
	_verifier(_prospecteur._se_voit(_prospecteur.geste.pointe), "et le héros ne la cache pas")
	var images := await _bien_piocher(false)
	_verifier(_sac.compter("cristal") == avant + 6, "trois coups parfaits, clic lâché : 6 cristaux (%d)" % (_sac.compter("cristal") - avant))
	_verifier(images < 60 * 7, "le tout en %.1f s" % (images / 60.0))
	_verifier("parfaite, parfaite, parfaite" in _trace("[metier] filon ouvert"), "au journal : %s" % _trace("[metier] filon ouvert"))
	_verifier(Metiers.points(root, "prospecteur") == 6, "six points de prospecteur")
	_verifier(not _filon.pret and not _filon.cristaux.visible and _filon.roche.visible, "la roche reste, sans ses cristaux")
	_verifier(not _prospecteur.ouvrir(_filon), "vide, il ne se rouvre pas")
	_filon._attente = 0.05
	await _secondes(0.3)
	_verifier(not _filon.pret, "il ne repousse pas sous les yeux du héros")
	await _place()
	await _images(5)
	_verifier(_filon.pret and _filon.cristaux.visible, "loin de lui, il revient")


func _tester_l_eclatement() -> void:
	print("\n-- Le faire éclater --")
	var eclat: Dictionary = Metiers.reglages("prospecteur")["eclat"]
	for cas: Array in [["dehors", 12], ["dedans", 6]]:
		_filon.revenir()
		await _au_filon()
		var ennemi := _ennemi()
		ennemi.global_position = _filon.global_position + Vector3(2.6, 0.2, 0.0)
		await _images(2)
		var vie: int = ennemi.personnage.obtenir_pv()
		_donnees.personnage.modifier_pv(100000)
		var pv: int = _donnees.personnage.obtenir_pv()
		var avant := _sac.compter("cristal")
		_verifier(_prospecteur.ouvrir(_filon), "un filon tout neuf")
		await _images(5)
		await _bien_piocher(true)
		_verifier(_sac.compter("cristal") == avant and _scene.has_node("Eclatement"), "clic gardé : zone rouge, rien dans le sac encore")
		if cas[0] == "dehors":
			_joueur.global_position += Vector3(0.0, 0.0, 6.0)
		await _secondes(float(eclat["meche_s"]) + 0.2)
		_verifier(_sac.compter("cristal") == avant + cas[1], "resté %s : %d cristaux" % [cas[0], _sac.compter("cristal") - avant])
		_verifier(ennemi.personnage.obtenir_pv() < vie, "l'ennemi attiré là est blessé (%d)" % (vie - ennemi.personnage.obtenir_pv()))
		if cas[0] == "dehors":
			_verifier(_donnees.personnage.obtenir_pv() == pv, "le héros n'a rien")
		else:
			_verifier(_donnees.personnage.obtenir_pv() < pv and _donnees.personnage.est_vivant(), "le héros perd de la vie (%d sur %d)" % [pv - _donnees.personnage.obtenir_pv(), pv])
		_verifier(not _filon.roche.visible and _filon._forme.disabled and _filon._eclats.size() == _filon.ECLATS, "la roche est en morceaux, on passe")
		ennemi.free()
		await _secondes(0.5)
	_filon.revenir()
	_verifier(_filon.roche.visible and not _filon._forme.disabled and _filon._eclats.is_empty(), "revenu entier")


func _tester_les_refus() -> void:
	print("\n-- Ce qui l'arrête --")
	await _au_filon()
	var avant := _sac.vers_dictionnaire()
	_verifier(_prospecteur.ouvrir(_filon), "il commence")
	await _images(12)
	_droit_a(true, root.get_camera_3d().unproject_position(_prospecteur._pointe))
	_droit_a(false, Vector2.ZERO)
	await _images(5)
	_joueur.global_position += Vector3(0.5, 0.0, 0.0)
	await _images(3)
	_verifier(not _prospecteur.au_travail() and "a bougé" in _trace("[metier] filon laissé"), "bouger l'arrête")
	_verifier(_filon.pret and _filon.roche.material_overlay == null and _sac.vers_dictionnaire() == avant, "le filon reste entier, le sac pareil")
	_verifier(_joueur.get_node("Knight").find_child("OutilDeMetier", true, false) == null, "la pioche est rangée")
	_prospecteur.ouvrir(_filon)
	await _images(12)
	var rates := _sac.compter("pierre")
	await _bien_piocher(false, 0.7)
	_verifier(_sac.compter("pierre") == rates + 1, "trois coups à côté : une pierre quand même")
	_filon.revenir()


# --- La pierre à graver ----------------------------------------------------------------

func _a_la_pierre() -> void:
	await _place(_pierre.global_position + Vector3(0.0, 0.0, -1.8))


func _pour(element: String) -> void:
	_remplir(Metiers.reglages("graveur")["elements"][element])


func _tester_la_pierre() -> void:
	print("\n-- La pierre à graver --")
	await _a_la_pierre()
	_verifier(_pierre.a_portee(), "on se tient devant la pierre (%s)" % _pierre.global_position.snappedf(0.1))
	_verifier(_pierre.global_position.distance_to(_enclume.global_position) > 2.5, "elle ne gêne pas l'enclume")
	_pour("givre")
	var fenetre: CanvasLayer = _pierre.fenetre
	var camera := root.get_camera_3d()
	camera.global_position = _joueur.global_position + Vector3(0.0, 2.2, -2.5)
	camera.look_at(_pierre.global_position + Vector3.UP * 0.7)
	await physics_frame
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(_pierre.global_position + Vector3.UP * 0.7))
	_verifier(fenetre.est_ouverte(), "clic droit : la fenêtre s'ouvre")
	await _images(3)
	_verifier(fenetre.liste.find_children("*", "Button", true, false).size() == 3
		and fenetre._detail.find_children("*", "Button", true, false).size() == 3, "trois gestes, trois éléments")
	_verifier(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(fenetre.panneau.get_global_rect()), "elle tient à l'écran")
	fenetre.choisir("dash", "foudre")
	await _images(2)
	_verifier(fenetre.bouton_agir.disabled and "Il manque" in fenetre._raison.text, "sans os foudroyé : %s" % fenetre._raison.text)
	fenetre.choisir("dash", "givre")
	await _images(2)
	_verifier(not fenetre.bouton_agir.disabled, "le givre est prêt")
	fenetre.bouton_agir.pressed.emit()
	_verifier(not fenetre.est_ouverte() and _graveur.au_travail(), "« Graver » la ferme, la rune s'allume")
	await _images(20)
	_verifier(_geste_joue("Working_A"), "le héros travaille : %s" % _joueur.get_node("AnimationPlayer").current_animation)
	_joueur.global_position += Vector3(0.0, 0.0, -0.5)
	await _images(3)
	_verifier(not _graveur.au_travail() and _sac.compter("cristal") == 6, "parti pendant la leçon : rien n'est perdu")


# Refait la rune à la souris, sur le panneau. [param faux] : des points de travers d'abord.
func _bien_graver(faux: Array = []) -> void:
	while _graveur.au_travail() and _graveur.geste.en_lecon():
		await physics_frame
	var panneau: Control = _graveur._panneau
	var dessin: Control = panneau._dessin
	var ou := func(point: int) -> Vector2:
		return dessin.get_global_transform() * (dessin.size / 2.0 + GesteTrace.place(point) * panneau.RAYON)
	for point: int in faux:
		_droit_a(true, ou.call(point))
		_droit_a(false, ou.call(point))
		await physics_frame
	var rune: Array = _graveur.geste.rune
	_droit_a(true, ou.call(rune[0]))
	for point: int in rune.slice(1):
		await physics_frame
		_souris(ou.call(point))
	_droit_a(false, ou.call(rune[-1]))
	while _graveur.au_travail():
		await physics_frame


func _tester_la_gravure() -> void:
	print("\n-- Graver --")
	await _a_la_pierre()
	_pour("givre")
	_recues.clear()
	_verifier(_graveur.graver("dash", "givre", _pierre.global_position), "la rune s'allume")
	await _bien_graver()
	_verifier(Runes.lire(root) == {"dash": {"element": "givre", "pure": true}}, "sans faute : dash, givre, pure %s" % [Runes.lire(root)])
	_verifier(_sac.compter("cristal") == 0 and _sac.compter("crane_intact") == 0, "les matières sont parties")
	_verifier("gravé : dash de givre, pure" in _trace("[metier] gravé : "), "au journal : %s" % _trace("[metier] gravé : "))
	_verifier(Metiers.points(root, "graveur") == 2, "deux points de graveur")
	_verifier("déjà pure" in _graveur.refus("dash", "givre"), "la même, déjà pure, est refusée")
	_verifier(_graveur.effacerait("saut") == "dash", "Apprenti : une autre rune effacerait celle-là")
	_pour("terre")
	_graveur.graver("saut", "terre", _pierre.global_position)
	await _bien_graver([3])
	_verifier(Runes.lire(root) == {"saut": {"element": "terre", "pure": false}}, "une faute : elle tient, sans être pure, et remplace l'autre %s" % [Runes.lire(root)])
	_verifier(Metiers.rang(root, "graveur") == 1 and _graveur.places() == 2, "Compagnon : deux runes à la fois")
	_pour("foudre")
	_graveur.graver("parade", "foudre", _pierre.global_position)
	await _bien_graver([3, 5, 1])
	_verifier(not Runes.lire(root).has("parade") and _sac.compter("cristal") == 3, "trois fautes : pas de rune, la moitié des cristaux perdue")
	_pour("foudre")
	_graveur.graver("parade", "foudre", _pierre.global_position)
	await _bien_graver()
	_verifier(Runes.lire(root).keys() == ["saut", "parade"], "la seconde s'ajoute %s" % [Runes.lire(root)])


# --- En combat ---------------------------------------------------------------------------

func _tester_les_effets() -> void:
	print("\n-- Les runes en combat --")
	await _place()
	var parties: Array = []
	_runes.partie.connect(func(geste: String, element: String, touches: int) -> void: parties.append([geste, element, touches]))
	Runes.graver(root, "dash", "givre", false, 3)
	var ennemi := _ennemi()
	ennemi.process_mode = Node.PROCESS_MODE_INHERIT
	ennemi.set_physics_process(false)
	await _images(3)
	var combat: Node = _joueur.get_node("CombatJoueur")
	combat.capacite_appliquee.emit(Catalogue.obtenir_capacite("dash"))
	_verifier(parties == [["dash", "givre", 1]], "un dash : le sol gèle, un ennemi pris %s" % [parties])
	var controles: Node = ennemi.get_node_or_null("Controles")
	if controles == null:
		controles = load("res://scripts/controles_ennemi.gd").de(ennemi)
	_verifier(controles._ralenti > 0.0, "il est ralenti (%.1f s)" % controles._ralenti)
	_verifier(_scene.has_node("RuneAuSol"), "la rune se voit au sol")
	combat.capacite_appliquee.emit(Catalogue.obtenir_capacite("dash"))
	_verifier(parties.size() == 1, "elle se repose : un second dash ne fait rien")
	# La parade.
	var vie: int = ennemi.personnage.obtenir_pv()
	combat.coup_pare.emit()
	_verifier(parties[-1] == ["parade", "foudre", 1] and ennemi.personnage.obtenir_pv() < vie,
		"un coup paré : l'éclair frappe (%d)" % (vie - ennemi.personnage.obtenir_pv()))
	# Le saut, avec la vraie touche.
	var avant := parties.size()
	Input.action_press("sauter")
	await _images(3)
	Input.action_release("sauter")
	await _secondes(1.6)
	_verifier(parties.size() == avant + 1 and parties[-1][0] == "saut", "un vrai saut : elle part quand on retombe %s" % [parties.slice(avant)])
	await _secondes(1.3)
	_verifier(not _scene.has_node("RuneAuSol"), "les runes au sol se sont effacées")
	avant = parties.size()
	_joueur.global_position += Vector3.UP * 1.2
	_runes._repos.clear()
	await _secondes(1.0)
	_verifier(parties.size() == avant, "tomber sans sauter ne fait rien")
	# Le vrai bouclier, avec un vrai coup.
	_runes._repos.clear()
	combat._bouclier = 1.0
	_verifier(combat.bloque_le_coup() and parties.size() == avant + 1 and parties[-1][0] == "parade", "le vrai bouclier la fait partir")
	combat._bouclier = 0.0
	ennemi.free()
	var sans := parties.size()
	_runes._repos.clear()
	combat.coup_pare.emit()
	_verifier(parties.size() == sans + 1 and parties[-1][2] == 0, "sans ennemi, elle part pour rien, sans erreur")


func _tester_la_sauvegarde() -> void:
	print("\n-- Ce qui reste --")
	var auto: Node = root.get_node("Sauvegarde")
	var avant := Runes.lire(root)
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	auto.compte = {}
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	_verifier(Runes.lire(root) == avant and avant.size() == 3, "relues après avoir quitté %s" % [Runes.lire(root)])
	auto.compte[Runes.COMPTE]["manche"] = auto.manche() - 1
	_verifier(Runes.lire(root).is_empty(), "une nouvelle manche les efface")
	_verifier(Metiers.points(root, "graveur") > 0, "le savoir du graveur, non")
	auto.compte[Runes.COMPTE] = {"manche": auto.manche(), "gestes": {"dash": 3, "vol": {"element": "givre"}, "saut": {"element": "eau"}}}
	_verifier(Runes.lire(root).is_empty(), "des runes illisibles : aucune, sans erreur")
	_scene.free()


func _tester_les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes --")
	for carte: Array in [["res://scenes/main.tscn", "carte de jeu"], ["res://scenes/jeanzantest.tscn", "Jeanzantest"]]:
		await _ouvrir_scene(carte[0])
		_trouver()
		_verifier(_prospecteur == null and _graveur == null and _pierre == null and _runes == null
			and get_nodes_in_group("filons").is_empty(), "%s : ni filon, ni pierre, ni rune" % carte[1])
		_scene.free()
		await process_frame
