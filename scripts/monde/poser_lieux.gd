extends Node3D
## =============================================================================
## poser_lieux.gd — Les lieux d'un monde, posés d'après lieux.json
## =============================================================================
##     PoserLieux.poser(self, "temoin")
##
## Chaque lieu devient un nœud à son nom, à sa place, à la hauteur du sol ; sa scène ou
## son modèle est dessous. Un lieu sans rien à montrer (portail, camp, récolte) est un
## simple repère. On retrouve les lieux par leur groupe : « lieux », ou « lieux_portail »,
## « lieux_camp »… et leur fiche par get_meta("lieu").
## « vu_m » : plus loin, son dessin disparaît. « loin » : le modèle léger qui remplace le sien
## au-delà de « pres_m ». « decor » : une scène chargée à l'approche (decor_proche.gd).
## Un « groupe » n'est pas posé ici : c'est un morceau de la carte d'essai que
## carte_monde.gd déplace.

const Monde := preload("res://scripts/monde/monde.gd")
const DecorProche := preload("res://scripts/monde/decor_proche.gd")
const PRES_M := 60.0
const JEU_M := 2.0  # autour d'une limite, pour ne pas clignoter

var nom := ""


static func poser(parent: Node, nom_du_monde: String) -> Node3D:
	var lieux := neuf(nom_du_monde)
	for etape: Callable in lieux.etapes():
		etape.call()
	parent.add_child(lieux)
	return lieux


static func neuf(nom_du_monde: String) -> Node3D:
	var lieux := (load("res://scripts/monde/poser_lieux.gd") as GDScript).new() as Node3D
	lieux.name = "Lieux"
	lieux.nom = nom_du_monde
	return lieux


## Un lieu par étape, pour les poser pendant le jeu (pays_voisin.gd).
func etapes() -> Array[Callable]:
	var liste: Array[Callable] = []
	for fiche: Dictionary in Monde.lieux(nom):
		if fiche["genre"] != "groupe" and _est_allume(fiche):
			liste.append(func() -> void: add_child(_creer(fiche)))
	return liste


## Les fichiers qu'ils demandent, à lire d'avance en tâche de fond.
func fichiers() -> PackedStringArray:
	var liste := PackedStringArray()
	for fiche: Dictionary in Monde.lieux(nom):
		if fiche["genre"] != "groupe" and _est_allume(fiche):
			for champ: String in ["scene", "modele", "loin", "corps", "matiere"]:
				if fiche.has(champ) and not fiche[champ] in liste:
					liste.append(fiche[champ])
	return liste


## Le nœud du lieu [param id] ; null s'il n'est pas posé.
func lieu(id: String) -> Node3D:
	return get_node_or_null(id) as Node3D


static func _est_allume(fiche: Dictionary) -> bool:
	var systeme: String = fiche.get("systeme", "")
	return systeme == "" or Catalogue.systeme_actif(systeme)


func _creer(fiche: Dictionary) -> Node3D:
	var noeud := Node3D.new()
	noeud.name = fiche["id"]
	noeud.position = Vector3(fiche["x"], _hauteur(fiche), fiche["z"])
	noeud.rotation_degrees.y = fiche.get("cap_deg", 0.0)
	noeud.set_meta("lieu", fiche)
	noeud.add_to_group("lieux")
	noeud.add_to_group("lieux_" + String(fiche["genre"]))
	if fiche.has("scene"):
		var scene := (load(fiche["scene"]) as PackedScene).instantiate()
		for propriete: String in fiche.get("reglages", {}):
			scene.set(propriete, fiche["reglages"][propriete])
		if "monde" in scene:
			scene.monde = nom
		noeud.add_child(scene)
	elif fiche.has("cercle"):
		_mettre_en_cercle(noeud, fiche)
	elif fiche.has("modele"):
		noeud.add_child(_modele(fiche))
	_limiter_la_vue(noeud, fiche)
	if fiche.has("decor"):
		var decor := DecorProche.new()
		decor.name = "Decor"
		decor.chemin = fiche["decor"]
		decor.charge_m = fiche.get("charge_m", decor.charge_m)
		noeud.add_child(decor)
	return noeud


# Godot mesure la distance et cache ; sans fondu dans notre mode d'affichage (Compatibility).
func _limiter_la_vue(noeud: Node3D, fiche: Dictionary) -> void:
	if not fiche.has("vu_m") and not fiche.has("loin"):
		return  # une scène garde les distances écrites dedans
	var dessins := noeud.find_children("*", "GeometryInstance3D", true, false)
	var vu: float = fiche.get("vu_m", 0.0)  # 0 : jusqu'au bout de la carte
	if not fiche.has("loin"):
		for dessin: GeometryInstance3D in dessins:
			dessin.visibility_range_end = vu
			dessin.visibility_range_end_margin = JEU_M if vu > 0.0 else 0.0
		return
	var scene := (load(fiche["loin"]) as PackedScene).instantiate() as Node3D
	scene.name = "Loin"
	scene.scale = Vector3.ONE * float(fiche.get("echelle", 1.0))
	if fiche.has("matiere"):
		_donner_la_matiere(scene, fiche["matiere"])
	noeud.add_child(scene)
	var leger: GeometryInstance3D = ([scene] + scene.find_children("*", "GeometryInstance3D", true, false)).filter(
		func(n: Node) -> bool: return n is GeometryInstance3D)[0]
	leger.visibility_range_begin = fiche.get("pres_m", PRES_M)
	leger.visibility_range_begin_margin = JEU_M
	leger.visibility_range_end = vu
	leger.visibility_range_end_margin = JEU_M if vu > 0.0 else 0.0
	# Quand le léger se montre, Godot cache les autres : jamais les deux, jamais aucun.
	for dessin: GeometryInstance3D in dessins:
		dessin.visibility_parent = dessin.get_path_to(leger)


# Le même modèle répété autour du lieu, chacun sur son sol, à sa taille, tourné vers le milieu.
func _mettre_en_cercle(noeud: Node3D, fiche: Dictionary) -> void:
	var r: Dictionary = fiche["cercle"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(fiche["id"])
	for i in int(r["nombre"]):
		var angle := TAU * (i + hasard.randf_range(-0.12, 0.12)) / float(r["nombre"])
		var place := Vector3(sin(angle), 0.0, cos(angle)) * float(r["rayon_m"])
		place.y = Monde.hauteur(nom, fiche["x"] + place.x, fiche["z"] + place.z) - noeud.position.y - float(r.get("enfoui_m", 0.0))
		var modele := _modele(fiche)
		modele.position = place
		modele.rotation.y = angle + PI * float(hasard.randi() % 2)
		modele.scale *= hasard.randf_range(r["tailles"][0], r["tailles"][1])
		noeud.add_child(modele)


# « y » s'ajoute au sol, ou à l'eau ; dans l'air, il compte depuis zéro.
func _hauteur(fiche: Dictionary) -> float:
	var y: float = fiche.get("y", 0.0)
	match fiche.get("sol", "suivre"):
		"air": return y
		"eau": return y + float(Monde.reglages(nom)["terrain"].get("niveau_eau", 0.0))
	return y + Monde.hauteur(nom, fiche["x"], fiche["z"])


func _modele(fiche: Dictionary) -> Node3D:
	var modele := (load(fiche["modele"]) as PackedScene).instantiate() as Node3D
	modele.scale = Vector3.ONE * float(fiche.get("echelle", 1.0))
	if fiche.has("piece"):  # un seul morceau d'un modèle qui en contient plusieurs
		for morceau in modele.get_children():
			if morceau.name != fiche["piece"]:
				morceau.free()
	if fiche.has("matiere"):
		_donner_la_matiere(modele, fiche["matiere"])
	var genre: String = "maillage" if fiche.has("corps") else fiche.get("collision", "aucune")
	if genre == "aucune":
		return modele
	var corps := StaticBody3D.new()
	corps.add_child(modele)
	var plein := modele
	if fiche.has("corps"):  # une forme plus simple que le dessin
		plein = (load(fiche["corps"]) as PackedScene).instantiate()
		plein.scale = modele.scale
		corps.add_child(plein)
	for dessin: MeshInstance3D in _dessins(plein):
		var place := dessin.transform
		var parent := dessin.get_parent()
		while parent != corps:
			place = (parent as Node3D).transform * place
			parent = parent.get_parent()
		var collision := CollisionShape3D.new()
		if genre == "boite":
			# La taille d'abord : une boîte agrandie par son nœud bloque mal.
			var boite := place * dessin.mesh.get_aabb()
			var forme := BoxShape3D.new()
			forme.size = boite.size
			collision.shape = forme
			collision.position = boite.get_center()
		else:
			var faces := dessin.mesh.get_faces()
			for i in faces.size():
				faces[i] = place * faces[i]
			var forme := ConcavePolygonShape3D.new()
			forme.set_faces(faces)
			collision.shape = forme
		corps.add_child(collision)
	if plein != modele:
		plein.free()
	return corps


# La racine d'un modèle d'une seule pièce est parfois elle-même le dessin.
static func _dessins(scene: Node) -> Array:
	return ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
		func(n: Node) -> bool: return n is MeshInstance3D)


func _donner_la_matiere(scene: Node, matiere: String) -> void:
	for dessin: MeshInstance3D in _dessins(scene):
		dessin.material_override = load(matiere)
