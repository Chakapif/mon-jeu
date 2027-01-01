extends SceneTree
## verifier.gd — Chaque modèle de la liste et du paquet s'ouvre, se voit et se mesure, comme dans la fenêtre.
##   godot --path . -s res://outils/modeles_a_noter/verifier.gd -- <dossier du .pck> [--planche <image.jpg> <début> <fin> <pas>]
## Sans fenêtre : tous, un par un. Avec --planche (il faut un écran) : un modèle sur <pas>, du
## rang <début> au rang <fin>, en vignettes.
## Code 1 si un modèle manque.

const Liste := preload("res://scripts/galerie/modeles_a_noter.gd")
const Exposition := preload("res://scripts/galerie/exposition.gd")
const Plateau := preload("res://scripts/galerie/plateau.gd")
const COLONNES := 8
const VIGNETTE := Vector2i(240, 200)


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var options := OS.get_cmdline_user_args()
	Liste.dossiers = [options[0]]
	var liste := Liste.new(1)
	var exposition := Exposition.new(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json")))
	root.add_child(exposition)
	var plateau := Plateau.new()
	plateau.size = VIGNETTE
	root.add_child(plateau)
	var planche := options.size() > 5 and options[1] == "--planche"
	var rangs := range(int(options[3]), mini(int(options[4]), liste.modeles.size()), int(options[5])) if planche else range(liste.modeles.size())
	var vignettes: Array[Image] = []
	var rates := []
	var longs := []
	print("%d modèles, paquet : %s" % [liste.modeles.size(), liste.paquet])
	for i: int in rangs:
		var fiche := liste.modeles[i]
		var debut := Time.get_ticks_msec()
		var venu: Node3D = await exposition.charger_un_fichier(fiche["chemin"], -1)
		if venu == null or not plateau.poser(venu):
			rates.append(fiche["id"])
			print("RATÉ ", fiche["id"], " ", fiche["chemin"])
		elif planche:
			for n in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			vignettes.append(plateau._vue.get_texture().get_image())
			print("vignette %d : %s" % [vignettes.size(), fiche["id"]])
		var duree := Time.get_ticks_msec() - debut
		if duree > 1500:
			longs.append("%s %d ms" % [fiche["id"], duree])
	print("BILAN : %d ratés %s ; plus de 1,5 s : %d %s" % [rates.size(), rates.slice(0, 40), longs.size(), longs.slice(0, 20)])
	if planche:
		var feuille := Image.create(VIGNETTE.x * COLONNES, VIGNETTE.y * ceili(vignettes.size() / float(COLONNES)), false, Image.FORMAT_RGB8)
		for i in vignettes.size():
			vignettes[i].convert(Image.FORMAT_RGB8)
			feuille.blit_rect(vignettes[i], Rect2i(Vector2i.ZERO, VIGNETTE), Vector2i(i % COLONNES, i / COLONNES) * VIGNETTE)
		feuille.save_jpg(options[2], 0.7)
	quit(1 if not rates.is_empty() else 0)
