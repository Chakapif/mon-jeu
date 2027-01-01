extends "res://scripts/test_mort_au_chateau.gd"
## La dernière charge dans la vraie quête 11 : l'histoire parle d'abord, le roi ensuite, et l'étape se finit.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_charge_quete_11.gd
## La partie part pour la gorge comme en jeu ; la nuit est avancée à l'arrivée du seigneur des morts, que
## l'essai abat. Ni les Premiers pas ni une autre quête à l'écran. « -- photos <dossier> », avec un écran :
## une image du départ et une de la traversée. Outils : test_mort_au_chateau.gd.

const Mission := preload("res://scripts/mission.gd")
const ORDRE := ["Roland prend le coup", "dit : roland : Lève ta garde", "Le roi se lève", "dit : osric : Mon cheval", "le héros monte à cheval",
	"dit : osric : Nous ne verrons", "dit : osric : Ceux qui tiennent debout", "part à cheval", "encerclés, ", "le cor sonne", "un cavalier seul paraît",
	"la nuit est tenue"]


func _lancer() -> void:
	root.disable_3d = OS.get_cmdline_user_args().size() >= 2  # rien n'est dessiné entre deux photos
	await _ouvrir_le_jeu()
	await _amener("11", "nuit")
	await _jusqu_au_siege()
	var nuit: Node3D = current_scene.nuit
	var charge: Node3D = nuit.get_node_or_null("DerniereCharge")
	_verifier(charge != null and nuit.vraie_mort(), "dans la gorge, la vraie nuit")
	_lignes.clear()
	nuit._passer(nuit.Acte.MINE)
	nuit.heure = nuit.suite.aube_s() - 100.0
	_verifier(await _jusqu_a(func() -> bool: return is_instance_valid(nuit.suite.seigneur), 20.0), "le seigneur des morts entre")
	await _secondes(15.0)
	Mission.blesser(nuit.suite.seigneur, 100000000, "heros", "l'essai")
	_verifier(await _jusqu_a(func() -> bool: return _ligne("se rangent devant") >= 0, 60.0), "l'histoire, puis le roi : les chevaux sont là")
	_heros().global_position = charge.cheval.global_position + Vector3(1.0, 0.1, 0.0)
	await _secondes(2.0)
	_rien_d_autre_a_l_ecran()
	await _photo_du_moment("quete11_en_selle")
	_verifier(await _jusqu_a(func() -> bool: return _ligne("part à cheval") >= 0, 30.0), "ils partent")
	await _secondes(7.0)
	var signes := get_nodes_in_group(&"signes_de_butin")
	_verifier(signes.all(func(s: Node) -> bool: return not s.visible), "en pleine charge, aucun signe de butin ne se montre (%d corps)" % signes.size())
	await _photo_du_moment("quete11_la_traversee")
	_verifier(await _jusqu_a(func() -> bool: return _ligne("la nuit est tenue") >= 0, 160.0), "la nuit est tenue")
	await _secondes(1.0)
	var places: Array = ORDRE.map(_ligne)
	var suivi := places.duplicate()
	suivi.sort()
	_verifier(not -1 in places and places == suivi, "chacun parle à son tour : %s" % [places])
	_verifier(_lignes.filter(func(l: String) -> bool: return "Mon cheval" in l and "dit :" in l).size() == 1, "chaque phrase est dite une seule fois")
	_verifier(_quete() == "11_la_nuit_du_grand_siege" and _etape() == "coffre", "l'étape est finie, la quête continue (%s)" % _etape())
	_finir()


func _ligne(morceau: String) -> int:
	for i in _lignes.size():
		if morceau in _lignes[i]:
			return i
	return -1


func _rien_d_autre_a_l_ecran() -> void:
	var textes: Array[String] = []
	for texte: Label in root.find_children("*", "Label", true, false):
		if texte.is_visible_in_tree() and ("Premiers pas" in texte.text or "Quête " in texte.text):
			textes.append(texte.text)
	_verifier(textes.all(func(t: String) -> bool: return not "Premiers pas" in t and (not "Quête " in t or "11" in t)),
		"ni Premiers pas, ni autre quête à l'écran : %s" % [textes])


func _photo_du_moment(nom: String) -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() < 2 or mots[0] != "photos":
		return
	DirAccess.make_dir_recursive_absolute(mots[1])
	root.disable_3d = false
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [mots[1], nom], 0.88)
	root.disable_3d = true
