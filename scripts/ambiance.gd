extends Node3D
## =============================================================================
## ambiance.gd — L'ambiance spatiale : ciel, lumière, matières, dôme
## =============================================================================
## Posé sur la carte d'essai (scenes/essai.tscn, nœud Essais/Ambiance). Il change
## au chargement ce que les deux cartes ont en commun, sans toucher aux scènes ni
## aux modèles, et remet tout en place quand la carte se ferme.
## Quatre parties, chacune éteinte par son système (F1 ou /systeme) :
##   ciel_spatial, lumiere_spatiale, matieres_sobres, dome_magique
## « etoiles_rondes » et « reflets_du_ciel » s'ajoutent au ciel, « ombres_legeres » et
## « ombres_au_loin » au soleil, sur la carte d'essai seulement.
## Toutes les valeurs sont dans bdd/data/ambiance.json.

const CHEMIN_REGLAGES := "res://scripts/bdd/data/ambiance.json"
const CIEL := preload("res://scripts/ambiance_ciel.gdshader")
const Matieres := preload("res://scripts/ambiance_matieres.gd")
const Dome := preload("res://scripts/dome_magique.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const OmbresDuDecor := preload("res://scripts/ombres_du_decor.gd")
## « decoupes » d'un choix d'ombres : les parts de l'image d'ombre du soleil.
const DECOUPES := {1: DirectionalLight3D.SHADOW_ORTHOGONAL, 2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS}
const REGLAGE_DES_OMBRES := "rendering/lights_and_shadows/directional_shadow/"
## Le groupe appelé par les îles volantes qui arrivent.
const GROUPE_ILES := &"pierre_des_iles"
## Le groupe appelé par F1 pour changer les ombres sans recharger la carte.
const GROUPE_OMBRES := &"ombres_du_soleil"

## Le ciel et le soleil de la carte.
@export var environnement: NodePath
@export var soleil: NodePath

## Le choix fait dans F1, gardé quand la carte se recharge ; vide : celui des données.
static var ombres_choisies := ""

# Au moment d'entrer dans la carte : c'est elle qui dit quel monde est ouvert.
@onready var reglages := Monde.donnees(CHEMIN_REGLAGES)
## Côté, en pixels, de l'image où le soleil dessine ses ombres ; 0 : celui de project.godot.
var carte_des_ombres := 0
var _matieres := Matieres.new()
var _ombres_avant := {}  # les ombres de la scène, pour y revenir
var _ombres_du_decor := OmbresDuDecor.new()


func _ready() -> void:
	var monde := get_node(environnement) as WorldEnvironment
	# Une copie : l'original sert aussi à la carte de jeu.
	monde.environment = monde.environment.duplicate()
	if Catalogue.systeme_actif("lumiere_spatiale"):
		_eclairer(monde.environment, reglages["lumiere"])
	if Catalogue.systeme_actif("ombres_legeres"):
		_dessiner_les_ombres(reglages["ombres"]["carte_px"])
	if Catalogue.systeme_actif("ombres_au_loin"):
		_alleger_les_ombres()
	if Catalogue.systeme_actif("ciel_spatial"):
		_poser_le_ciel(monde.environment, reglages["ciel"])
	if Catalogue.systeme_actif("matieres_sobres"):
		_matieres.appliquer(monde.get_parent(), reglages["matieres"])
		for iles: Node in get_tree().get_nodes_in_group("iles_volantes"):
			adoucir_les_iles(iles)
		add_to_group(GROUPE_ILES)
	if Catalogue.systeme_actif("dome_magique"):
		var dome := Dome.new()
		dome.name = "Dome"
		dome.reglages = reglages["dome"]
		if Monde.ouvert == "":
			dome.sol = monde.get_parent().get_node("Terrain/Sol/Mesh")
		else:
			var milieu := Monde.etendue(Rect2()).get_center()
			dome.position = Vector3(milieu.x, 0.0, milieu.y)
		add_child(dome)


func _exit_tree() -> void:
	_matieres.rendre()
	_ombres_du_decor.oublier()
	if carte_des_ombres > 0:
		_dessiner_les_ombres(ProjectSettings.get_setting_with_override(REGLAGE_DES_OMBRES + "size"))
	if not _ombres_avant.is_empty():
		RenderingServer.directional_soft_shadow_filter_set_quality(_ombres_avant["douceur"])


## F1. [param id] : un choix de « ombres_au_loin » dans ambiance.json.
func choisir_les_ombres(id: String) -> void:
	ombres_choisies = id
	_regler_les_ombres(id, "choisies dans F1")


## Pose la pierre sur des îles. Elles le demandent en arrivant (iles_volantes.gd) : un
## nouveau combat remplace celles de la carte par des neuves, bien après le chargement.
func adoucir_les_iles(iles: Node) -> void:
	_matieres.adoucir_les_iles(iles._matiere, reglages["matieres"])


## Direction vers un point du ciel. Azimut : 0 = nord (-Z), 90 = est (+X).
static func direction(azimut_deg: float, hauteur_deg: float) -> Vector3:
	var a := deg_to_rad(azimut_deg)
	var h := deg_to_rad(hauteur_deg)
	return Vector3(sin(a) * cos(h), sin(h), -cos(a) * cos(h))


static func couleur(valeurs: Array) -> Color:
	return Color(valeurs[0], valeurs[1], valeurs[2])


# Commun à toute la fenêtre : rendu à la carte suivante quand celle-ci se ferme.
func _dessiner_les_ombres(cote: int) -> void:
	carte_des_ombres = cote
	RenderingServer.directional_shadow_atlas_set_size(cote,
		ProjectSettings.get_setting_with_override(REGLAGE_DES_OMBRES + "16_bits"))


func _alleger_les_ombres() -> void:
	var lumiere := get_node(soleil) as DirectionalLight3D
	_ombres_avant = {
		"carte_px": carte_des_ombres if carte_des_ombres > 0 else int(ProjectSettings.get_setting_with_override(REGLAGE_DES_OMBRES + "size")),
		"distance_m": lumiere.directional_shadow_max_distance,
		"partage": lumiere.directional_shadow_split_1,
		"douceur": int(ProjectSettings.get_setting_with_override(REGLAGE_DES_OMBRES + "soft_shadow_filter_quality")),
		"decoupes": DECOUPES.find_key(lumiere.directional_shadow_mode),
		"sans_ombre": {},
	}
	add_to_group(GROUPE_OMBRES)
	_regler_les_ombres(ombres_choisies if ombres_choisies != "" else reglages["ombres_au_loin"]["depart"], "à l'ouverture")


# Ce qu'un choix ne dit pas reste comme dans la scène.
func _regler_les_ombres(id: String, quand: String) -> void:
	var r := _ombres_avant.duplicate()
	for choix: Dictionary in reglages["ombres_au_loin"]["choix"]:
		if choix["id"] == id:
			r.merge(choix, true)
	var lumiere := get_node(soleil) as DirectionalLight3D
	lumiere.directional_shadow_max_distance = r["distance_m"]
	lumiere.directional_shadow_split_1 = r["partage"]
	lumiere.directional_shadow_mode = DECOUPES[int(r["decoupes"])]
	var coupees := _ombres_du_decor.regler((get_node(environnement) as Node).get_parent(), r["sans_ombre"])
	RenderingServer.directional_soft_shadow_filter_set_quality(int(r["douceur"]))
	_dessiner_les_ombres(int(r["carte_px"]))
	get_node("/root/Debug").noter("image", "ombres du soleil %s : %s, jusqu'à %.0f m, en %d part(s), première part %.0f m, image de %d pixels, douceur %d, décor sans ombre : %s" % [
		quand, r.get("nom", id), r["distance_m"], int(r["decoupes"]), r["distance_m"] * r["partage"], int(r["carte_px"]), int(r["douceur"]),
		"non" if r["sans_ombre"].is_empty() else "%d objets déjà, la suite à son arrivée" % coupees])


func _eclairer(e: Environment, r: Dictionary) -> void:
	var lumiere := get_node(soleil) as DirectionalLight3D
	lumiere.light_color = couleur(r["soleil"]["couleur"])
	lumiere.light_energy = r["soleil"]["energie"]
	lumiere.look_at_from_position(lumiere.global_position, lumiere.global_position
			- direction(r["soleil"]["azimut_deg"], r["soleil"]["hauteur_deg"]))

	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = couleur(r["ambiante"]["couleur"])
	e.ambient_light_energy = r["ambiante"]["energie"]

	var brouillard: Dictionary = r["brouillard"]
	e.fog_enabled = brouillard["opacite"] > 0.0
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = couleur(brouillard["couleur"])
	e.fog_depth_begin = brouillard["debut_m"]
	e.fog_depth_end = brouillard["fin_m"]
	e.fog_density = brouillard["opacite"]
	e.fog_sky_affect = 0.0

	e.glow_enabled = r["halo"]["intensite"] > 0.0
	e.glow_intensity = r["halo"]["intensite"]
	e.glow_hdr_threshold = r["halo"]["seuil"]
	e.glow_bloom = r["halo"]["diffusion"]

	var couleurs: Dictionary = r["couleurs"]
	e.adjustment_enabled = true
	e.adjustment_brightness = couleurs["luminosite"]
	e.adjustment_contrast = couleurs["contraste"]
	e.adjustment_saturation = couleurs["saturation"]


func _poser_le_ciel(e: Environment, r: Dictionary) -> void:
	var lumiere := get_node(soleil) as DirectionalLight3D
	e.sky = creer_le_ciel(r, lumiere.global_basis.z, lumiere.light_color)
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if Catalogue.systeme_actif("reflets_du_ciel"):
		_poser_les_reflets(e, r["reflet"])
	if e.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		# Sans « lumiere_spatiale », la lumière ambiante d'avant reste : la
		# couleur moyenne de l'ancien ciel, et non le noir de l'espace.
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = couleur(r["ambiante_seul"])


# Un métal pur n'a que son reflet pour se voir : sans lui il est noir. Le ciel ne bouge
# pas, Godot ne calcule donc ce reflet qu'une fois.
func _poser_les_reflets(e: Environment, r: Dictionary) -> void:
	var matiere: ShaderMaterial = e.sky.sky_material
	matiere.set_shader_parameter("reflets", true)
	for nom: String in ["haut", "horizon", "bas"]:
		var c: Array = r[nom]
		matiere.set_shader_parameter("reflet_" + nom, Vector3(c[0], c[1], c[2]) * float(r["force"]))
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# L'eau lisse pâlirait et perdrait ses fonds. Une copie : l'originale sert aux autres cartes.
	var eau := get_node(environnement).get_parent().get_node_or_null("Terrain/Eau") as MeshInstance3D
	if eau != null:  # les photos de modèles reprennent cette lumière, sans la carte
		eau.material_override = eau.material_override.duplicate()
		eau.material_override.set_shader_parameter("part_du_ciel", float(r["part_eau"]))


## Le ciel spatial. [param r] : « ciel » dans ambiance.json. [param vers_soleil] : la
## direction du soleil. Sert aussi au combat final (boss_final/decor/ciel_neant.gd).
static func creer_le_ciel(r: Dictionary, vers_soleil: Vector3, couleur_soleil: Color) -> Sky:
	var matiere := ShaderMaterial.new()
	matiere.shader = CIEL
	for nom: String in ["etoiles", "nebuleuse", "geante", "lune"]:
		matiere.set_shader_parameter(nom, load(r["images"][nom]))
	# Le ciel dessine les étoiles, sur une Voie lactée qui n'en a plus. Ailleurs, l'image d'avant.
	if Catalogue.systeme_actif("etoiles_rondes"):
		matiere.set_shader_parameter("etoiles", load(r["images"]["voie_lactee"]))
		matiere.set_shader_parameter("etoiles_rondes", true)
	var tour: Array = r["rotation_etoiles_deg"]
	matiere.set_shader_parameter("rotation_etoiles", Basis.from_euler(
			Vector3(deg_to_rad(tour[0]), deg_to_rad(tour[1]), deg_to_rad(tour[2]))))
	matiere.set_shader_parameter("fond", couleur(r["fond"]))
	matiere.set_shader_parameter("force_etoiles", r["force_etoiles"])
	matiere.set_shader_parameter("force_nebuleuse", r["force_nebuleuse"])
	for i in 3:
		matiere.set_shader_parameter("couleur_" + "abc"[i], couleur(r["couleurs_nebuleuse"][i]))
	matiere.set_shader_parameter("vers_soleil", vers_soleil)
	matiere.set_shader_parameter("couleur_soleil", couleur_soleil)

	var astres := PackedVector4Array()
	var teintes := PackedVector3Array()
	for astre: Dictionary in r["astres"]:
		var d := direction(astre["azimut_deg"], astre["hauteur_deg"])
		astres.append(Vector4(d.x, d.y, d.z, sin(deg_to_rad(astre["rayon_deg"]))))
		teintes.append(Vector3(astre["teinte"][0], astre["teinte"][1], astre["teinte"][2]))
	matiere.set_shader_parameter("astres", astres)
	matiere.set_shader_parameter("teintes", teintes)
	# L'anneau est vu presque par la tranche : son axe pointe vers le haut de
	# l'image, penché sur le côté puis un peu vers nous.
	var anneau: Dictionary = r["anneau"]
	var vers := Vector3(astres[0].x, astres[0].y, astres[0].z)
	var droite := vers.cross(Vector3.UP).normalized()
	var haut := droite.cross(vers).normalized()
	matiere.set_shader_parameter("axe_anneau", haut.rotated(vers, deg_to_rad(anneau["penche_deg"]))
			.rotated(droite, deg_to_rad(anneau["vers_nous_deg"])).normalized())
	matiere.set_shader_parameter("anneau", Vector2(anneau["de"], anneau["a"]))
	matiere.set_shader_parameter("couleur_anneau", couleur(anneau["couleur"]))

	var ciel := Sky.new()
	ciel.sky_material = matiere
	ciel.radiance_size = Sky.RADIANCE_SIZE_32
	return ciel
