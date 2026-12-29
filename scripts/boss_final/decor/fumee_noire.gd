extends MeshInstance3D
## =============================================================================
## fumee_noire.gd — La fumée qui monte du portail d'entrée, pour le trouver de loin
## =============================================================================
## Un ruban de triangles tourné vers la caméra par fumee_noire.gdshader. Il coûte moins cher
## que des particules et se voit à la même taille jusqu'en haut.
## Réglages : « fumee » de decor.json ; hauteur et rayon : ossature.json.

const Ambiance := preload("res://scripts/ambiance.gd")
const ETAGES := 60        # assez pour que le ruban ondule sans angles


func _init(hauteur: float, rayon: float) -> void:
	name = "Fumee"
	var reglages: Dictionary = ReglagesBossFinal.lire("decor")["fumee"]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for etage in ETAGES + 1:
		var v := float(etage) / ETAGES
		for u: float in [0.0, 1.0]:
			outil.set_uv(Vector2(u, v))
			outil.add_vertex(Vector3(0.0, hauteur * v, 0.0))
	mesh = outil.commit()
	# Le shader l'écarte et la fait onduler : la boîte du ruban nu ne suffit pas.
	var large := rayon * 12.0
	custom_aabb = AABB(Vector3(-large, 0.0, -large), Vector3(large * 2.0, hauteur, large * 2.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/boss_final/decor/fumee_noire.gdshader")
	matiere.set_shader_parameter("bruit", preload("res://assets/boss_final/neant/bruit.png"))
	matiere.set_shader_parameter("rayon", rayon)
	matiere.set_shader_parameter("evasement", reglages["evasement"])
	matiere.set_shader_parameter("montee", reglages["montee_m_s"])
	matiere.set_shader_parameter("noir", Color(str(reglages["noir"])))
	matiere.set_shader_parameter("argent", Color(str(reglages["argent"])))
	var soleil: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ambiance.CHEMIN_REGLAGES))["lumiere"]["soleil"]
	matiere.set_shader_parameter("vers_soleil", Ambiance.direction(soleil["azimut_deg"], soleil["hauteur_deg"]))
	material_override = matiere
