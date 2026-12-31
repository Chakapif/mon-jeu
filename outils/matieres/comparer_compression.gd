extends SceneTree
## =============================================================================
## comparer_compression.gd — Ce que la compression BC7 change dans chaque image d'un modèle
## =============================================================================
##   godot --headless --path . -s res://outils/matieres/comparer_compression.gd -- sortie.tsv
## Compare l'image d'origine et celle que Godot a importée, au point près. Deux nombres par image : l'écart
## moyen, et la qualité du PIRE carré de 64 points (un petit dessin abîmé se perd dans une moyenne).
## En décibels : au-dessus de 40, l'œil ne voit rien ; sous 36, à regarder avec photo_compression.gd.

const CARRE := 64
const A_REGARDER := 36.0


func _initialize() -> void:
	var mots := OS.get_cmdline_user_args()
	var sortie := FileAccess.open(mots[0] if not mots.is_empty() else "compression.tsv", FileAccess.WRITE)
	sortie.store_line("pire_carre_db\tensemble_db\tecart_moyen\tecart_max\ttaille\tpareilles\timage")
	var lignes := []
	var vues := {}  # la même image recopiée à côté de plusieurs modèles : une seule fois
	for image: String in _images("res://assets/"):
		var reglages := ConfigFile.new()
		if reglages.load(image + ".import") != OK or not reglages.has_section_key("remap", "generator_parameters") \
				or not reglages.has_section_key("remap", "path.bptc"):
			continue
		var empreinte := FileAccess.get_md5(image)
		if vues.has(empreinte):
			vues[empreinte]["pareilles"] += 1
			continue
		var mesure := _mesurer(image, int(reglages.get_value("params", "compress/normal_map", 0)) == 1)
		vues[empreinte] = mesure
		lignes.append(mesure)
	lignes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pire"] < b["pire"])
	var douteuses := 0
	for l: Dictionary in lignes:
		sortie.store_line("%.1f\t%.1f\t%.3f\t%.0f\t%s\t%d\t%s" % [l["pire"], l["ensemble"], l["moyen"], l["max"], l["taille"], l["pareilles"], l["image"]])
		if l["pire"] < A_REGARDER:
			douteuses += 1
			print("À REGARDER %.1f dB au pire carré, %.1f en tout : %s" % [l["pire"], l["ensemble"], l["image"]])
	print("COMPARE %d images différentes, %d à regarder" % [lignes.size(), douteuses])
	quit(0 if not lignes.is_empty() else 1)


func _mesurer(image: String, relief: bool) -> Dictionary:
	var avant := Image.load_from_file(image)
	avant.convert(Image.FORMAT_RGBA8)
	var apres: Image = (load(image) as Texture2D).get_image()
	if apres == null:  # sans écran, Godot peut ne pas rendre l'image : on refait la même compression
		apres = avant.duplicate()
		apres.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_NORMAL if relief else Image.COMPRESS_SOURCE_GENERIC)
	if apres.is_compressed():
		apres.decompress()
	apres.clear_mipmaps()
	apres.convert(Image.FORMAT_RGBA8)
	var tout := avant.compute_image_metrics(apres, false)
	var pire := INF
	for y in range(0, avant.get_height() - CARRE + 1, CARRE):
		for x in range(0, avant.get_width() - CARRE + 1, CARRE):
			var ici := Rect2i(x, y, CARRE, CARRE)
			pire = minf(pire, avant.get_region(ici).compute_image_metrics(apres.get_region(ici), false)["peak_snr"])
	return {"image": image, "taille": "%dx%d" % [avant.get_width(), avant.get_height()], "pareilles": 1, "pire": pire,
		"ensemble": tout["peak_snr"], "moyen": tout["mean"], "max": tout["max"]}


func _images(dossier: String) -> PackedStringArray:
	var trouvees := PackedStringArray()
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(".import"):
			trouvees.append(dossier + fichier.trim_suffix(".import"))
	for sous_dossier in DirAccess.get_directories_at(dossier):
		trouvees.append_array(_images(dossier + sous_dossier + "/"))
	return trouvees
