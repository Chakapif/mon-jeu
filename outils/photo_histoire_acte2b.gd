extends SceneTree
## =============================================================================
## photo_histoire_acte2b.gd — La nuit du grand siège, deux images pour le juge
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_histoire_acte2b.gd -- dossier
## Le grand siège seul (banc.gd), au moment du bélier, avec le script de la quête 11
## (nuit_de_la_gorge.gd) : la poterne ouverte de l'intérieur, Gaspard dehors, son fils
## couché devant l'armée (gaspard.jpg). Puis la pierre de Roland, son nom gravé (pierre.jpg).
## Enfin la carte d'essai : la dernière des six vagues devant le château, Thibault seul dans
## la brèche (chateau.jpg).
## N'écrit que ces images ; ce qui se passe est au journal.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const NuitDeLaGorge := preload("res://scripts/histoire_acte2b/nuit_de_la_gorge.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const TAILLE := Vector2i(1920, 1017)
const CARTE := "res://scenes/essai.tscn"

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	root.add_child(banc)
	current_scene = banc
	var nuit: Node3D = banc.nuit
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(nuit).est_prete():
			break
	nuit.aller_au_moment(PackedStringArray(["belier"]))
	var memoire = root.get_node("Joueur").histoire
	memoire.noter("paye:mercenaires", 400)
	memoire.noter("sauve:enfant")
	var script: Node = NuitDeLaGorge.new()
	var fiche := Recit.par_numero(11)
	var etape: Dictionary = fiche["etapes"][1].duplicate(true)
	etape["reglages"]["gaspard_apres_s"] = 1.0
	etape["reglages"]["gaspard_tombe_s"] = 600.0
	script.etape = etape
	script.reglages = etape["reglages"]
	script.quete = str(fiche["id"])
	root.add_child(script)
	script._commencer()
	script._gaspard_dans = 1.0  # le bélier est déjà là : l'acte est passé avant le script
	for i in 60 * 6:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
	var seuil: Vector3 = nuit.to_global(Nuit.POTERNE_OU)
	banc.heros.global_position = seuil + Vector3(0.0, 0.0, 2.5)
	var oeil := Camera3D.new()
	banc.add_child(oeil)
	oeil.global_position = seuil + Vector3(1.2, 1.7, 2.0)
	oeil.look_at(seuil + Vector3(0.0, 0.8, -9.0))
	oeil.fov = 60.0
	oeil.make_current()
	await _photo("gaspard")
	# L'aube : la pierre de Roland, son nom gravé, Roland couché à côté.
	nuit.aller_au_moment(PackedStringArray(["charge"]))
	for i in 60 * 3:
		await physics_frame
	var lieu := banc.heros.global_position
	var pierre := _pierre(banc, lieu + Vector3(0.0, 0.0, -3.0))
	script.figurant("pnj_maitre_d_armes", lieu + Vector3(1.4, 0.0, -2.0), true)
	oeil.global_position = lieu + Vector3(-1.5, 1.6, 1.5)
	oeil.look_at(pierre.global_position + Vector3(0.0, 1.0, 0.0))
	await _photo("pierre")
	banc.queue_free()
	await _le_chateau()
	quit(0)


# Quête 10 : la dixième vague devant le château, Thibault seul dans la brèche.
func _le_chateau() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var scene := current_scene
	for i in 60 * 4:
		await physics_frame
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.gagner_niveaux(24)
	personnage.immortel = true
	var heros := get_first_node_in_group("joueur") as Node3D
	var vagues := get_first_node_in_group("vagues")
	if heros == null or vagues == null:
		print("chateau : ni héros ni vagues, pas de photo")
		return
	vagues.lancer(13)
	for i in 60 * 25:
		await physics_frame
		personnage.restaurer_tout()
	var ennemis := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e is Node3D and e.is_inside_tree())
	var centre := heros.global_position + Vector3(0, 0, -10)
	if not ennemis.is_empty():
		centre = Vector3.ZERO
		for e: Node3D in ennemis:
			centre += e.global_position
		centre /= ennemis.size()
	var vers := (centre - heros.global_position)
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.FORWARD
	var script: Node = NuitDeLaGorge.new()
	root.add_child(script)
	script.figurant("pnj_marchand_armures", heros.global_position + vers * 3.0)
	var oeil := Camera3D.new()
	scene.add_child(oeil)
	oeil.global_position = heros.global_position - vers * 5.0 + Vector3(0.0, 3.0, 0.0)
	oeil.look_at(heros.global_position + vers * 8.0)
	oeil.fov = 65.0
	oeil.make_current()
	root.get_node("Debug").noter("histoire", "photo du château : %d ennemis, centre à %.0f m" % [ennemis.size(), centre.distance_to(heros.global_position)])
	await _photo("chateau")


func _pierre(ou: Node3D, lieu: Vector3) -> Node3D:
	var pierre := Node3D.new()
	var bloc := MeshInstance3D.new()
	var forme := BoxMesh.new()
	forme.size = Vector3(1.1, 1.8, 0.35)
	bloc.mesh = forme
	bloc.position.y = 0.9
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.22, 0.22, 0.24)
	bloc.material_override = matiere
	pierre.add_child(bloc)
	var nom := Label3D.new()
	nom.text = "Roland"
	nom.font_size = 48
	nom.position = Vector3(0, 1.2, 0.19)
	pierre.add_child(nom)
	ou.add_child(pierre)
	pierre.global_position = lieu
	return pierre


func _photo(nom: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	root.get_node("Debug").noter("histoire", "photo : %s (%s)" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
