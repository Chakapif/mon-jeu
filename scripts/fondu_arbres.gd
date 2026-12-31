extends Node
## =============================================================================
## fondu_arbres.gd — Un arbre ne bouche jamais la vue
## =============================================================================
## La caméra traverse les arbres (issue #3). Ce qui, d'un arbre, est plus près
## d'elle que le joueur s'efface : on voit à travers un arbre qui contient la
## caméra ou qui passe devant le chevalier. C'est le « fondu selon la distance »
## des matériaux de Godot (en trame de points) ; ce script ne fait que régler sa
## distance sur la longueur du bras de la caméra. Aucun arbre n'est déplacé.
##
## Arbres reconnus : les maillages sous un corps du calque « arbres », et les
## paquets MultiMesh « Arbres_* ». Leurs matériaux sont propres aux arbres :
## buissons et rochers ne s'effacent pas. Les arbres de nature.gd ont leur propre
## shader, avec les deux mêmes distances.
##
## Ce qui bouge ou se pose en cours de partie (les arènes du combat final) s'ajoute avec
## effacer_aussi(). Un corps creux, que la caméra traverse, s'efface en plus d'un seul
## tenant avec effacer_en_entier() : sinon on en voit les anneaux, de l'intérieur.
##
## Le reste du décor aussi (murs, poutres, poteaux, toits, meubles, rochers) : ce qui passe
## entre la caméra et le héros s'efface, de la même trame de points, le temps qu'il gêne.
## Une seule recherche par image : les dessins dont la boîte touche la ligne caméra-héros
## (RenderingServer). Un grand s'efface près de la caméra, jusque devant le héros, ce qui fait
## un disque autour de lui ; un petit, en entier. Seule l'image change : les collisions, ce que
## voient les ennemis et les ombres restent. Le sol, les personnages et les arbres (déjà
## faits) n'y passent pas. Rien quand la caméra du jeu n'est pas à l'écran (fusil, longue-vue).
## Réglages « decor_* » de data/reglages.json ; au journal [camera], ce qui s'efface et revient.

const Calques := preload("res://scripts/calques.gd")
## L'effacement s'arrête à cette distance devant le joueur (m)...
const MARGE := 0.3
## ...et se fait progressivement sur cette longueur (m).
const LARGEUR := 1.0
## Effacé en entier, un corps l'est jusqu'à cette distance de la caméra (m).
const TOUT := 90.0
## Un petit dessin du décor qui gêne : sa trame s'étale sur cette longueur (m), il pâlit d'un coup.
const ENTIER := 20.0

var materiaux: Array[Material] = []

static var _copies := {}  # [matière d'origine, opacité] -> sa copie, qui s'efface
static var _entiers := {}  # copie -> à quel point elle s'efface en entier, de 0 à 1
static var _a_regler := false

var _longueur := -1.0
var _reglees := 0  # combien de copies l'étaient déjà

@onready var _bras: SpringArm3D = $"../CameraPivot/PitchPivot/SpringArm3D"
@onready var _camera: Camera3D = _bras.get_node("Camera3D")

## Ce qui gêne en ce moment : MeshInstance3D -> {"part" (0 entier, 1 effacé), "loin" (secondes
## depuis qu'il ne gêne plus), "entier", "surfaces" : [[n° de surface, matière d'avant, copie]],
## "dessus" : la matière qu'il avait par-dessus tout, ou null}.
var genants := {}

## Côté des cases où le décor est rangé (m), et au-delà, trop grand pour en être (le terrain).
const CASE := 8.0
const TROP_GRAND := 400.0
var _index := {}          # Vector2i (case en x, z) -> [MeshInstance3D]
## Les copies qui s'effacent, faites d'avance quand le décor est rangé (pendant l'ouverture) :
## la première fois qu'une matière s'efface, rien n'est à préparer. Matière -> [copies libres].
var _pretes := {}
## Le plus long passage de l'effacement du décor, en microsecondes (le test le lit).
var pire_us := 0
var _arrives: Array = []


func _ready() -> void:
	# Différé : le joueur est prêt avant que le reste de la scène le soit.
	_chercher.call_deferred()


func _process(delta: float) -> void:
	var longueur := _bras.get_hit_length()
	if absf(longueur - _longueur) > 0.05 or _copies.size() != _reglees or _a_regler:
		_longueur = longueur
		_regler()
	var debut := Time.get_ticks_usec()
	_effacer_le_decor(delta)
	pire_us = maxi(pire_us, Time.get_ticks_usec() - debut)


# --- Le décor entre la caméra et le héros ----------------------------------------------------

func _effacer_le_decor(delta: float) -> void:
	var heros := get_parent() as Node3D
	var actif := _camera.current and heros.is_inside_tree()
	var vus := _genants_vus(heros) if actif else []
	for maillage: MeshInstance3D in vus:
		if genants.has(maillage):
			genants[maillage]["loin"] = 0.0
		else:
			_prendre(maillage)
	if genants.is_empty():
		return
	var duree := maxf(Catalogue.reglage("decor_efface_s"), 0.01)
	var garde := Catalogue.reglage("decor_garde_s")
	var fin := maxf(_camera.global_position.distance_to(heros.global_position + Vector3.UP * 1.0) - Catalogue.reglage("decor_marge_m"), 0.2)
	for cle: Variant in genants.keys():
		if not is_instance_valid(cle):
			genants.erase(cle)
			continue
		var maillage: MeshInstance3D = cle
		var lui: Dictionary = genants[maillage]
		lui["loin"] += delta
		var voulu := 1.0 if actif and lui["loin"] <= garde else 0.0
		lui["part"] = move_toward(lui["part"], voulu, delta / duree)
		if lui["part"] == 0.0 and voulu == 0.0:
			_rendre(maillage)
			continue
		var part: float = lui["part"]
		# Un grand : la boule d'effacement grandit depuis la caméra jusque devant lui. Un petit :
		# tout entier de plus en plus tramé, la trame étalée sur ENTIER m autour de lui.
		var b := Vector2(maxf(fin - LARGEUR, 0.1), fin) * part
		if lui["entier"]:
			var la := _camera.global_position.distance_to(maillage.global_transform * maillage.get_aabb().get_center())
			b = Vector2(la - (1.0 - part) * ENTIER, la + part * ENTIER)
		for surface: Array in lui["surfaces"]:
			poser_bornes(surface[2], b)


# Les dessins dont la boîte, élargie, touche la ligne de la caméra au héros. Une seule
# recherche : les cases du rangement (_index) que la ligne traverse.
func _genants_vus(heros: Node3D) -> Array:
	_ranger_les_nouveaux()
	var depart := _camera.global_position
	var arrivee := heros.global_position + Vector3.UP * 1.0
	if depart.distance_to(arrivee) < 0.3:
		return []
	var rayon: float = Catalogue.reglage("decor_rayon_m")
	var sol: float = heros.global_position.y + Catalogue.reglage("decor_sol_m")
	var ligne := AABB(depart, Vector3.ZERO).expand(arrivee)
	var vus := []
	var deja := {}
	for x in range(floori(ligne.position.x / CASE), floori(ligne.end.x / CASE) + 1):
		for z in range(floori(ligne.position.z / CASE), floori(ligne.end.z / CASE) + 1):
			var case := Vector2i(x, z)
			var dedans: Array = _index.get(case, [])
			if dedans.any(func(m: Variant) -> bool: return not is_instance_valid(m)):
				dedans = dedans.filter(is_instance_valid)
				_index[case] = dedans
			for maillage: MeshInstance3D in dedans:
				if deja.has(maillage):
					continue
				deja[maillage] = true
				if not maillage.is_visible_in_tree() or maillage.mesh == null:
					continue
				var boite := maillage.global_transform * maillage.get_aabb()
				if boite.end.y > sol and boite.grow(rayon).intersects_segment(depart, arrivee) \
						and not _est_un_sol(boite, heros.global_position):
					vus.append(maillage)
	return vus


# Le sol : plus large que haut, sous lui (un terrain, une place, un plancher qui déborde).
static func _est_un_sol(boite: AABB, pieds: Vector3) -> bool:
	return Rect2(boite.position.x, boite.position.z, boite.size.x, boite.size.z).has_point(Vector2(pieds.x, pieds.z)) \
		and boite.size.y < 0.15 * maxf(boite.size.x, boite.size.z)


# Le décor est rangé par cases de CASE m une fois posé : ce qui arrive ensuite (un lieu bâti au
# chargement, une maison construite) y entre à l'image suivante, sa place prise.
func _ranger(maillage: MeshInstance3D) -> void:
	if maillage.mesh == null or maillage.get_aabb().size == Vector3.ZERO or not _est_du_decor(maillage, get_parent()):
		return
	var boite := maillage.global_transform * maillage.get_aabb()
	if maxf(boite.size.x, boite.size.z) > TROP_GRAND:
		return
	for matiere: Material in _matieres_de(maillage):
		if not _pretes.has(matiere):
			_pretes[matiere] = [_copie_qui_s_efface(matiere)]
	for x in range(floori(boite.position.x / CASE), floori(boite.end.x / CASE) + 1):
		for z in range(floori(boite.position.z / CASE), floori(boite.end.z / CASE) + 1):
			_index.get_or_add(Vector2i(x, z), []).append(maillage)


func _ranger_les_nouveaux() -> void:
	for arrive: Variant in _arrives:
		if is_instance_valid(arrive) and arrive.is_inside_tree():
			_ranger(arrive)
	_arrives.clear()


func _arrive(noeud: Node) -> void:
	if noeud is MeshInstance3D:
		_arrives.append(noeud)


# Ni lui, ni un personnage, ni un arbre (déjà fait), ni ce qui s'efface déjà par ailleurs.
func _est_du_decor(maillage: MeshInstance3D, heros: Node3D) -> bool:
	if genants.has(maillage):
		return true
	var noeud: Node = maillage
	while noeud != null and not noeud is Viewport:
		if noeud == heros or noeud is CharacterBody3D or noeud is RigidBody3D or noeud is Area3D:
			return false
		noeud = noeud.get_parent()
	for surface in maillage.mesh.get_surface_count():
		var matiere := maillage.get_active_material(surface)
		if matiere in materiaux or matiere in _copies.values() or not _peut_s_effacer(matiere):
			return false
	return true


static func _peut_s_effacer(matiere: Material) -> bool:
	if matiere is BaseMaterial3D:
		return matiere.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and matiere.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED
	return matiere is ShaderMaterial and _sait_s_effacer(matiere)


func _prendre(maillage: MeshInstance3D) -> void:
	var taille := (maillage.global_transform * maillage.get_aabb()).size
	var lui := {"part": 0.0, "loin": 0.0, "entier": maxf(taille.x, maxf(taille.y, taille.z)) < Catalogue.reglage("decor_petit_m"),
		"surfaces": [], "dessus": maillage.material_override}
	if maillage.material_override != null:
		var copie := _une_copie(maillage.material_override)
		lui["surfaces"].append([-1, maillage.material_override, copie])
		maillage.material_override = copie
	else:
		for surface in maillage.mesh.get_surface_count():
			var avant := maillage.get_surface_override_material(surface)
			var origine := maillage.get_active_material(surface)
			var copie := _une_copie(origine)
			lui["surfaces"].append([surface, avant, copie, origine])
			maillage.set_surface_override_material(surface, copie)
	genants[maillage] = lui
	var debug := get_node("/root/Debug")
	debug.noter("camera", "s'efface, entre elle et le héros : %s (%s), en %s" % [
		maillage.name, "en entier" if lui["entier"] else "un disque", debug.lieu(maillage.global_position)])


func _rendre(maillage: MeshInstance3D) -> void:
	var lui: Dictionary = genants[maillage]
	genants.erase(maillage)
	for surface: Array in lui["surfaces"]:
		if surface[0] < 0:
			maillage.material_override = lui["dessus"]
		else:
			maillage.set_surface_override_material(surface[0], surface[1])
		# La copie resservira : elle est déjà prête.
		poser_bornes(surface[2], Vector2.ZERO)
		_pretes.get_or_add(lui["dessus"] if surface[0] < 0 else surface[3], []).append(surface[2])
	get_node("/root/Debug").noter("camera", "revenu : %s" % maillage.name)


func _une_copie(origine: Material) -> Material:
	var libres: Array = _pretes.get(origine, [])
	return libres.pop_back() if not libres.is_empty() else _copie_qui_s_efface(origine)


static func _matieres_de(maillage: MeshInstance3D) -> Array:
	if maillage.material_override != null:
		return [maillage.material_override]
	var lues := []
	for surface in maillage.mesh.get_surface_count():
		if maillage.get_active_material(surface) != null:
			lues.append(maillage.get_active_material(surface))
	return lues


# Une copie à lui, entière au départ : les autres dessins qui ont la même matière ne bougent pas.
static func _copie_qui_s_efface(origine: Material) -> Material:
	var copie: Material = origine.duplicate()
	if copie is BaseMaterial3D:
		copie.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	poser_bornes(copie, Vector2.ZERO)
	return copie


## [param decor] ne bouchera plus la vue, lui non plus. Ses matières sont remplacées par
## une copie : les autres objets qui s'en servent ne changent pas. [param opacite] : ce qu'il
## en reste devant le héros. Un danger devient transparent, il ne disparaît jamais. Une matière
## à shader suit aussi, si son shader a l'uniform « distance_fade_reste » et s'en sert.
static func effacer_aussi(decor: Node3D, opacite := 0.0) -> void:
	var maillages := decor.find_children("*", "MeshInstance3D", true, false)
	if decor is MeshInstance3D:
		maillages.append(decor)
	for maillage: MeshInstance3D in maillages:
		for surface in maillage.mesh.get_surface_count():
			var origine := maillage.get_active_material(surface)
			if not _sait_s_effacer(origine) or origine in _copies.values():
				continue
			var cle := [origine, opacite]
			if not _copies.has(cle):
				_copies[cle] = _copier(origine, opacite)
			if maillage.material_override != null:
				maillage.material_override = _copies[cle]
			else:
				maillage.set_surface_override_material(surface, _copies[cle])


## Tout [param decor] s'efface, même ce qui est derrière le héros : [param part], de 0 (comme
## les autres) à 1 (plus rien). Après effacer_aussi().
static func effacer_en_entier(decor: Node3D, part: float) -> void:
	var copies := _copies.values()
	for maillage: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		for surface in maillage.mesh.get_surface_count():
			var copie := maillage.get_active_material(surface)
			if copie in copies:
				_entiers[copie] = part
	_a_regler = true


# Ce qui reste est une seconde couche, de la même couleur : là où la première est entière,
# elle ne se voit pas.
static func _copier(origine: Material, opacite: float) -> Material:
	var copie: Material = origine.duplicate()
	if copie is ShaderMaterial:
		copie.set_shader_parameter("distance_fade_reste", opacite)
		return copie
	if opacite > 0.0:
		var reste: BaseMaterial3D = origine.duplicate()
		reste.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		reste.albedo_color.a = opacite
		reste.set_meta("opacite", opacite)
		copie.next_pass = reste
	return copie


static func _sait_s_effacer(matiere: Material) -> bool:
	if matiere is ShaderMaterial:
		return matiere.shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u["name"] == "distance_fade_reste")
	return matiere is BaseMaterial3D


func _chercher() -> void:
	var scene := get_parent().get_parent()
	for maillage: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh != null and _est_un_arbre(maillage):  # le sillon d'un rocher à pousser est vide au départ
			_retenir(maillage.mesh)
	for paquet: MultiMeshInstance3D in scene.find_children("Arbres_*", "MultiMeshInstance3D", true, false):
		_retenir(paquet.multimesh.mesh)
	_regler()
	for maillage: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_ranger(maillage)
	get_tree().node_added.connect(_arrive)


func _est_un_arbre(noeud: Node) -> bool:
	while noeud != null:
		var corps := noeud as CollisionObject3D
		if corps != null:
			return corps.collision_layer & Calques.ARBRES != 0
		noeud = noeud.get_parent()
	return false


func _retenir(maillage: Mesh) -> void:
	for surface in maillage.get_surface_count():
		var materiau := maillage.surface_get_material(surface)
		if (materiau is BaseMaterial3D or materiau is ShaderMaterial) and not materiau in materiaux:
			materiaux.append(materiau)


func _regler() -> void:
	# Distance maximale au-dessus de la minimale : c'est le PROCHE qui s'efface.
	var fin := maxf(_longueur - MARGE, 0.2)
	_reglees = _copies.size()
	_a_regler = false
	for materiau: Material in materiaux + _copies.values():
		if materiau is BaseMaterial3D:
			materiau.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		var part: float = _entiers.get(materiau, 0.0)
		poser_bornes(materiau, Vector2(lerpf(maxf(fin - LARGEUR, 0.1), TOUT * 0.7, part * part), lerpf(fin, TOUT, part)))
		if _entiers.has(materiau) and materiau.next_pass != null and materiau.next_pass.has_meta("opacite"):
			materiau.next_pass.albedo_color.a = float(materiau.next_pass.get_meta("opacite")) * (1.0 - part)


## Invisible avant la première distance (m), entier après la seconde.
static func bornes(materiau: Material) -> Vector2:
	if materiau is ShaderMaterial:
		return Vector2(materiau.get_shader_parameter("distance_fade_min_distance"),
			materiau.get_shader_parameter("distance_fade_max_distance"))
	return Vector2(materiau.distance_fade_min_distance, materiau.distance_fade_max_distance)


static func poser_bornes(materiau: Material, b: Vector2) -> void:
	if materiau is ShaderMaterial:
		materiau.set_shader_parameter("distance_fade_min_distance", b.x)
		materiau.set_shader_parameter("distance_fade_max_distance", b.y)
	else:
		materiau.distance_fade_min_distance = b.x
		materiau.distance_fade_max_distance = b.y
