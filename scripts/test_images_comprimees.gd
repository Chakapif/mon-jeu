extends SceneTree
## =============================================================================
## test_images_comprimees.gd — Une grande image de modèle est importée compressée
## =============================================================================
## Sans compression (« Lossless »), une image est décodée à chaque ouverture de la carte et prend
## quatre à huit fois plus de place dans la carte graphique. À régler dans Godot, onglet Importer :
## Compress > Mode : VRAM Compressed, et Normal Map : Enable pour une image de relief. Une palette
## (petits carrés de couleur) reste sans compression : elle s'ajoute à ACCEPTES.
## Une image sortie d'un GLB arrive toujours sans compression : Godot ne corrige que dans l'éditeur. Un dossier
## accepté ne l'excuse donc pas, seule l'image nommée en entier : outils/matieres/compresser_images.py la règle.
##   godot --headless --path . -s res://scripts/test_images_comprimees.gd

const COTE := 512  # en dessous, il n'y a presque rien à gagner

# Dossiers et images acceptés tels quels, et pourquoi.
const ACCEPTES := {
	"res://assets/interface/": "dessinée à plat à l'écran : la compression s'y voit",
	"res://assets/carte/": "la carte du monde, dessinée à plat à l'écran",
	"res://assets/kaykit/": "à traiter à part",
	"res://assets/effets/": "à traiter à part",
	"res://assets/iles/": "à traiter à part",
	"res://assets/icones/": "dessinées à plat à l'écran",
	"res://assets/boss_final/foudre/fissures.webp": "où court le courant, et dans quel sens : des mesures lues par un effet, qui doivent rester exactes",
	"res://assets/boss_final/monde/bruit.webp": "un bruit lu par un effet : ses valeurs doivent rester exactes",
	"res://assets/boss_final/roi_dechu/bruit.png": "un bruit lu par un effet",
	"res://assets/portail_crocs/fumee.png": "un dégradé de fumée, fait exprès sans compression",
	"res://assets/quaternius/chateau/bois_sombre.webp": "à traiter à part",
	"res://assets/quaternius/creatures/": "petits carrés de couleur : la compression les mélange, le géant y devient gris",
	"res://assets/boss_final/kraken/tentacule_tentacule_peau.png": "petits carrés de couleur",
	"res://assets/boss_final/griffon/griffon_Griffon_peau.png": "ancien griffon, pas comparé en image",
}

var _echecs := 0


func _initialize() -> void:
	var vues := 0
	var refusees: Array[String] = []
	for image in _images("res://assets/"):
		vues += 1
		var reglages := ConfigFile.new()
		var lu := reglages.load(image + ".import") == OK
		var d_un_modele := lu and reglages.has_section_key("remap", "generator_parameters")
		if ACCEPTES.has(image) or not d_un_modele and ACCEPTES.keys().any(func(dossier: String) -> bool: return image.begins_with(dossier)):
			continue
		if not lu or reglages.get_value("remap", "importer", "") != "texture" \
				or int(reglages.get_value("params", "compress/mode", 0)) != 0:
			continue
		var texture := load(image) as Texture2D
		if texture != null and texture.get_width() >= COTE and texture.get_height() >= COTE:
			refusees.append("%s (%d x %d)" % [image, texture.get_width(), texture.get_height()])
	_verifier(vues > 500, "les images du jeu sont trouvées (%d)" % vues)
	_verifier(refusees.is_empty(), "aucune grande image de modèle sans compression")
	for image in refusees:
		print("      à compresser : ", image)
	print("\n=== IMAGES COMPRIMÉES : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(dossier: String) -> PackedStringArray:
	var trouvees := PackedStringArray()
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(".import"):
			trouvees.append(dossier + fichier.trim_suffix(".import"))
	for sous_dossier in DirAccess.get_directories_at(dossier):
		trouvees.append_array(_images(dossier + sous_dossier + "/"))
	return trouvees
