extends RefCounted
## =============================================================================
## sol.gd — Le sol plat et le bord du grand monde, tirés du côté de la carte
## =============================================================================
## Une seule valeur, « cote_m » de data/grand_monde/grand_monde.json, donne tout : le sol, sa
## collision, le bord (murs et voile), la bande sombre et le quadrillage du shader. Appelé par
## grand_monde.gd avant tout _ready : Terrain/Sol existe pour la longue-vue (longue_vue.gd).
##
## Le sol est une seule pièce, sans couture où buter. En simple précision, un point à 4 096 m du
## centre est juste à 0,5 mm près : rien à découper pour cela. La collision est un plan exact
## (WorldBoundaryShape3D) et non un pavé : avec Godot Physics, un pavé de 8 km donnait des contacts
## imprécis, et le héros s'enfonçait de la longueur d'accroche au sol (0,1 à 0,3 m) en se posant
## ou contre un mur (test_grand_monde.gd). Le plan est infini : les murs du bord arrêtent tout.
## Avec Jolt, ce plan serait borné (réglage world_boundary_shape_size) : à revoir si l'on change.
## Le dessin est coupé en carrés d'environ CARRE_M, pour l'éclairage et la précision : de très
## grands triangles se dessinent mal de près.

const Calques := preload("res://scripts/calques.gd")
const SHADER := preload("res://scripts/grand_monde/sol.gdshader")
const CARRE_M := 128.0
## Chaque coin est coupé d'un pan à 45°, à PAN_COIN_M du coin le long de chaque mur : dans un coin
## droit, le héros qui y court oscillait d'un pas entre les deux murs (test_grand_monde.gd).
const PAN_COIN_M := 1.0


static func construire(carte: Node3D, fiche: Dictionary) -> void:
	var cote: float = fiche["cote_m"]
	var demi := cote / 2.0
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	carte.add_child(terrain)
	var sol := StaticBody3D.new()
	sol.name = "Sol"
	sol.collision_layer = Calques.DECOR
	terrain.add_child(sol)

	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER
	matiere.set_shader_parameter("demi_cote", demi)
	matiere.set_shader_parameter("pas", float(fiche["quadrillage"]["pas_m"]))
	matiere.set_shader_parameter("largeur", float(fiche["quadrillage"]["largeur_m"]))
	var plan := PlaneMesh.new()
	plan.size = Vector2(cote, cote)
	plan.subdivide_width = maxi(roundi(cote / CARRE_M) - 1, 0)
	plan.subdivide_depth = plan.subdivide_width
	plan.material = matiere
	var dessin := MeshInstance3D.new()
	dessin.name = "Mesh"
	dessin.mesh = plan
	sol.add_child(dessin)

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = WorldBoundaryShape3D.new()  # le plan y = 0, vers le haut
	sol.add_child(collision)
	_poser_le_bord(carte, cote, fiche["bord"])


# Quatre plans exacts qui arrêtent tout, sur toute la hauteur, un pan à 45° dans chaque coin, et
# un voile visible de « hauteur_visible_m ». Des pavés de 8 km donnaient, près des coins (loin de
# leur centre), des contacts imprécis : le héros y entrait d'un pas puis en ressortait.
static func _poser_le_bord(carte: Node3D, cote: float, bord: Dictionary) -> void:
	var demi := cote / 2.0
	var visible: float = bord["hauteur_visible_m"]
	var limite := StaticBody3D.new()
	limite.name = "Limite"
	limite.collision_layer = Calques.DECOR
	carte.add_child(limite)
	var voile := StandardMaterial3D.new()
	voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	voile.cull_mode = BaseMaterial3D.CULL_DISABLED
	voile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voile.albedo_color = Color(0.62, 0.72, 0.92, 0.22)
	for cote_nom: Array in [["Nord", Vector3(0, 0, -1)], ["Sud", Vector3(0, 0, 1)], ["Ouest", Vector3(-1, 0, 0)], ["Est", Vector3(1, 0, 0)]]:
		var sens: Vector3 = cote_nom[1]
		var le_long := absf(sens.z) > 0.5  # mur nord ou sud : il court selon x
		var plan := WorldBoundaryShape3D.new()
		plan.plane = Plane(-sens, -demi)  # tourné vers le centre, à demi du centre
		var mur := CollisionShape3D.new()
		mur.name = cote_nom[0]
		mur.shape = plan
		limite.add_child(mur)
		var pan := BoxMesh.new()
		pan.size = Vector3(cote, visible, 0.1) if le_long else Vector3(0.1, visible, cote)
		pan.material = voile
		var dessin := MeshInstance3D.new()
		dessin.name = "Voile" + String(cote_nom[0])
		dessin.mesh = pan
		dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dessin.position = sens * (demi + 0.05) + Vector3(0.0, visible / 2.0, 0.0)
		limite.add_child(dessin)
	# Le pan du coin : le plan x·cx + z·cz = 2·demi - PAN_COIN_M, tourné vers le centre. Dans le
	# carré, il ne coupe que le petit triangle du coin.
	for coin: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var vers := Vector3(coin.x, 0.0, coin.y).normalized()
		var plan := WorldBoundaryShape3D.new()
		plan.plane = Plane(-vers, -(2.0 * demi - PAN_COIN_M) / sqrt(2.0))
		var forme := CollisionShape3D.new()
		forme.name = "Coin%+d%+d" % [coin.x, coin.y]
		forme.shape = plan
		limite.add_child(forme)
