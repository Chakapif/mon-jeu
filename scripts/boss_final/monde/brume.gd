extends RefCounted
## brume.gd — Fumée, brume et nuages au loin (fumee.gdshader), en grandes surfaces :
## un rideau tout autour du combat, ou une nappe à plat. Réglages, en données :
##   rideau : « rayon_m », « bas_m », « haut_m » ; nappe : « hauteur_m », « cote_m » ;
##   les deux : « tuiles », « derive », « bas » et « haut » (rouge, vert, bleu, force) ;
##   et, si l'on veut : « vide » et « plein » (fumee.gdshader), pour une brume sans trou.
## Et le ciel couvert (voute.gdshader) : « rayon_m », puis les noms de ses réglages.

const FUMEE := preload("res://scripts/boss_final/monde/fumee.gdshader")
const VOUTE := preload("res://scripts/boss_final/monde/voute.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const DERRIERE := -20  # derrière tout ce qui est transparent dans le combat


## [param rang] : 0 pour la surface la plus proche, puis 1, 2… en s'éloignant.
static func rideau(r: Dictionary, rang: int) -> MeshInstance3D:
	var tour := CylinderMesh.new()
	tour.top_radius = float(r["rayon_m"])
	tour.bottom_radius = tour.top_radius
	tour.height = float(r["haut_m"]) - float(r["bas_m"])
	tour.cap_top = false
	tour.cap_bottom = false
	tour.radial_segments = 40
	tour.rings = 0
	return _poser(tour, float(r["bas_m"]) + tour.height / 2.0, r, rang, false)


static func nappe(r: Dictionary, rang: int) -> MeshInstance3D:
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * float(r["cote_m"])
	return _poser(plan, float(r["hauteur_m"]), r, rang, true)


## Un ciel couvert, plus loin que tout le reste.
static func voute(r: Dictionary) -> MeshInstance3D:
	var boule := SphereMesh.new()
	boule.radius = float(r["rayon_m"])
	boule.height = boule.radius * 2.0
	boule.radial_segments = 48
	boule.rings = 24
	var matiere := ShaderMaterial.new()
	matiere.shader = VOUTE
	matiere.render_priority = DERRIERE - 20
	matiere.set_shader_parameter("bruit", Bruit.creer())
	for nom: String in r:
		if nom in ["horizon", "ventre", "bord", "rougeoie"]:
			matiere.set_shader_parameter(nom, Color(r[nom][0], r[nom][1], r[nom][2]))
		elif r[nom] is Array:
			matiere.set_shader_parameter(nom, Vector2(r[nom][0], r[nom][1]))
		elif nom != "rayon_m":
			matiere.set_shader_parameter(nom, r[nom])
	var visuel := MeshInstance3D.new()
	visuel.mesh = boule
	visuel.material_override = matiere
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visuel


static func _poser(forme: Mesh, hauteur: float, r: Dictionary, rang: int, a_plat: bool) -> MeshInstance3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = FUMEE
	matiere.render_priority = DERRIERE - rang
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur_bas", Color(r["bas"][0], r["bas"][1], r["bas"][2], r["bas"][3]))
	matiere.set_shader_parameter("couleur_haut", Color(r["haut"][0], r["haut"][1], r["haut"][2], r["haut"][3]))
	matiere.set_shader_parameter("tuiles", Vector2(r["tuiles"][0], r["tuiles"][1]))
	matiere.set_shader_parameter("derive", Vector2(r["derive"][0], r["derive"][1]))
	matiere.set_shader_parameter("nappe", a_plat)
	for nom in ["vide", "plein"]:
		if r.has(nom):
			matiere.set_shader_parameter(nom, r[nom])
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.material_override = matiere
	visuel.position.y = hauteur
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visuel
