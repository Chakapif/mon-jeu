extends SceneTree
## =============================================================================
## test_signes_realistes.gd — Les signes en fer forgé : là, et nulle part ailleurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_signes_realistes.gd
## Carte d'essai : chaque signe garde sa place, sa durée, son texte et sa couleur ; seule
## l'image change. Carte de jeu et Jeanzantest, chargées pour de vrai : rien ne bouge.

const Cartes := preload("res://scripts/cartes.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const SigneAlerte := preload("res://scripts/signe_alerte.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const SigneDepecage := preload("res://scripts/signe_depecage.gd")
const Meteorite := preload("res://scripts/meteorite.gd")
const ANCIENNE_BARRE := "res://scripts/barre_vie_ennemi.gdshader"
const ANCIEN_NIVEAU := "res://scenes/effets/montee_niveau.tscn"
const ANCIENNE_METEORITE := "res://scripts/meteorite_vue.gd"

var _nb := 0
var _echecs := 0
var _joueur: Node3D
var _donnees: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 20 and current_scene != null and current_scene.is_node_ready() \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	_joueur.set_physics_process(false)
	await _images(5)


func _lancer() -> void:
	print("=== Signes réalistes ===")
	root.size = Vector2i(1280, 720)
	_donnees = root.get_node("Joueur")
	_verifier(load("res://scripts/signes/premier_dessin.gd").can_instantiate(), "le premier dessin du chargement s'ouvre")
	await _ouvrir("essai")
	await _sur_la_carte_d_essai()
	for carte in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		await _comme_avant(carte)
	print("%d vérifications, %d échec(s)" % [_nb, _echecs])
	quit(1 if _echecs else 0)


# --- La carte d'essai --------------------------------------------------------------

func _sur_la_carte_d_essai() -> void:
	print("-- Carte d'essai --")
	_verifier(Signes.actif(), "système allumé")
	for genre: String in Signes.reglages()["signes"]:
		for style in Signes.STYLES:
			var ligne: Dictionary = Signes.reglages()["signes"][genre][style]
			_verifier(ResourceLoader.exists(Signes.DOSSIER % ligne["planche"]), "« %s », %s : sa planche existe" % [genre, style])
	await _les_appels()
	await _le_butin()
	_le_depecage()
	_les_quetes()
	await _les_chiffres()
	_le_pointeur()
	_la_barre()
	await _le_niveau()
	await _la_meteorite()
	_la_mort()


func _les_appels() -> void:
	var corps := Node3D.new()
	current_scene.add_child(corps)
	for cas: Array in [["!", "appel"], ["?", "perdu"]]:
		SigneAlerte.poser(corps, cas[0], Color.WHITE)
		var lettre: Label3D = corps.get_node("SigneAlerte")
		var signe: MeshInstance3D = lettre.get_node_or_null(Signes.NOM)
		_verifier(lettre.text == cas[0] and signe != null and signe.get_meta("genre") == cas[1],
			"« %s » : le texte reste, un signe « %s » le dessine" % cas)
		_verifier(lettre.layers == 0 and lettre.visible, "l'ancienne lettre n'est plus dessinée")
		_verifier(is_equal_approx(lettre.position.y, SigneAlerte.HAUTEUR), "à la même hauteur")
		await create_timer(0.6).timeout
		_verifier(is_instance_valid(signe) and signe.material_override.get_shader_parameter("age") > 0.4
			and signe.material_override.get_shader_parameter("fin") < 0.01, "à mi-vie : entier")
		await create_timer(SigneAlerte.DUREE - 0.5).timeout
		_verifier(corps.get_child_count() == 0, "il part au bout de %.1f s, comme avant" % SigneAlerte.DUREE)
	corps.free()


# Une bête à dépecer : un autre signe que le losange, plus petit, que le décor cache.
func _le_depecage() -> void:
	var corps := Node3D.new()
	current_scene.add_child(corps)
	SigneButin.poser(corps, "commun", "Clic droit : fouiller")
	var losange: ShaderMaterial = corps.get_node("SigneButin").get_node(Signes.NOM).material_override
	SigneDepecage.poser(corps, "Clic droit : dépecer (tué à l'arme)")
	var lettre: Label3D = corps.get_node("SigneDepecage")
	var matiere: ShaderMaterial = lettre.get_node(Signes.NOM).material_override
	_verifier(matiere.get_shader_parameter("planche") != losange.get_shader_parameter("planche"),
		"dépeçage : ce n'est pas le dessin du butin")
	_verifier(float(matiere.get_shader_parameter("taille")) < float(losange.get_shader_parameter("taille")) * 0.6,
		"il est nettement plus petit (%.3f contre %.3f)" % [matiere.get_shader_parameter("taille"), losange.get_shader_parameter("taille")])
	_verifier(matiere.shader == Signes.SIGNE and not lettre.no_depth_test, "le décor le cache : rien à travers les murs")
	_verifier(not lettre.get_node("Invite").visible, "de loin, il ne dit rien")
	SigneDepecage.montrer_portee(corps, true)
	_verifier(lettre.get_node("Invite").visible and "dépecer" in lettre.get_node("Invite").text, "à portée, l'invite dit quoi faire")
	_verifier(float(matiere.get_shader_parameter("taille")) < float(losange.get_shader_parameter("taille")), "même de près, plus petit que le losange")
	SigneDepecage.retirer(corps)
	_verifier(not corps.has_node("SigneDepecage") and corps.has_node("SigneButin"), "retiré, le losange reste")
	corps.free()


func _le_butin() -> void:
	var corps := Node3D.new()
	current_scene.add_child(corps)
	for rarete in ["commun", "peu_commun", "rare", "epique", "legendaire"]:
		SigneButin.poser(corps, rarete, "F : fouiller")
		var lettre: Label3D = corps.get_node("SigneButin")
		var matiere: ShaderMaterial = lettre.get_node(Signes.NOM).material_override
		_verifier(matiere.get_shader_parameter("couleur").is_equal_approx(Color(Catalogue.obtenir_rarete(rarete)["couleur"])),
			"butin « %s » : la pierre a la couleur de la rareté" % rarete)
		_verifier(matiere.shader == Signes.SIGNE_DEVANT and matiere.get_shader_parameter("fixe") == 1.0,
			"vu à travers le décor, de la même taille de loin")
		var loin: float = matiere.get_shader_parameter("taille")
		SigneButin.montrer_portee(corps, true)
		_verifier(matiere.get_shader_parameter("taille") > loin and lettre.get_node("Invite").visible,
			"à portée : il grossit et dit quoi faire")
		SigneButin.taire(corps)
		_verifier(not lettre.get_node("Invite").visible, "il se tait quand le clic prendrait un autre corps")
		SigneButin.retirer(corps)
		_verifier(corps.get_child_count() == 0, "retiré")
	corps.free()
	await _images(2)


func _les_quetes() -> void:
	var vus := 0
	for pnj in get_nodes_in_group("pnj_amicaux"):
		var marque: Label3D = pnj.get_node("Marque")
		var signe := marque.get_node_or_null(Signes.NOM)
		if marque.text != "":
			vus += 1
			_verifier(signe != null and signe.get_meta("genre") == ("quete_a_donner" if marque.text == "!" else "quete_a_rendre"),
				"%s : « %s » en fer" % [pnj.id_pnj, marque.text])
		else:
			_verifier(signe == null, "%s : rien à dire, aucun signe" % pnj.id_pnj)
	_verifier(vus > 0, "au moins une quête à prendre au départ")


func _les_chiffres() -> void:
	var chiffres: Node = current_scene.get_node("ChiffresDegats")
	_verifier(chiffres._habit != null, "chiffres en métal")
	var cible: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return "personnage" in e and e.has_node("BarreVie"))[0]
	cible.set_physics_process(false)
	cible.global_position = _joueur.global_position + _devant() * 5.0
	await _images(2)
	_donnees.coup_donne.emit(cible, "boule_de_feu", 87, 87, "", true)
	_donnees.coup_donne.emit(cible, "auto_attaque", 12, 12, "", false)
	await _images(2)
	var actifs: Array = chiffres._actifs
	_verifier(actifs.size() == 2 and actifs[0].texte == "87" and actifs[0].sorte == "critique",
		"coup critique : « 87 » sans « ! », avec son entaille")
	_verifier(actifs[1].texte == "12" and actifs[1].taille == roundi(float(chiffres.reglages["styles"]["auto"]["taille"])),
		"coup automatique : même taille qu'avant")
	_verifier(actifs[0].largeur > 0.0 and actifs[0].ecran != Vector2.INF, "posé à l'écran")
	for sorte: String in chiffres.reglages["styles"]:
		_verifier(Signes.reglages()["chiffres"]["styles"].has(sorte), "« %s » a son métal" % sorte)


func _le_pointeur() -> void:
	var curseur: Node = current_scene.get_node("Curseur")
	for forme: String in curseur.FORMES:
		var cote := 54
		var image: Image = curseur.image_de(forme, cote)
		var pointe := Vector2(curseur.reglages[forme]["pointe"][0], curseur.reglages[forme]["pointe"][1]) * cote
		_verifier("signes" in String(curseur.reglages[forme]["image"]) and image.get_pixelv(Vector2i(pointe)).a > 0.5,
			"pointeur « %s » : en fer, et l'endroit qui clique est sur le dessin" % forme)
	_verifier(curseur.cote_pour(720) == 36, "même taille qu'avant")


func _la_barre() -> void:
	var ennemi := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.has_node("BarreVie"))[0] as Node3D
	var barre: BarreVieEnnemi = ennemi.get_node("BarreVie")
	_verifier(barre.material_override.shader == Signes.BARRE, "barre de vie dans son cadre de fer")
	var maximum: int = ennemi.personnage.obtenir_pv_max()
	ennemi.personnage.definir_pv(maxi(maximum / 2, 1))
	_verifier(absf(barre.obtenir_ratio() - 0.5) < 0.05 and barre.visible, "elle suit toujours la vie")
	_verifier(barre.material_override.get_shader_parameter("couleur_vie") == barre.couleur_vie, "et garde sa couleur")


func _le_niveau() -> void:
	var effet: Node = _joueur.get_node("EffetNiveau")
	effet._jouer()
	await _images(2)
	var volutes: Node = effet._effet
	_verifier(volutes.scene_file_path != ANCIEN_NIVEAU and volutes.get_parent() == _joueur, "niveau : les volutes, sur le héros")
	effet._jouer()
	await _images(2)
	_verifier(not is_instance_valid(volutes) and is_instance_valid(effet._effet), "deux niveaux de suite : un seul effet")
	await create_timer(2.0).timeout
	_verifier(not is_instance_valid(effet._effet), "il se retire seul")


func _la_meteorite() -> void:
	var ici := _joueur.global_position + _devant() * 14.0
	var chute: Node3D = Meteorite.lancer(current_scene, ici)
	await _images(3)
	var vue: Node3D = chute.get_child(0)
	_verifier(vue.get_script().resource_path == "res://scripts/signes/meteorite_relief.gd", "météorite : en vraie roche")
	_verifier(vue._marques.is_empty(), "plus de disque ni de liseré rouge au sol")
	var annonce: Node3D = vue._annonce
	_verifier(annonce.geste == "esquiver", "annoncée comme un coup à esquiver")
	_verifier(annonce.is_in_group("annonce_sol"), "l'écran ne tremble pas pendant qu'on la lit")
	var bord := 0.0
	for boucle: PackedVector2Array in annonce._contours:
		for point in boucle:
			bord = maxf(bord, point.length())
	_verifier(absf(bord - float(chute.reglages["rayon_m"])) < 0.05,
		"le bord dessiné est le bord qui blesse (%.2f m sur %.2f)" % [bord, float(chute.reglages["rayon_m"])])
	while chute.etape == chute.Etape.ANNONCE:
		await physics_frame
	await _images(10)
	_verifier(vue.has_node("Cratere") and vue.has_node("Pierres"), "le choc laisse son cratère et ses pierres")
	_verifier(not vue._chute.get_node("Rocher").visible, "le bloc a éclaté")
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "l'annonce est finie")
	chute.queue_free()
	await _images(3)
	_verifier(not is_instance_valid(vue), "tout part avec elle")


func _la_mort() -> void:
	var retour := _retour()
	retour._creer_voile()
	_verifier(retour._voile.material != null and retour._texte.material != null, "écran de mort : fumée et braise")
	_verifier(retour._texte.text == retour.TEXTE and retour._voile.color.a == 0.0, "mêmes mots, invisible au départ")
	retour._voile.get_parent().free()
	retour._voile = null
	retour._texte = null


# --- Les deux autres cartes ----------------------------------------------------------

func _comme_avant(carte: String) -> void:
	print("-- %s --" % carte)
	_verifier(not Signes.actif(), "système éteint")
	_verifier(not current_scene.has_node("PremierDessin"), "rien à préparer au chargement")
	var corps := Node3D.new()
	current_scene.add_child(corps)
	SigneAlerte.poser(corps)
	var alerte: Label3D = corps.get_node("SigneAlerte")
	_verifier(not alerte.has_node(Signes.NOM) and alerte.layers == 1 and alerte.modulate == Color(1.0, 0.25, 0.15), "« ! » d'origine")
	SigneButin.poser(corps, "rare", "F : fouiller")
	var butin: Label3D = corps.get_node("SigneButin")
	_verifier(not butin.has_node(Signes.NOM) and butin.layers == 1, "« ✦ » d'origine")
	_verifier(butin.get_node("Invite").font == null and butin.get_node("Invite").modulate == Color.WHITE, "invite d'origine")
	corps.free()
	for pnj in get_nodes_in_group("pnj_amicaux"):
		var marque: Label3D = pnj.get_node("Marque")
		_verifier(not marque.has_node(Signes.NOM) and marque.layers == 1, "%s : marque de quête d'origine" % pnj.id_pnj)
	for texte: Label3D in current_scene.find_children("Invite", "Label3D", true, false):
		_verifier(texte.font == null, "%s : texte d'origine" % texte.get_parent().name)
	var chiffres := current_scene.get_node_or_null("ChiffresDegats")
	_verifier(chiffres == null or chiffres._habit == null and chiffres._dessin.material == null, "chiffres d'origine")
	var curseur := current_scene.get_node_or_null("Curseur")
	var images: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/curseurs.json"))
	_verifier(curseur == null or curseur.reglages == images, "pointeurs d'origine")
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.has_node("BarreVie"):
			_verifier(ennemi.get_node("BarreVie").material_override.shader.resource_path == ANCIENNE_BARRE, "barre de vie d'origine")
			break
	var effet: Node = _joueur.get_node("EffetNiveau")
	_verifier(Signes.scene_de_niveau(self, effet.scene_effet) == effet.scene_effet
		and effet.scene_effet.resource_path == ANCIEN_NIVEAU, "montée de niveau d'origine")
	var chute: Node3D = Meteorite.lancer(current_scene, _joueur.global_position + _devant() * 14.0)
	await _images(2)
	_verifier(chute.get_child(0).get_script().resource_path == ANCIENNE_METEORITE, "météorite d'origine")
	chute.free()
	var retour := _retour()
	if retour != null:
		retour._creer_voile()
		_verifier(retour._voile.material == null and retour._texte.material == null
			and retour._texte.get_theme_color("font_color") == Color(0.8, 0.15, 0.12), "écran de mort d'origine")
		retour._voile.get_parent().free()
		retour._voile = null
		retour._texte = null


func _retour() -> Node:
	for n in _joueur.find_children("*", "", true, false):
		if n.has_method("_creer_voile"):
			return n
	return null


func _devant() -> Vector3:
	var vers: Vector3 = -_joueur.get_node("CameraPivot").global_basis.z
	return Vector3(vers.x, 0.0, vers.z).normalized()
