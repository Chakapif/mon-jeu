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
## faits) n'y passent pas. Sur la carte d'essai seulement (« decor_efface_s »). Rien quand la caméra du jeu n'est pas à l'écran (fusil, longue-vue).
## Ne s'effacent jamais (#1739) : ce qui porte le héros (le corps sous ses pieds et ce qu'il
## dessine, ou un dessin sans corps sous ses pieds), un mur porteur (solide pour le bras de la
## caméra, d'au moins « decor_porteur_m » de haut et de long : le bras s'arrête devant, la
## caméra s'approche) et ce qui, aussi grand, est sous un nœud du groupe « mur_porteur » (la
## muraille ; un brasero posé là s'efface), et ce qui est sous un nœud du groupe « decor_qui_reste »
## (le canon : on vise avec, la caméra derrière lui ; elle ne s'approche pas pour autant). Une
## pièce faite d'un seul tenant (sol, mur, porte et plafond du Verrou) a une boîte qui contient
## le héros et la caméra : elle s'effaçait autour de lui. Si ce qui reste le cache (le bras est
## passé par une ouverture de ses collisions), la caméra s'approche devant (camera_rig.gd,
## devant_le_decor). Au journal : « reste : … ».
## Réglages « decor_* » de data/reglages.json ; au journal [camera], ce qui s'efface et revient.

const Calques := preload("res://scripts/calques.gd")
const Arbres := preload("res://scripts/arbres.gd")
## L'effacement s'arrête à cette distance devant le joueur (m)...
const MARGE := 0.3
## ...et se fait progressivement sur cette longueur (m).
const LARGEUR := 1.0
## Effacé en entier, un corps l'est jusqu'à cette distance de la caméra (m).
const TOUT := 90.0
## Un petit dessin du décor qui gêne : sa trame s'étale sur cette longueur (m), il pâlit d'un coup.
const ENTIER := 20.0
## Ce qui est sous un nœud de ce groupe ne s'efface jamais, et la caméra ne vient pas devant.
const RESTE := &"decor_qui_reste"
const JAMAIS := "ne s'efface jamais"

var materiaux: Array[Material] = []

static var _copies := {}  # [matière d'origine, opacité] -> sa copie, qui s'efface
static var _entiers := {}  # copie -> à quel point elle s'efface en entier, de 0 à 1
static var _a_regler := false

var _longueur := -1.0
var _reglees := 0  # combien de copies l'étaient déjà

@onready var _bras: SpringArm3D = $"../CameraPivot/PitchPivot/SpringArm3D"
@onready var _camera: Camera3D = _bras.get_node("Camera3D")
@onready var _rig: Node3D = $"../CameraPivot"

## Ce qui gêne en ce moment : MeshInstance3D ou MultiMeshInstance3D -> {"part" (0 entier, 1 effacé), "loin" (secondes
## depuis qu'il ne gêne plus), "entier", "surfaces" : [[n° de surface, matière d'avant, copie]],
## "dessus" : la matière qu'il avait par-dessus tout, ou null}.
var genants := {}

## Côté des cases où le décor est rangé (m), et au-delà, trop grand pour en être (le terrain).
const CASE := 8.0
const TROP_GRAND := 400.0
var _index := {}          # Vector2i (case en x, z) -> [GeometryInstance3D]
## Les copies qui s'effacent, faites d'avance quand le décor est rangé (pendant l'ouverture) :
## la première fois qu'une matière s'efface, rien n'est à préparer. Matière -> [copies libres].
var _pretes := {}
## Le plus long passage de l'effacement du décor, en microsecondes (le test le lit).
var pire_us := 0
var _arrives: Array = []
## Ce qui touche la ligne mais reste (il porte le héros, un mur porteur) : dessin -> secondes
## depuis qu'il ne la touche plus. Au journal une fois à son arrivée.
var _gardes := {}
var _gardes_vus := {}  # ceux de cette image -> pourquoi
var _decor_s_efface := false  # « decor_efface_s » à 0 : la carte garde sa vue d'avant


func _ready() -> void:
	# Différé : le joueur est prêt avant que le reste de la scène le soit.
	_chercher.call_deferred()


func _process(delta: float) -> void:
	var longueur := _bras.get_hit_length()
	if absf(longueur - _longueur) > 0.05 or _copies.size() != _reglees or _a_regler:
		_longueur = longueur
		_regler()
	if _decor_s_efface or not genants.is_empty():
		var debut := Time.get_ticks_usec()
		_effacer_le_decor(delta)
		pire_us = maxi(pire_us, Time.get_ticks_usec() - debut)


# --- Le décor entre la caméra et le héros ----------------------------------------------------

func _effacer_le_decor(delta: float) -> void:
	var heros := get_parent() as Node3D
	var actif := _camera.current and heros.is_inside_tree()
	var vus := _genants_vus(heros) if actif else []
	if not actif:
		_rig.devant_le_decor = INF
		_gardes_vus.clear()  # sinon un dessin parti entre-temps y resterait
	_noter_les_gardes(delta)
	for maillage: GeometryInstance3D in vus:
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
		var maillage: GeometryInstance3D = cle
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
			var la := _camera.global_position.distance_to(maillage.global_transform * _boite_de(maillage).get_center())
			b = Vector2(la - (1.0 - part) * ENTIER, la + part * ENTIER)
		for surface: Array in lui["surfaces"]:
			poser_bornes(surface[2], b)


# Les dessins dont la boîte, élargie, touche la ligne de la caméra au héros. Une seule
# recherche : les cases du rangement (_index) que la ligne traverse.
func _genants_vus(heros: Node3D) -> Array:
	_ranger_les_nouveaux()
	# Depuis le bout du bras, pas depuis la caméra : approchée devant ce qui reste (plus bas),
	# elle ne le perd pas de vue, et ne recule pas pour revenir à l'image suivante.
	var depart := _bras.global_position + _bras.global_basis.z * _bras.get_hit_length()
	var arrivee := heros.global_position + Vector3.UP * 1.0
	if depart.distance_to(arrivee) < 0.3:
		_rig.devant_le_decor = INF
		return []
	var rayon: float = Catalogue.reglage("decor_rayon_m")
	var sol: float = heros.global_position.y + Catalogue.reglage("decor_sol_m")
	var ligne := AABB(depart, Vector3.ZERO).expand(arrivee)
	var vus := []
	var deja := {}
	_gardes_vus.clear()
	var dessous := _sous_les_pieds(heros)
	for x in range(floori(ligne.position.x / CASE), floori(ligne.end.x / CASE) + 1):
		for z in range(floori(ligne.position.z / CASE), floori(ligne.end.z / CASE) + 1):
			var case := Vector2i(x, z)
			var dedans: Array = _index.get(case, [])
			if dedans.any(func(m: Variant) -> bool: return not is_instance_valid(m)):
				dedans = dedans.filter(is_instance_valid)
				_index[case] = dedans
			for maillage: GeometryInstance3D in dedans:
				if deja.has(maillage):
					continue
				deja[maillage] = true
				if not maillage.is_visible_in_tree() or _forme(maillage) == null:
					continue
				var boite := maillage.global_transform * _boite_de(maillage)
				if boite.end.y > sol and boite.grow(rayon).intersects_segment(depart, arrivee) \
						and not _est_un_sol(boite, heros.global_position):
					var garde := _ne_s_efface_pas(maillage, boite, dessous)
					if garde.is_empty():
						vus.append(maillage)
					else:
						_gardes_vus[maillage] = garde
	_rig.devant_le_decor = _devant_ce_qui_reste(depart, heros.global_position)
	return vus


## Ce qui reste et cacherait le héros : la caméra vient devant (#1739). La longueur du bras à ne
## pas dépasser : la plus grande d'où le plus possible de sa silhouette (pieds, poitrine, épée levée, au milieu
## et de chaque côté) se voit, par les vrais
## triangles de ce qui reste (sa boîte ne dit pas s'il cache), en raccourcissant de PAS_M. INF :
## rien ne le cache au bout du bras, ou rien n'y gagne (elle ne finit pas dans sa tête).
func _devant_ce_qui_reste(bout: Vector3, pieds: Vector3) -> float:
	var origine := _bras.global_position
	var longueur := origine.distance_to(bout)
	var restent := []  # [triangles, repère inverse, nom]
	for maillage: GeometryInstance3D in _gardes_vus:
		if not maillage is MeshInstance3D:
			continue  # un paquet (la muraille) : ses blocs arrêtent déjà le bras
		if _gardes_vus[maillage] == JAMAIS:
			continue  # le canon : le héros est dedans, ou juste derrière
		var triangles: TriangleMesh = (maillage as MeshInstance3D).mesh.generate_triangle_mesh()
		if triangles != null:
			restent.append([triangles, maillage.global_transform.affine_inverse(), String(maillage.name)])
	var longueur_vue := INF
	var qui := ""
	if not restent.is_empty() and longueur > COURT_M:
		var sens := (bout - origine) / longueur
		var points := []
		# Sa silhouette entière, l'épée levée et le bouclier compris (« decor_silhouette_* ») :
		# par une porte, on ne verrait que son milieu.
		var droite := _camera.global_basis.x * Catalogue.reglage("decor_silhouette_large_m")
		var sommet: float = Catalogue.reglage("decor_silhouette_haut_m")
		for haut: float in [0.2, sommet / 2.0 + 0.1, sommet]:
			for cote: float in [-1.0, 0.0, 1.0]:
				points.append(pieds + Vector3.UP * haut + droite * cote)
		var t := longueur
		var au_bout := 0          # points cachés depuis le bout du bras
		var moins := points.size() + 1
		while t > COURT_M:
			var cache := _ce_qui_cache(restent, points, origine + sens * t)
			if qui.is_empty():
				qui = cache[1]
				au_bout = cache[0]
			if cache[0] < moins:
				moins = cache[0]
				longueur_vue = t
			if moins == 0:
				break
			t -= PAS_M
		# Dans un coin, un côté de sa silhouette est dans le mur : jamais tout. Elle vient quand
		# même, là d'où il se voit le mieux, si elle y gagne vraiment.
		if longueur_vue == longueur or moins > 0 and au_bout - moins < GAIN_POINTS:
			longueur_vue = INF
	# Tenue « decor_garde_s » après avoir cessé de le cacher : le bras qui tremble d'une image à
	# l'autre ne la fait pas aller et venir.
	if longueur_vue != INF:
		_tenue = longueur_vue
		_tenue_s = 0.0
	elif _tenue != INF:
		_tenue_s += get_process_delta_time()
		if _tenue_s <= Catalogue.reglage("decor_garde_s"):
			return _tenue
		_tenue = INF
	if (longueur_vue == INF) != _approchee.is_empty():
		var debug := get_node("/root/Debug")
		debug.noter("camera", "revenue au bout du bras" if longueur_vue == INF else "s'approche à %.1f m (au lieu de %.1f) : %s le cacherait, en %s" % [
			longueur_vue, longueur, qui, debug.lieu(pieds)])
		_approchee = "" if longueur_vue == INF else qui
	return longueur_vue


const PAS_M := 0.25
const COURT_M := 0.6
const GAIN_POINTS := 3  # sur les neuf de sa silhouette


## Combien de ces points sont cachés, et par qui (le premier trouvé).
static func _ce_qui_cache(restent: Array, points: Array, camera: Vector3) -> Array:
	var combien := 0
	var qui := ""
	for point: Vector3 in points:
		for lui: Array in restent:
			var vers_lui: Transform3D = lui[1]
			if not (lui[0] as TriangleMesh).intersect_segment(vers_lui * point, vers_lui * camera).is_empty():
				combien += 1
				if qui.is_empty():
					qui = lui[2]
				break
	return [combien, qui]


var _approchee := ""  # ce qui l'a fait approcher, ou vide
var _tenue := INF  # la dernière longueur d'où il se voyait
var _tenue_s := 0.0  # depuis quand plus rien ne le cache


## Le corps sous ses pieds, et où il pose le pied ; vide en l'air.
func _sous_les_pieds(heros: Node3D) -> Dictionary:
	var pieds := heros.global_position
	var rayon := PhysicsRayQueryParameters3D.create(pieds + Vector3.UP * 0.3, pieds + Vector3.DOWN * 1.0,
		Calques.DECOR | Calques.CRENEAUX)
	if heros is CollisionObject3D:
		rayon.exclude = [(heros as CollisionObject3D).get_rid()]
	return heros.get_world_3d().direct_space_state.intersect_ray(rayon)


## Pourquoi ce dessin reste, même entre la caméra et le héros ; vide : il s'efface.
func _ne_s_efface_pas(maillage: GeometryInstance3D, boite: AABB, dessous: Dictionary) -> String:
	var haut: float = Catalogue.reglage("decor_porteur_m")
	var grand := boite.size.y >= haut and maxf(boite.size.x, boite.size.z) >= haut
	var corps: CollisionObject3D = null
	var noeud: Node = maillage.get_parent()
	while noeud != null and not noeud is Viewport:
		if noeud.is_in_group(RESTE):
			return JAMAIS
		if grand and noeud.is_in_group(&"mur_porteur"):
			return "mur porteur (%s)" % noeud.name
		if corps == null and noeud is CollisionObject3D:
			corps = noeud
		noeud = noeud.get_parent()
	if corps == null:
		for enfant in maillage.get_children():
			if enfant is CollisionObject3D:
				corps = enfant
				break
	if not dessous.is_empty():
		var porte := dessous["collider"] as Node
		if corps != null and porte != null and (porte == corps or corps.is_ancestor_of(porte) or porte.is_ancestor_of(corps)):
			return "il porte le héros"
		if corps == null and boite.grow(0.15).has_point(dessous["position"]):
			return "il porte le héros"
	if grand and corps != null and corps.collision_layer & _bras.collision_mask != 0:
		return "mur porteur, la caméra s'approche"
	return ""


func _noter_les_gardes(delta: float) -> void:
	var garde: float = Catalogue.reglage("decor_garde_s")
	for maillage: Variant in _gardes.keys():
		_gardes[maillage] += delta
		if not is_instance_valid(maillage) or _gardes[maillage] > garde:
			_gardes.erase(maillage)
	for maillage: GeometryInstance3D in _gardes_vus:
		if not _gardes.has(maillage):
			var debug := get_node("/root/Debug")
			debug.noter("camera", "reste : %s, entre elle et le héros, %s, en %s" % [
				maillage.name, _gardes_vus[maillage], debug.lieu(maillage.global_position)])
		_gardes[maillage] = 0.0


# Le sol : plus large que haut, sous lui (un terrain, une place, un plancher qui déborde).
static func _est_un_sol(boite: AABB, pieds: Vector3) -> bool:
	return Rect2(boite.position.x, boite.position.z, boite.size.x, boite.size.z).has_point(Vector2(pieds.x, pieds.z)) \
		and boite.size.y < 0.15 * maxf(boite.size.x, boite.size.z)


# Le décor est rangé par cases de CASE m une fois posé : ce qui arrive ensuite (un lieu bâti au
# chargement, une maison construite) y entre à l'image suivante, sa place prise.
func _ranger(maillage: GeometryInstance3D) -> void:
	if _forme(maillage) == null or _boite_de(maillage).size == Vector3.ZERO or not _est_du_decor(maillage, get_parent()):
		return
	var boite := maillage.global_transform * _boite_de(maillage)
	if maxf(boite.size.x, boite.size.z) > TROP_GRAND:
		return
	for matiere: Material in _matieres_de(maillage):
		if not _pretes.has(matiere):
			_pretes[matiere] = [_copie_qui_s_efface(matiere)]
	for x in range(floori(boite.position.x / CASE), floori(boite.end.x / CASE) + 1):
		for z in range(floori(boite.position.z / CASE), floori(boite.end.z / CASE) + 1):
			_index.get_or_add(Vector2i(x, z), []).append(maillage)


func _ranger_les_nouveaux() -> void:
	# Un lieu bâti d'un coup apporte des centaines de dessins : quelques millisecondes par image,
	# le reste à la suivante.
	var debut := Time.get_ticks_usec()
	while not _arrives.is_empty() and Time.get_ticks_usec() - debut < RANGER_US:
		var arrive: Variant = _arrives.pop_back()
		if not is_instance_valid(arrive) or not arrive.is_inside_tree():
			continue
		# Les arbres de nature.gd se plantent par étapes, souvent après l'ouverture : ils
		# s'effacent comme les autres dès qu'ils arrivent.
		if not _de_la_nature(arrive):
			_ranger(arrive)


const RANGER_US := 2000


func _arrive(noeud: Node) -> void:
	if noeud is MeshInstance3D or noeud is MultiMeshInstance3D:
		_arrives.append(noeud)


# Ni lui, ni un personnage, ni un arbre (déjà fait), ni ce qui s'efface déjà par ailleurs.
func _est_du_decor(maillage: GeometryInstance3D, heros: Node3D) -> bool:
	if genants.has(maillage):
		return true
	# Une ombre seule ne se voit pas ; les arbres ont leur effacement ; l'herbe, la longue-vue la traverse.
	if maillage.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			or String(maillage.name).begins_with("Arbres_") or maillage.is_in_group(&"pas_un_obstacle"):
		return false
	var noeud: Node = maillage
	while noeud != null and not noeud is Viewport:
		if noeud == heros or noeud is CharacterBody3D or noeud is RigidBody3D or noeud is Area3D:
			return false
		noeud = noeud.get_parent()
	var matieres := _matieres_de(maillage)
	# Un paquet n'a qu'une matière par-dessus tout : il en faut une seule, ou c'est la sienne.
	if matieres.is_empty() or (maillage is MultiMeshInstance3D and matieres.size() > 1):
		return false
	if maillage is MeshInstance3D and maillage.material_override == null:
		for surface in _forme(maillage).get_surface_count():
			if maillage.get_active_material(surface) == null:
				return false
	for matiere: Material in matieres:
		if matiere in materiaux or matiere in _copies.values() or not _peut_s_effacer(matiere):
			return false
	return true


static func _peut_s_effacer(matiere: Material) -> bool:
	if matiere is BaseMaterial3D:
		return matiere.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and matiere.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED
	return matiere is ShaderMaterial and matiere.shader != null and (_sait_s_effacer(matiere) or _a_ses_bornes(matiere) or _trame_possible(matiere.shader))


static func _a_ses_bornes(matiere: ShaderMaterial) -> bool:
	return matiere.shader != null and matiere.shader.get_shader_uniform_list().any(
		func(u: Dictionary) -> bool: return u["name"] == "distance_fade_min_distance")


# Un shader de surface sans fondu (les rochers, qui n'ont pas de trou pour rester rapides) :
# sa copie qui s'efface prend une variante avec la trame. L'original reste sans trou.
static func _trame_possible(shader: Shader) -> bool:
	# Un effet (une lueur, un voile, de l'eau) a sa transparence : il reste comme il est.
	return shader != null and shader.get_mode() == Shader.MODE_SPATIAL and shader.code.count("void fragment() {") == 1 \
		and not "ALPHA" in shader.code and not "blend_" in shader.code


static var _variantes := {}  # shader -> la même avec la trame


static func _variante_tramee(shader: Shader) -> Shader:
	if not _variantes.has(shader):
		var variante := Shader.new()
		variante.code = _includes_absolus(shader).replace("void fragment() {", TRAME)
		_variantes[shader] = variante
	return _variantes[shader]


# La copie n'a pas de chemin : un #include "voisin.gdshaderinc" ne s'y trouverait plus.
static func _includes_absolus(shader: Shader) -> String:
	var dossier := shader.resource_path.get_base_dir()
	if dossier == "":
		return shader.code
	return RegEx.create_from_string("#include\\s+\"(?!res://)([^\"]+)\"").sub(shader.code, "#include \"%s/$1\"" % dossier, true)


## La trame des matériaux de Godot (DISTANCE_FADE_PIXEL_DITHER) ; bornes nulles : entier.
const TRAME := """uniform float distance_fade_min_distance = 0.0;
uniform float distance_fade_max_distance = 0.0;
void fragment() {
	if (distance_fade_max_distance > 0.0) {
		float fondu_decor = clamp((length(VERTEX) - distance_fade_min_distance) / max(distance_fade_max_distance - distance_fade_min_distance, 0.001), 0.0, 1.0);
		if (fondu_decor < 0.999 && (fondu_decor < 0.001 || fondu_decor < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))))) { discard; }
	}
"""


func _prendre(maillage: GeometryInstance3D) -> void:
	var taille := (maillage.global_transform * _boite_de(maillage)).size
	var lui := {"part": 0.0, "loin": 0.0, "entier": maxf(taille.x, maxf(taille.y, taille.z)) < Catalogue.reglage("decor_petit_m"),
		"surfaces": [], "dessus": maillage.material_override}
	if maillage.material_override != null or maillage is MultiMeshInstance3D:
		var origine: Material = _matieres_de(maillage)[0]
		var copie := _une_copie(origine)
		lui["surfaces"].append([-1, maillage.material_override, copie, origine])
		maillage.material_override = copie
	else:
		for surface in _forme(maillage).get_surface_count():
			var avant: Material = (maillage as MeshInstance3D).get_surface_override_material(surface)
			var origine: Material = (maillage as MeshInstance3D).get_active_material(surface)
			var copie := _une_copie(origine)
			lui["surfaces"].append([surface, avant, copie, origine])
			maillage.set_surface_override_material(surface, copie)
	genants[maillage] = lui
	var debug := get_node("/root/Debug")
	debug.noter("camera", "s'efface, entre elle et le héros : %s (%s), en %s" % [
		maillage.name, "en entier" if lui["entier"] else "un disque", debug.lieu(maillage.global_position)])


func _rendre(maillage: GeometryInstance3D) -> void:
	var lui: Dictionary = genants[maillage]
	genants.erase(maillage)
	for surface: Array in lui["surfaces"]:
		if surface[0] < 0:
			maillage.material_override = lui["dessus"]
		else:
			maillage.set_surface_override_material(surface[0], surface[1])
		# La copie resservira : elle est déjà prête.
		poser_bornes(surface[2], Vector2.ZERO)
		_pretes.get_or_add(surface[3], []).append(surface[2])
	get_node("/root/Debug").noter("camera", "revenu : %s" % maillage.name)


func _une_copie(origine: Material) -> Material:
	var libres: Array = _pretes.get(origine, [])
	return libres.pop_back() if not libres.is_empty() else _copie_qui_s_efface(origine)


static func _matieres_de(maillage: GeometryInstance3D) -> Array:
	if maillage.material_override != null:
		return [maillage.material_override]
	var lues := []
	var forme := _forme(maillage)
	for surface in forme.get_surface_count():
		var matiere: Material = maillage.get_active_material(surface) if maillage is MeshInstance3D else forme.surface_get_material(surface)
		if matiere != null and not matiere in lues:
			lues.append(matiere)
	return lues


## Sa boîte, dans son repère. Celle d'un paquet se calcule une fois, par son tampon (en
## --headless, Godot n'en rend pas) ; au-delà de PAQUET_MAX copies, ce n'est pas un objet du décor.
func _boite_de(noeud: GeometryInstance3D) -> AABB:
	if noeud is MeshInstance3D:
		return noeud.get_aabb()
	if not _boites.has(noeud):
		var lot: MultiMesh = (noeud as MultiMeshInstance3D).multimesh
		var nombre := lot.instance_count if lot.visible_instance_count < 0 else mini(lot.visible_instance_count, lot.instance_count)
		var boite := AABB()
		var tampon := lot.buffer
		if nombre > 0 and nombre <= PAQUET_MAX and lot.mesh != null and not tampon.is_empty():
			for i in nombre:
				var sienne := Arbres.lire_dans(tampon, lot.instance_count, i) * lot.mesh.get_aabb()
				boite = sienne if i == 0 else boite.merge(sienne)
		if boite.size == Vector3.ZERO:
			return boite  # pas encore rempli
		_boites[noeud] = boite
	return _boites[noeud]


const PAQUET_MAX := 400
var _boites := {}  # paquet -> sa boîte


## Ce qu'il dessine : son maillage, ou celui de son paquet.
static func _forme(noeud: GeometryInstance3D) -> Mesh:
	if noeud is MeshInstance3D:
		return noeud.mesh
	var lot: MultiMesh = (noeud as MultiMeshInstance3D).multimesh
	return lot.mesh if lot != null else null


# Une copie à lui, entière au départ : les autres dessins qui ont la même matière ne bougent pas.
static func _copie_qui_s_efface(origine: Material) -> Material:
	var copie: Material = origine.duplicate()
	if copie is BaseMaterial3D:
		copie.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	elif not _sait_s_effacer(copie) and not _a_ses_bornes(copie):
		copie.shader = _variante_tramee(copie.shader)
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
	_decor_s_efface = Catalogue.reglage("decor_efface_s") > 0.0
	if _decor_s_efface:
		for maillage: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
			if maillage is MeshInstance3D or maillage is MultiMeshInstance3D and not _de_la_nature(maillage):
				_ranger(maillage)
		get_tree().node_added.connect(_arrive)
	_regler()


var _cailloux: Array[Material] = []  # un caillou aux pieds du héros s'efface aussi


## Un paquet de nature.gd, qui couvre toute la carte : un arbre (« Arbres_… ») et un buisson
## (shader des arbres) s'effacent près de la caméra comme les arbres ; un caillou (petit, shader
## des rochers) aussi, par une copie tramée de sa matière. Les gros rochers restent sans trou.
func _de_la_nature(noeud: Node) -> bool:
	var paquet := noeud as MultiMeshInstance3D
	if paquet == null or paquet.multimesh == null or paquet.multimesh.mesh == null:
		return false
	var nom := String(paquet.name)
	if not (nom.begins_with("Arbres_") or nom.begins_with("Nature_")):
		return false
	var forme := paquet.multimesh.mesh
	var matiere := forme.surface_get_material(0) as ShaderMaterial
	if nom.begins_with("Arbres_") or matiere != null and _a_ses_bornes(matiere):
		_retenir(forme)
	elif matiere != null and paquet.material_override == null and _trame_possible(matiere.shader) \
			and forme.get_aabb().get_longest_axis_size() < Catalogue.reglage("decor_petit_m") * 0.5:
		var copie := _copie_qui_s_efface(matiere)
		paquet.material_override = copie
		materiaux.append(copie)
		_cailloux.append(copie)
	_a_regler = true
	return true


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
	for caillou: Material in _cailloux:
		poser_bornes(caillou, Vector2(_longueur + MARGE, _longueur + MARGE + LARGEUR))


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
