extends RefCounted
## =============================================================================
## lumieres_a_ombre.gd — Une seule règle pour les lampes rondes à ombre (et leurs lueurs)
## =============================================================================
## Dans gl_compatibility, une OmniLight3D à ombre redessine à chaque image tout ce qui est dans
## sa portée, en six faces : la lampe de l'église noire coûtait à elle seule une bonne part de
## l'image, dedans comme dehors. Ici : la lampe éteinte (ombre
## comprise) quand la caméra est loin, l'ombre coupée un peu avant. Valeurs :
## scripts/bdd/data/lumieres_a_ombre.json. Une ligne au journal par lampe réglée.
##     LumieresAOmbre.regler(lampe, "église noire")

const CHEMIN := "res://scripts/bdd/data/lumieres_a_ombre.json"

static var _reglages: Dictionary = {}
## Échap > Options, « Ombres d'avant » : les lampes gardent leur ombre (reglages_image.gd).
static var comme_avant := false


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		_reglages = lu if lu is Dictionary else {"loin_m": 0.0}
	return _reglages


## Règle [param lumiere] ; [param ou] : le lieu, pour le journal.
static func regler(lumiere: Light3D, ou: String) -> void:
	var r := reglages()
	if lumiere.shadow_enabled and r.get("sans_ombre", false) and not comme_avant and not ou in r.get("gardent_leur_ombre", []):
		lumiere.shadow_enabled = false
	if lumiere is OmniLight3D and lumiere.shadow_enabled and r.get("deux_demi_spheres", false):
		(lumiere as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	var loin := float(r.get("loin_m", 0.0))
	if loin > 0.0:
		lumiere.distance_fade_enabled = true
		lumiere.distance_fade_begin = loin
		lumiere.distance_fade_length = float(r.get("fondu_m", 5.0))
		lumiere.distance_fade_shadow = minf(float(r.get("ombre_m", loin)), loin)
	var boucle := Engine.get_main_loop()
	var debug: Node = (boucle as SceneTree).root.get_node_or_null("Debug") if boucle is SceneTree else null
	if debug != null:
		debug.noter("lumieres", "%s, %s : %s, éteinte au-delà de %.0f m, ombre jusqu'à %.0f m" % [ou, lumiere.name,
			"ombre en deux demi-sphères" if lumiere.shadow_enabled and lumiere is OmniLight3D and lumiere.omni_shadow_mode == OmniLight3D.SHADOW_DUAL_PARABOLOID
			else ("ombre en six faces" if lumiere.shadow_enabled else "sans ombre"), loin, lumiere.distance_fade_shadow])
