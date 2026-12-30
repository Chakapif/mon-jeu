extends RefCounted
## =============================================================================
## lieu_tombeau.gd — La salle du tombeau, à défendre
## =============================================================================
## 60 mètres de côté : x de -30 à 30, z de 0 à 60. Son mur du nord et sa porte sont dans
## lieu_salle.gd. Un balcon de chaque côté de l'entrée : on y monte par un escalier, les
## gobelins aussi, et on saute de là dans la foule.

const Macon := preload("res://scripts/mines/lieu_macon.gd")
const RAYON := preload("res://scripts/mines/lieu_rayon.gdshader")
const BANNIERE := preload("res://assets/kaykit/dungeon/Assets/gltf/banner_patternA_blue.gltf.glb")
const NOM := "Tombeau"
const HAUT := 20.0
const BORD := 29.4       # la face des murs, à l'est et à l'ouest
const FOND := 59.4       # celle du sud
const PILIERS_X := 15.0
const PILIERS_Z := [12.0, 30.0, 48.0]
const BALCON_M := 3.2    # sa hauteur
const BALCON_LARGE := 6.0
const BALCON_Z := Vector2(3.0, 20.0)
const ESCALIER_LONG := 8.0


static func batir(lieu: Node3D, macon: Macon) -> void:
	var mur: Material = lieu.matieres["mur"]
	var taille: Material = lieu.matieres["taille"]
	for cote: float in [-1.0, 1.0]:
		macon.mur(mur, Vector2(cote * (BORD + 1.2), 0.0), Vector2(cote * (BORD + 1.2), FOND + 2.4), 2.4, HAUT)
		for z: float in [2.0, 24.0, 40.0, 58.0]:
			macon.pave(taille, Vector3(cote * BORD, 0.0, z), Vector3(1.2, HAUT, 2.0))
		macon.mur(taille, Vector2(cote * BORD, 0.0), Vector2(cote * BORD, FOND), 0.5, 1.0, 8.0, false)
		_le_balcon(macon, taille, cote)
		lieu.torche(Vector3(cote * BORD, BALCON_M + 2.4, 11.0), Vector3(-cote, 0, 0), false)
		lieu.torche(Vector3(cote * BORD, 3.4, 48.0), Vector3(-cote, 0, 0), false)
		lieu.torche(Vector3(cote * 11.0, 3.4, FOND), Vector3(0, 0, -1), false)
		for z: float in PILIERS_Z:
			_un_pilier(macon, taille, Vector3(cote * PILIERS_X, 0.0, z))
			lieu.torche(Vector3(cote * (PILIERS_X - 1.1), 3.6, z), Vector3(-cote, 0, 0), false)
	macon.mur(mur, Vector2(-BORD, FOND + 1.2), Vector2(BORD, FOND + 1.2), 2.4, HAUT)
	macon.mur(taille, Vector2(-BORD, FOND), Vector2(BORD, FOND), 0.5, 1.0, 8.0, false)
	for x: float in [-22.0, -7.0, 7.0, 22.0]:
		macon.pave(taille, Vector3(x, 0.0, FOND), Vector3(2.0, HAUT, 1.2))
	for x: float in [-16.5, 0.0, 16.5]:
		macon.modele(BANNIERE, Vector3(x, 2.6, FOND - 0.1), PI, 2.6)
	_la_tombe(lieu, macon, taille)


static func _un_pilier(macon: Macon, taille: Material, pied: Vector3) -> void:
	macon.pave(taille, pied, Vector3(2.2, HAUT, 2.2))
	macon.pave(taille, pied, Vector3(2.9, 0.9, 2.9))
	macon.pave(taille, pied + Vector3.UP * 11.0, Vector3(3.2, 1.0, 3.2), false)


static func _le_balcon(macon: Macon, taille: Material, cote: float) -> void:
	var x := cote * (BORD - BALCON_LARGE / 2.0)
	var long := BALCON_Z.y - BALCON_Z.x
	macon.pave(taille, Vector3(x, 0.0, BALCON_Z.x + long / 2.0), Vector3(BALCON_LARGE, BALCON_M, long))
	macon.escalier(taille, Vector3(x, 0.0, BALCON_Z.y + ESCALIER_LONG), Vector3(0, 0, -1), ESCALIER_LONG, BALCON_M, BALCON_LARGE, 13)


# La pierre que la foule entoure, sous un rayon froid tombé d'on ne sait où. Dessus, le
# marteau de celui qui dort dedans : personne ne le lui a repris.
static func _la_tombe(lieu: Node3D, macon: Macon, taille: Material) -> void:
	var pale: Material = lieu.matieres["pale"]
	var ou: Vector3 = lieu.place("tombeau")
	macon.pave(taille, ou, Vector3(4.8, 0.3, 6.6))
	macon.pave(taille, ou, Vector3(3.8, 0.6, 5.6))
	macon.pave(pale, ou + Vector3.UP * 0.6, Vector3(2.8, 0.9, 4.6))
	macon.pave(pale, ou + Vector3.UP * 1.5, Vector3(3.3, 0.3, 5.1))
	macon.pave(pale, ou + Vector3.UP * 1.8, Vector3(2.4, 0.2, 4.2))
	macon.pave(taille, ou + Vector3(0.0, 2.0, 0.3), Vector3(0.28, 0.2, 3.0), false)
	macon.pave(taille, ou + Vector3(0.0, 2.0, -1.3), Vector3(1.5, 0.5, 0.75), false)
	for cote: float in [-1.0, 1.0]:
		var long := Vector3(cote * 1.42, 0.8, cote * 2.0)
		macon.runes(lieu.matieres["runes"], ou + long, ou + long * Vector3(1, 1, -1), 0.45, 5)
		var court := Vector3(cote * -1.2, 0.8, cote * 2.32)
		macon.runes(lieu.matieres["runes"], ou + court, ou + court * Vector3(-1, 1, 1), 0.45, 8)
	var lampe := SpotLight3D.new()
	lampe.position = ou + Vector3.UP * 19.0
	lampe.rotation.x = -PI / 2.0
	lampe.spot_range = 30.0
	lampe.spot_angle = 20.0
	lampe.spot_attenuation = 0.4
	lampe.light_color = Color(0.62, 0.78, 1.0)
	lampe.light_energy = 14.0
	lieu.add_child(lampe)
	var rayon := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 1.2
	cone.bottom_radius = 4.6
	cone.height = 19.0
	cone.cap_top = false
	cone.cap_bottom = false
	rayon.mesh = cone
	rayon.material_override = ShaderMaterial.new()
	rayon.material_override.shader = RAYON
	rayon.position = ou + Vector3.UP * 9.5
	rayon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lieu.add_child(rayon)
