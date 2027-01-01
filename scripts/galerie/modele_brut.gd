extends RefCounted
## =============================================================================
## modele_brut.gd — Un modèle GLB chargé pendant la partie, sans passer par l'import
## =============================================================================
## GLTFDocument de Godot. À appeler dans un fil à part : lire et compresser les images
## prend du temps. Les images sont compressées pour la carte graphique, comme le fait
## l'import : quatre à huit fois moins de mémoire.

const PLEIN_MAX := 256 * 1024 * 1024  # octets : un fichier compressé ne remplit pas la mémoire
const IMAGES := [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_METALLIC,
	BaseMaterial3D.TEXTURE_ROUGHNESS, BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION, BaseMaterial3D.TEXTURE_EMISSION]


## Le modèle, ou null si le fichier est vide ou abîmé. [param cote_max] : côté des images,
## au plus ; 0 les garde telles quelles ; moins de 0 n'y touche pas du tout. Relire une image
## dans un fil ferme le jeu avec le rendu des joueurs (gl_compatibility, essai 051806) : eux passent -1. [param base] : le dossier de ses images, si elles sont à part.
static func charger(octets: PackedByteArray, cote_max: int, base := "") -> Node3D:
	if octets.size() > 2 and octets[0] == 0x1f and octets[1] == 0x8b:  # .glb.gz
		octets = octets.decompress_dynamic(PLEIN_MAX, FileAccess.COMPRESSION_GZIP)
	if octets.size() < 20 or octets.slice(0, 4).get_string_from_ascii() != "glTF" \
			or octets.decode_u32(8) != octets.size():
		return null  # coupé en route : GLTFDocument remplirait le journal d'erreurs
	var document := GLTFDocument.new()
	var etat := GLTFState.new()
	if document.append_from_buffer(octets, base, etat) != OK:
		return null
	var modele := document.generate_scene(etat) as Node3D
	if modele != null:
		if cote_max >= 0:
			_alleger(modele, cote_max)
		_cacher_la_version_simple(modele)
	return modele


static func _alleger(modele: Node3D, cote_max: int) -> void:
	var faites := {}
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i) as BaseMaterial3D
			if matiere == null:
				continue
			for sorte: int in IMAGES:
				var image := matiere.get_texture(sorte)
				if image == null:
					continue
				if not faites.has(image):
					faites[image] = _compressee(image, sorte == BaseMaterial3D.TEXTURE_NORMAL, cote_max)
				matiere.set_texture(sorte, faites[image])


static func _compressee(texture: Texture2D, relief: bool, cote_max: int) -> Texture2D:
	var image := texture.get_image()
	if image == null or image.is_compressed():
		return texture
	var cote := maxi(image.get_width(), image.get_height())
	if cote_max > 0 and cote > cote_max:
		image.resize(maxi(image.get_width() * cote_max / cote, 4), maxi(image.get_height() * cote_max / cote, 4),
			Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps(relief)
	if image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL if relief else Image.COMPRESS_SOURCE_GENERIC) != OK:
		return texture
	return ImageTexture.create_from_image(image)


# Une maille « X_loin » ou « Loin » remplace l'autre à distance ; de près, elle se
# dessinerait par-dessus.
static func _cacher_la_version_simple(modele: Node3D) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.name.to_lower().ends_with("loin"):
			maille.visible = false
