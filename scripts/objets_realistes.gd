extends RefCounted
## =============================================================================
## objets_realistes.gd — Ce qu'on ramasse et ce qu'on ouvre, sans allure de dessin animé
## =============================================================================
## Système « objets_realistes », réservé à la carte d'essai. Quel modèle pour quoi :
## data/objets_realistes.json, un fichier à part, lu seulement quand le système est
## allumé. Les deux autres cartes gardent donc leurs modèles. Rien d'autre ne change :
## collisions, touches et butin restent les mêmes.

const SYSTEME := "objets_realistes"
const CHEMIN := "res://scripts/bdd/data/objets_realistes.json"
## Leurs petites images, photographiées sur ces modèles : outils/photos_objets.gd.
const PHOTOS := "res://assets/icones/photos/"
const REFLET := preload("res://scripts/reflet_rarete.gdshader")

static var _fiche := {}
static var _reflets := {}  # une matière par couleur, partagée


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func fiche() -> Dictionary:
	if _fiche.is_empty():
		_fiche = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _fiche


## Appelé par le catalogue, une fois les systèmes connus : le modèle des objets, en main
## comme lancés, et celui des flèches, des ennemis comme du héros.
static func habiller(objets: Dictionary, pnjs: Dictionary, capacites: Dictionary) -> void:
	var modeles: Dictionary = fiche()["modeles"]
	for id: String in modeles:
		if objets.has(id):
			objets[id]["modele"] = modeles[id]
	for id: String in objets:
		var photo := PHOTOS + id + ".webp"
		if ResourceLoader.exists(photo):
			objets[id]["icone"] = photo
	var projectiles: Dictionary = fiche()["projectiles"]
	var tirs: Array = pnjs.values().map(func(pnj: Dictionary) -> Dictionary: return pnj.get("attaque", {}))
	for tir: Dictionary in tirs + capacites.values():
		if projectiles.has(tir.get("modele", "")):
			tir["modele"] = projectiles[tir["modele"]]
	var portes: Dictionary = fiche()["portes"]
	for pnj: Dictionary in pnjs.values():
		var voleur: Dictionary = pnj.get("voleur", {})
		if portes.has(voleur.get("sac", "")):
			voleur["sac"] = portes[voleur["sac"]]


## Une photo garde ses couleurs : seul son cadre dit la rareté. Un dessin blanc, lui, se teinte.
static func est_une_photo(icone: String) -> bool:
	return icone.begins_with(PHOTOS)


## La photo de [param quoi] si la carte s'en sert, sinon [param dessin].
static func image(quoi: String, dessin: String) -> String:
	var photo := PHOTOS + quoi + ".webp"
	return photo if actif() and ResourceLoader.exists(photo) else dessin


## Le modèle réaliste de [param objet], "" s'il n'en a pas encore.
static func modele_a_photographier(objet: Dictionary) -> String:
	var chemin := str(au_sol(objet).get("modele", objet.get("modele", "")))
	return "" if "/kaykit/" in chemin or "/quaternius/" in chemin else chemin


## Comment [param objet] se pose par terre : {"modele", "tourne" (degrés)}, {} s'il se
## couche comme avant. Un casque ou un anneau n'ont de modèle que là : on ne les tient pas.
static func au_sol(objet: Dictionary) -> Dictionary:
	if not actif():
		return {}
	return fiche()["au_sol"].get(str(objet["id"]).get_slice(":", 0), {})


## Couche [param modele] à plat, sur son côté le plus mince : une arme, un bouclier, un outil.
## Un quart de tour toujours dans le même sens laissait debout les arcs et les arbalètes.
static func coucher(modele: Node3D) -> void:
	match _boite(modele, Transform3D()).size.min_axis_index():
		Vector3.AXIS_X:
			modele.rotation.z = PI / 2.0
		Vector3.AXIS_Z:
			modele.rotation.x = PI / 2.0


# La boîte des mailles de [param noeud], dans son propre repère (vide s'il n'y en a pas).
static func _boite(noeud: Node3D, repere: Transform3D) -> AABB:
	var boite := AABB()
	if noeud is MeshInstance3D:
		boite = repere * (noeud as MeshInstance3D).get_aabb()
	for enfant in noeud.get_children():
		if enfant is Node3D:
			var autre := _boite(enfant, repere * (enfant as Node3D).transform)
			if autre.size != Vector3.ZERO:
				boite = autre if boite.size == Vector3.ZERO else boite.merge(autre)
	return boite


## Une copie du modèle de [param quoi] (« coffre », « mannequin »…).
static func decor(quoi: String) -> Node3D:
	return (load(fiche()["decors"][quoi]) as PackedScene).instantiate() as Node3D


## Le modèle du coffre de butin posé à [param endroit] : sa sorte (« tour ») ou son nom. "" système éteint.
static func coffre_de(endroit: String) -> String:
	if not actif():
		return ""
	var coffres: Dictionary = fiche()["coffres"]
	return coffres.get(endroit, coffres["ailleurs"])


## Remplace l'enfant « Modele » de [param parent]. À appeler dans _enter_tree() : ce qui
## est cherché dedans au démarrage (un couvercle) l'est alors dans le nouveau.
static func remplacer(parent: Node3D, quoi: String) -> void:
	var ancien := parent.get_node_or_null("Modele") as Node3D
	if ancien == null or not actif() or ancien.scene_file_path == fiche()["decors"][quoi]:
		return
	var rang := ancien.get_index()
	parent.remove_child(ancien)
	ancien.queue_free()
	var nouveau := decor(quoi)
	nouveau.name = "Modele"
	parent.add_child(nouveau)
	parent.move_child(nouveau, rang)
	parent.get_node("/root/Debug").noter("objets", "%s : modèle %s" % [parent.name, nouveau.scene_file_path.get_file()])


## Remplace les marchandises des étals de [param marche]. À appeler avant que ses enfants
## n'entrent dans la carte. Un objet absent de la scène est passé.
static func garnir(marche: Node3D) -> void:
	if not actif():
		return
	var etals: Dictionary = fiche()["etals"]
	var poses := 0
	for chemin: String in etals:
		var ancien := marche.get_node_or_null(chemin) as Node3D
		if ancien == null:
			continue
		var pose: Dictionary = etals[chemin]
		var etal := ancien.get_parent()
		var nom := ancien.name
		var place := ancien.position
		etal.remove_child(ancien)
		ancien.free()
		if pose["modele"] == "":
			continue
		var nouveau := (load(pose["modele"]) as PackedScene).instantiate() as Node3D
		var tourne: Array = pose.get("tourne", [0, 0, 0])
		nouveau.rotation_degrees = Vector3(tourne[0], tourne[1], tourne[2])
		nouveau.scale = Vector3.ONE * float(pose["echelle"])
		place.y = float(pose["hauteur"]) - _boite(nouveau, Transform3D(nouveau.basis)).position.y
		nouveau.position = place
		nouveau.name = nom
		etal.add_child(nouveau)
		poses += 1
	marche.get_node("/root/Debug").noter("objets", "étals du marché : %d marchandises refaites" % poses)


## Un reflet discret de [param couleur] : le bord de l'objet, et un éclat qui passe.
static func refleter(noeud: Node3D, couleur: Color) -> void:
	if not actif():
		return
	if not _reflets.has(couleur):
		var matiere := ShaderMaterial.new()
		matiere.shader = REFLET
		matiere.set_shader_parameter("couleur", couleur)
		for reglage: String in ["force", "periode_s"]:
			matiere.set_shader_parameter(reglage, float(fiche()["reflet"][reglage]))
		_reflets[couleur] = matiere
	for maille: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		maille.material_overlay = _reflets[couleur]
