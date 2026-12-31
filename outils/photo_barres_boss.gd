extends SceneTree
## =============================================================================
## photo_barres_boss.gd — Les barres de vie pendant un combat de boss, en photos
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_barres_boss.gd -- <dossier> [quoi…]
## <quoi> : sauron, garm, orages, vorndrak (tous par défaut). La carte d'essai, la commande qui
## mène au combat, le boss frappé une fois pour que sa barre se montre, puis une photo
## depuis une caméra fixe, derrière le héros, tournée vers le boss : la même place avant et après.
## Écrit <quoi>.jpg et, à la sortie, la liste des barres vues (écran, au-dessus des corps).

const TAILLE := Vector2i(1280, 720)
const COMBATS := {
	"sauron": {"commandes": ["/phase 1"], "attente_s": 14.0},
	"garm": {"commandes": ["/garm"], "attente_s": 16.0},
	"orages": {"commandes": ["/lieu orages", "/lieu orages combat"], "attente_s": 10.0},
	"vorndrak": {"commandes": ["/lieu vorndrak"], "attente_s": 24.0},
}

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else _dossier
	var quoi: Array = mots.slice(1) if mots.size() > 1 else COMBATS.keys()
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	seed(3)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for nom: String in quoi:
		await _photographier(nom)
	quit()


func _photographier(nom: String) -> void:
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 1500:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	await _attendre(3.0)
	var joueur := root.get_node("Joueur")
	joueur.personnage.definir_niveau(60)
	joueur.personnage.invulnerable = true
	var commandes := load("res://scripts/commandes_terminal.gd")
	for ligne: String in COMBATS[nom]["commandes"]:
		print("%s : %s → %s" % [nom, ligne, commandes.executer(ligne)])
		await _attendre(2.0)
	await _attendre(float(COMBATS[nom]["attente_s"]))
	var boss := _le_boss()
	if boss != null and boss.has_method("subir_degats"):
		boss.subir_degats(1)
	await _attendre(1.0)
	var heros := get_first_node_in_group("joueur") as Node3D
	if boss != null and heros != null:
		var camera := Camera3D.new()
		camera.fov = 70.0
		current_scene.add_child(camera)
		var de := (heros.global_position - boss.global_position) * Vector3(1, 0, 1)
		de = de.normalized() if de.length() > 0.5 else Vector3.BACK
		camera.global_position = boss.global_position + de * 18.0 + Vector3.UP * 7.0
		camera.look_at(boss.global_position + Vector3.UP * 3.0)
		camera.make_current()
	await _attendre(0.5)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var chemin := _dossier.path_join(nom + ".jpg")
	print("%s : %s ; boss %s ; barres %s" % [chemin, "ok" if image.save_jpg(chemin, 0.9) == OK else "erreur",
		boss.name if boss != null else "aucun", _barres()])


# Le plus gros ennemi vivant de la carte : celui qui a le plus de vie.
func _le_boss() -> Node3D:
	var meilleur: Node3D = null
	var plus := 0
	for groupe: String in ["boss", "ennemis"]:
		for ennemi: Node in get_nodes_in_group(groupe):
			var perso = ennemi.get("personnage")
			if ennemi is Node3D and perso != null and perso.obtenir_pv() > 0 and perso.obtenir_pv_max() > plus:
				plus = perso.obtenir_pv_max()
				meilleur = ennemi
	return meilleur


func _barres() -> Array:
	var vues: Array = []
	for barre: Node in get_nodes_in_group("barres_boss"):
		if barre.visible:
			vues.append("écran : %s %s" % [barre._nom.text, barre.cadre.get_global_rect()])
	for vie: Node in root.find_children("BarreVie", "", true, false):
		if vie is Node3D and vie.is_visible_in_tree():
			vues.append("au-dessus : %s" % vie.get_parent().name)
	return vues


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await process_frame
