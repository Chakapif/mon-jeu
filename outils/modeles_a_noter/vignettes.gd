extends SceneTree
## vignettes.gd — La petite image de chaque modèle, comme dans la fenêtre (il faut un écran).
##   godot --path . --resolution 200x150 -s res://outils/modeles_a_noter/vignettes.gd -- <dossier du .pck> <dossier des images> <part> <parts>
## Une image déjà faite n'est pas refaite : effacer la sienne si un modèle change. Ensuite : assembler.py.

const Liste := preload("res://scripts/galerie/modeles_a_noter.gd")
const Exposition := preload("res://scripts/galerie/exposition.gd")
const Plateau := preload("res://scripts/galerie/plateau.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var options := OS.get_cmdline_user_args()
	Liste.dossiers = [options[0]]
	var liste := Liste.new(1)
	var exposition := Exposition.new(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json")))
	root.add_child(exposition)
	var plateau := Plateau.new()
	plateau.size = Liste.VIGNETTE * 2
	root.add_child(plateau)
	var faites := 0
	var rates := []
	for i in range(int(options[2]), liste.modeles.size(), int(options[3])):
		var fiche := liste.modeles[i]
		var chemin := options[1].path_join(str(fiche["id"]).sha256_text().left(16) + ".webp")
		if FileAccess.file_exists(chemin):
			continue
		var venu: Node3D = await exposition.charger_un_fichier(fiche["chemin"], -1)
		if venu == null or not plateau.poser(venu):
			rates.append(fiche["id"])
			continue
		plateau._pivot.rotation.y = 0.45
		for n in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := plateau._vue.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(Liste.VIGNETTE.x, Liste.VIGNETTE.y, Image.INTERPOLATE_LANCZOS)
		image.save_webp(chemin, true, 0.8)
		faites += 1
	print("VIGNETTES part %s : %d faites, %d ratées %s" % [options[2], faites, rates.size(), rates])
	quit(1 if not rates.is_empty() else 0)
