extends RefCounted
## =============================================================================
## marche_vers_le_nord.gd — La carte d'essai refaite : on part du sud, vers le Nord
## =============================================================================
## Système « marche_vers_le_nord », carte d'essai. Éteint, la carte est celle d'avant.
## Places et routes : data/marche_vers_le_nord.json. main.gd appelle deplacer() avant que la carte
## s'ouvre, donc avant la sauvegarde, les collisions et les chemins des ennemis.

const SYSTEME := "marche_vers_le_nord"
const CHEMIN := "res://scripts/bdd/data/marche_vers_le_nord.json"
const LIEUX := "res://scripts/bdd/data/lieux.json"
const ChosePosee := preload("res://scripts/chose_posee.gd")
const Paysage := preload("res://scripts/lieux/paysage.gd")
const Tertre := preload("res://scripts/lieux/tertre.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const REMPLACE := "pierres_remplacees"


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Le départ et ce qui l'entoure vont à leur nouvelle place, sans tourner ni changer ; « retires » s'en va.
static func deplacer(carte: Node3D) -> void:
	var places: Dictionary = reglages()["places"]
	for chemin: String in places:
		var noeud := carte.get_node_or_null(chemin) as Node3D
		if noeud != null:
			noeud.position = Vector3(places[chemin][0], places[chemin][1], places[chemin][2])
	for chemin: String in reglages().get("retires", []):
		var noeud := carte.get_node_or_null(chemin)
		if noeud != null:
			noeud.free()  # avant la carte des chemins et le dessin des rochers
	_poser_les_reperes(carte)


# Ce qu'on voit de loin le long des routes. Une scène a déjà sa collision ; un modèle seul
# prend celle de son dessin, et les ennemis le contournent (chose_posee.gd).
static func _poser_les_reperes(carte: Node3D) -> void:
	var tous := Node3D.new()
	tous.name = "Reperes"
	carte.add_child(tous)
	for fiche: Dictionary in reglages()["reperes"]:
		var repere: Node3D
		if fiche.has("tertre"):
			repere = Tertre.new(fiche["tertre"])
		elif fiche["modele"].ends_with(".tscn"):
			repere = load(fiche["modele"]).instantiate()
		else:
			repere = ChosePosee.new(fiche)
		repere.position = Vector3(fiche["place"][0], fiche["place"][1] + Paysage.bosse(fiche["place"][0], fiche["place"][2]), fiche["place"][2])
		repere.rotation_degrees.y = fiche["angle"]
		repere.scale = Vector3.ONE * float(fiche["taille"])
		tous.add_child(repere)
		if fiche.has("loin"):
			_alleger_au_loin(repere, load(fiche["loin"]), float(fiche["loin_m"]))
	_poser_les_pierres(tous)
	var r := reglages()
	carte.get_node("/root/Debug").noter("carte", "grand chemin : %d repères posés, %d pierres au bord des routes" % [
		r["reperes"].size(), r["pierres"].size()])
	if Paysage.actif():
		carte.add_child(Paysage.new())


## Les petites pierres n'ont pas d'image à elles : nature.gd leur prête la matière de ses
## rochers, plus sombre. À appeler quand la carte est prête (main.gd, _ready). Les repères
## s'habillent seuls (chose_posee.gd).
static func habiller(carte: Node3D) -> void:
	var nature := carte.get_node_or_null("Essais/Nature")
	if nature == null or not carte.has_node("Reperes"):
		return
	if carte.has_node("Paysage") and Catalogue.systeme_actif(nature.SYSTEME):
		carte.get_node("Paysage").semer(nature)  # sans la lande, nature.gd ne connaît pas le relief
	var sombres := {}
	for de: String in ["bloc_a", "bloc_b"]:  # bloc_b : la matière des rochers remplacés (data/remplacements.json)
		var roche: Material = nature.maillage(de).surface_get_material(0)
		if not roche is ShaderMaterial:
			return
		sombres[de] = roche.duplicate() as ShaderMaterial
		sombres[de].set_shader_parameter("teinte", (sombres[de].get_shader_parameter("teinte") as Vector3) * 0.62)
	for pierres in carte.get_node("Reperes").get_children():
		if pierres is MultiMeshInstance3D:
			pierres.material_override = sombres["bloc_b" if pierres.has_meta(REMPLACE) else "bloc_a"]


# Au-delà de [param loin_m], le modèle léger prend la place du vrai.
static func _alleger_au_loin(repere: Node3D, leger: PackedScene, loin_m: float) -> void:
	for vue: GeometryInstance3D in repere.find_children("*", "GeometryInstance3D", true, false):
		vue.visibility_range_end = loin_m
	var second := leger.instantiate()
	repere.add_child(second)
	for vue: Node in [second] + second.find_children("*", "GeometryInstance3D", true, false):
		if vue is GeometryInstance3D:
			vue.visibility_range_begin = loin_m


# Un paquet par modèle et par morceau de route : ce qui est loin ne se dessine pas.
static func _poser_les_pierres(parent: Node3D) -> void:
	var r := reglages()
	var paquets := {}
	for p: Array in r["pierres"]:
		paquets.get_or_add(Vector3i(int(p[5]), floori(p[0] / 60.0), floori(p[2] / 60.0)), []).append(p)
	for cle: Vector3i in paquets:
		var scene: Node = load(Remplacements.chemin(r["modeles_pierres"][cle.x])).instantiate()
		var vue: MeshInstance3D = ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D)[0]
		var milieu := Vector3((cle.y + 0.5) * 60.0, 0.0, (cle.z + 0.5) * 60.0)
		var paquet := MultiMeshInstance3D.new()
		paquet.multimesh = MultiMesh.new()
		paquet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		paquet.multimesh.mesh = vue.mesh
		paquet.multimesh.instance_count = paquets[cle].size()
		paquet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paquet.visibility_range_end = float(r["pierres_vues_m"]) + 42.0  # le demi-paquet, en plus
		paquet.position = milieu
		if Remplacements.remplace(r["modeles_pierres"][cle.x]):
			paquet.set_meta(REMPLACE, true)  # habiller() lui donne la matière de son remplaçant
		for i in paquets[cle].size():
			var p: Array = paquets[cle][i]
			paquet.multimesh.set_instance_transform(i, Transform3D(
				Basis(Vector3.UP, deg_to_rad(p[3])).scaled(Vector3.ONE * float(p[4])), Vector3(p[0], p[1] + Paysage.bosse(p[0], p[2]), p[2]) - milieu))
		parent.add_child(paquet)
		scene.free()


## Les ennemis qui gardaient un endroit devenu une route ou un lieu : {nom du poste: [x, y, z]}.
static func postes() -> Dictionary:
	return reglages()["postes"] if actif() else {}


## Les lieux de lieux.json, à leur place d'aujourd'hui.
static func lieux() -> Array:
	var tous: Array = JSON.parse_string(FileAccess.get_file_as_string(Monde.fichier(LIEUX)))
	if actif():
		var places: Dictionary = reglages()["lieux"]
		for lieu: Dictionary in tous:
			if places.has(lieu["id"]):
				lieu["x"] = places[lieu["id"]][0]
				lieu["z"] = places[lieu["id"]][1]
	return tous


## L'image du sol à la place de [param nom] : ses routes sont peintes dedans, et rien ne
## pousse dessus (sol_lande.gd, nature.gd).
static func image(nom: String) -> String:
	return reglages()["masque"] if nom == "masque.png" and actif() else nom


## Les routes, une ligne de points (x, z) chacune ; aucune si la carte est celle d'avant.
static func routes() -> Array:
	if not actif():
		return []
	return reglages()["routes"].map(func(route: Dictionary) -> PackedVector2Array:
		return PackedVector2Array(route["points"].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))))


## Les endroits où l'on ne bâtit pas : une zone du même nom que l'une des nôtres la suit.
static func zones(anciennes: Array) -> Array:
	if not actif():
		return anciennes
	var nouvelles: Array = reglages()["zones_interdites"]
	var noms := nouvelles.map(func(zone: Dictionary) -> String: return zone["nom"])
	return anciennes.filter(func(zone: Dictionary) -> bool: return not noms.has(zone["nom"])) + nouvelles
