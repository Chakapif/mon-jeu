extends RefCounted
## =============================================================================
## vue_de_loin.gd — Ce qu'un modèle de la gare coûte quand on en est loin
## =============================================================================
## Les réglages sont dans gare.json, sur chaque voiture, chaque objet et le quai :
## - « loin » et « loin_m » : au-delà de cette distance, une version simple, d'un seul
##   morceau et sans ombre, prend la place du modèle (faite par outils/gare/loin.py, elle
##   garde ses matières) ;
## - « visible_m » : au-delà, un petit objet ne se dessine plus.
## Sans eux, le modèle est le même partout. C'est la portée de Godot (visibility_range et
## visibility_parent) : rien ne tourne à chaque image.


## [param modele] a déjà sa place, sous son parent.
static func alleger(modele: Node3D, fiche: Dictionary) -> void:
	var pieces := modele.find_children("*", "MeshInstance3D", true, false)
	if fiche.has("visible_m"):
		for piece: MeshInstance3D in pieces:
			piece.visibility_range_end = float(fiche["visible_m"])
	if not fiche.has("loin"):
		return
	var matieres := {}
	for piece: MeshInstance3D in pieces:
		for s in piece.mesh.get_surface_count():
			var matiere := piece.get_active_material(s)
			matieres[matiere.resource_name] = matiere
	var scene: Node3D = load(fiche["loin"]).instantiate()
	var dessin: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var loin := MeshInstance3D.new()
	loin.name = String(modele.name) + "_loin"
	loin.mesh = dessin.mesh
	for s in dessin.mesh.get_surface_count():
		loin.set_surface_override_material(s, matieres.get(dessin.mesh.surface_get_material(s).resource_name))
	scene.free()
	loin.transform = modele.transform
	loin.visibility_range_begin = float(fiche["loin_m"])
	loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	modele.add_sibling(loin)
	# Tant que la version simple se voit, tout le modèle est caché, d'un seul coup.
	modele.visibility_parent = modele.get_path_to(loin)


## Une lueur s'éteint doucement là où l'objet ne se verrait plus.
static func eteindre_au_loin(lueur: OmniLight3D, fiche: Dictionary) -> void:
	var limite := float(fiche.get("visible_m", fiche.get("loin_m", 0.0)))
	if limite > 0.0:
		lueur.distance_fade_enabled = true
		lueur.distance_fade_length = limite / 4.0
		lueur.distance_fade_begin = limite - lueur.distance_fade_length
