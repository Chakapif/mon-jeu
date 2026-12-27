extends Node
## =============================================================================
## bulle_decor.gd — Le décor coûte selon ce qui entoure le joueur
## =============================================================================
## Au lancement, chaque « paquet » (MultiMesh) du décor est découpé en petites
## cases au sol. Godot peut alors ne pas dessiner les cases hors du champ de
## vision ou trop loin : un paquet unique, lui, est dessiné en entier dès qu'un
## seul de ses arbres est visible.
##
## Les scènes ne sont PAS modifiées : on continue à les éditer normalement dans
## Godot. Rien n'est chargé ni déchargé pendant le jeu (pas d'à-coups quand la
## caméra tourne). Les collisions ne sont pas touchées : des troncs immobiles ne
## coûtent rien de mesurable, et la carte des chemins des squelettes les lit tous.
##
## À la taille actuelle, la découpe envoie bien moins d'arbres au dessin mais
## augmente les appels de dessin ; elle sert surtout aux forêts plus grandes.
##
## Deux distances (Godot fait le tri lui-même, sans code à chaque image) :
##   - les détails (buissons, petits rochers) : RAYON_DETAILS, propre au décor
##     (les ennemis ont le leur dans bulle_monde.gd) ;
##   - les arbres : DISTANCE_ARBRES, plus loin, pour ne pas voir le monde surgir.
## Le terrain, l'eau et le château ne sont pas concernés : visibles de loin.

## Au-delà, les buissons et petits rochers disparaissent en fondu. Provisoire.
const RAYON_DETAILS := 100.0

## Côté d'une case, en mètres : le seul réglage de la découpe. Choisi par la
## mesure (outils/mesurer_decor.gd) entre 15, 25 et 40 : plus petit = moins de
## triangles mais beaucoup plus d'appels de dessin.
const TAILLE_CASE := 40.0
## Au-delà, les arbres disparaissent en fondu. Valeur provisoire.
const DISTANCE_ARBRES := 200.0
## Brouillard léger de Godot (Environment, mode « profondeur ») : il adoucit
## l'apparition du décor au loin. Distances mesurées depuis la caméra, qui est
## jusqu'à 8 m derrière le joueur. Il commence après la plus longue portée de
## sort des données (27,9 m) et la détection des squelettes (15 m).
const BROUILLARD := true
const BROUILLARD_DEBUT := 45.0
const BROUILLARD_FIN := 230.0
## Voile maximal (0 à 1), atteint à BROUILLARD_FIN. Sous 1, le château et les
## reliefs lointains se devinent toujours.
const BROUILLARD_OPACITE := 0.65
## Longueur du fondu avant disparition, en mètres. Le fondu n'existe qu'avec le
## rendu Forward+ : en Compatibility (le jeu Windows), le décor disparaît d'un
## coup, d'où l'intérêt du brouillard.
const FONDU := 10.0
## Les distances sont mesurées depuis la caméra, qui recule jusqu'à 8 m derrière
## le joueur (zoom_max de camera_rig.gd).
const RECUL_CAMERA := 8.0
## Plus bas que cela (en mètres), un objet est un détail ; sinon c'est un arbre.
const HAUTEUR_DETAIL := 2.0
## Scènes de main.tscn qui ne sont pas du décor à découper ou à masquer.
const SCENES_EXCLUES := [
	"res://scenes/terrain.tscn", "res://scenes/chateau.tscn",
	"res://scenes/player.tscn", "res://scenes/hud.tscn", "res://scenes/ennemi.tscn",
]
const NOM_CASES := "CasesBulle"

var taille_case := TAILLE_CASE
var rayon_details := RAYON_DETAILS
var distance_arbres := DISTANCE_ARBRES

var _conteneurs: Array[Node] = []
var _paquets_masques: Array[MultiMeshInstance3D] = []
var _objets_bornes: Array[GeometryInstance3D] = []


func _ready() -> void:
	construire()
	regler_brouillard()


## Règle le brouillard sur l'Environment de la scène. Sa couleur est celle de
## l'horizon du ciel : à rappeler si le ciel change (jour et nuit, plus tard).
func regler_brouillard() -> void:
	var monde := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if monde == null or monde.environment == null:
		return
	var env := monde.environment
	env.fog_enabled = BROUILLARD
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = BROUILLARD_DEBUT
	env.fog_depth_end = BROUILLARD_FIN
	env.fog_depth_curve = 1.0
	env.fog_density = BROUILLARD_OPACITE
	env.fog_sky_affect = 0.0
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		env.fog_light_color = (env.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color


## Découpe et borne le décor avec les réglages courants (rejouable).
func construire() -> void:
	defaire()
	for groupe in get_parent().get_children():
		if groupe is Node3D and groupe.scene_file_path != "" \
				and not groupe.scene_file_path in SCENES_EXCLUES:
			_traiter(groupe)


## Remet le décor tel qu'il est dans les scènes.
func defaire() -> void:
	for conteneur in _conteneurs:
		conteneur.free()
	for paquet in _paquets_masques:
		paquet.visible = true
	for objet in _objets_bornes:
		_borner(objet, 0.0, 0.0)
	_conteneurs.clear()
	_paquets_masques.clear()
	_objets_bornes.clear()


func _traiter(groupe: Node3D) -> void:
	# Des personnages ne sont pas du décor.
	if not groupe.find_children("*", "CharacterBody3D", true, false).is_empty():
		return
	var paquets: Array = groupe.find_children("*", "MultiMeshInstance3D", true, false)
	var objets: Array = groupe.find_children("*", "MeshInstance3D", true, false)

	if not paquets.is_empty():
		# Enfant « interne » : invisible pour les scripts qui parcourent la scène
		# (vérificateur, appariement arbre ↔ collision), mais masqué avec elle.
		var conteneur := Node3D.new()
		conteneur.name = NOM_CASES
		groupe.add_child(conteneur, false, Node.INTERNAL_MODE_BACK)
		_conteneurs.append(conteneur)
		for paquet: MultiMeshInstance3D in paquets:
			_decouper(paquet, conteneur)

	for objet: MeshInstance3D in objets:
		if objet.mesh == null:
			continue
		var boite := objet.global_transform * objet.mesh.get_aabb()
		_borner(objet, _distance_pour(boite.size.y), _rayon_a_plat(boite))
		_objets_bornes.append(objet)


func _decouper(paquet: MultiMeshInstance3D, conteneur: Node3D) -> void:
	var source := paquet.multimesh
	if not paquet.visible or source == null or source.mesh == null or source.instance_count == 0:
		return
	var donnees := source.buffer
	# Disposition du buffer : 12 nombres de transformation (l'origine est aux
	# rangs 3, 7 et 11), puis les couleurs et données éventuelles.
	@warning_ignore("integer_division")
	var pas := donnees.size() / source.instance_count

	var cases := {}  # case -> {donnees, boite, hauteur}
	for i in source.instance_count:
		var o := i * pas
		var instance := Transform3D(
			Basis(Vector3(donnees[o], donnees[o + 4], donnees[o + 8]),
				Vector3(donnees[o + 1], donnees[o + 5], donnees[o + 9]),
				Vector3(donnees[o + 2], donnees[o + 6], donnees[o + 10])),
			Vector3(donnees[o + 3], donnees[o + 7], donnees[o + 11]))
		var monde := paquet.global_transform * instance
		var cle := Vector2i((Vector2(monde.origin.x, monde.origin.z) / taille_case).floor())
		var boite := monde * source.mesh.get_aabb()
		if not cases.has(cle):
			cases[cle] = {"donnees": PackedFloat32Array(), "boite": boite, "hauteur": 0.0}
		var contenu: Dictionary = cases[cle]
		contenu.donnees.append_array(donnees.slice(o, o + pas))
		contenu.boite = contenu.boite.merge(boite)
		contenu.hauteur = maxf(contenu.hauteur, boite.size.y)

	var repere := (conteneur.get_parent() as Node3D).global_transform.affine_inverse()
	for cle: Vector2i in cases:
		var contenu: Dictionary = cases[cle]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = source.transform_format
		multimesh.use_colors = source.use_colors
		multimesh.use_custom_data = source.use_custom_data
		multimesh.mesh = source.mesh
		@warning_ignore("integer_division")
		multimesh.instance_count = contenu.donnees.size() / pas
		multimesh.buffer = contenu.donnees

		var case := MultiMeshInstance3D.new()
		case.name = "%s_%d_%d" % [paquet.name, cle.x, cle.y]
		case.multimesh = multimesh
		case.transform = repere * paquet.global_transform
		case.cast_shadow = paquet.cast_shadow
		case.material_override = paquet.material_override
		case.layers = paquet.layers
		_borner(case, _distance_pour(contenu.hauteur), _rayon_a_plat(contenu.boite))
		conteneur.add_child(case)

	paquet.visible = false
	_paquets_masques.append(paquet)


func _distance_pour(hauteur: float) -> float:
	return rayon_details if hauteur < HAUTEUR_DETAIL else distance_arbres


static func _rayon_a_plat(boite: AABB) -> float:
	return Vector2(boite.size.x, boite.size.z).length() * 0.5


## Godot mesure la distance jusqu'au centre de la boîte : on ajoute son rayon
## pour que rien ne disparaisse à moins de « distance » mètres du joueur.
## Distance 0 = pas de limite.
func _borner(objet: GeometryInstance3D, distance: float, rayon: float) -> void:
	var limite := distance > 0.0
	objet.visibility_range_end = distance + rayon + RECUL_CAMERA + FONDU if limite else 0.0
	objet.visibility_range_end_margin = FONDU if limite else 0.0
	objet.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF \
		if limite else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
