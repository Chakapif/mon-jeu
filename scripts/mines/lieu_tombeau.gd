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
const CERCUEIL := preload("res://scenes/mines/decor/cercueil_des_rois.tscn")
const PILIER := preload("res://scenes/mines/decor/pilier_bleu.tscn")
const NICHE := preload("res://scenes/mines/decor/niche.tscn")
const BRASERO := preload("res://scenes/mines/decor/brasero_cage.tscn")
const AUTEL := preload("res://scenes/mines/decor/autel.tscn")
const URNES := [preload("res://scenes/mines/decor/urne_ronde.tscn"), preload("res://scenes/mines/decor/urne_carree.tscn")]
const MARTEAU := preload("res://assets/mines/decor/marteau.glb")
const BOUGIES := preload("res://assets/mines/decor/bougies.glb")
const TAPIS := preload("res://assets/mines/decor/tapis.glb")
const OSSEMENTS := preload("res://assets/mines/decor/tas_d_os.glb")
const NOM := "Tombeau"
const HAUT := 20.0
const BORD := 29.4       # la face des murs, à l'est et à l'ouest
const FOND := 59.4       # celle du sud
const PILIERS_X := 15.0
const PILIER_M := 13.0   # leur hauteur : dessus, une poutre que rien ne touche
const PILIER_FACE_M := 1.37  # du milieu d'un pilier à sa face, à hauteur de torche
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
			macon.modele(PILIER, Vector3(cote * PILIERS_X, 0.0, z))
			lieu.torche(Vector3(cote * (PILIERS_X - PILIER_FACE_M), 3.6, z), Vector3(-cote, 0, 0), false)
		macon.mur(taille, Vector2(cote * PILIERS_X, 0.0), Vector2(cote * PILIERS_X, FOND), 2.4, 1.8, PILIER_M, false)
		for z: float in [32.0, 53.0]:
			macon.modele(NICHE, Vector3(cote * (BORD - 0.25), 0.0, z), -cote * PI / 2.0)
		lieu.brasero(BRASERO, Vector3(cote * 8.0, 0.0, 2.6), false)
		for i in 2:
			macon.modele(URNES[i], Vector3(cote * (2.0 + i * 0.9), 0.0, FOND - 1.2 - i * 0.3))
		macon.modele(OSSEMENTS, Vector3(cote * 27.0, 0.0, 57.0), cote * 2.2)
	macon.mur(mur, Vector2(-BORD, FOND + 1.2), Vector2(BORD, FOND + 1.2), 2.4, HAUT)
	macon.mur(taille, Vector2(-BORD, FOND), Vector2(BORD, FOND), 0.5, 1.0, 8.0, false)
	for x: float in [-22.0, -7.0, 7.0, 22.0]:
		macon.pave(taille, Vector3(x, 0.0, FOND), Vector3(2.0, HAUT, 1.2))
	for x: float in [-16.5, 0.0, 16.5]:
		macon.modele(BANNIERE, Vector3(x, 2.6, FOND - 0.1), PI, 2.6)
	macon.modele(AUTEL, Vector3(0.0, 0.0, FOND - 1.3), PI)
	for x: float in [-0.75, 0.75]:
		macon.modele(BOUGIES, Vector3(x, 1.07, FOND - 1.3), x)
	macon.modele(TAPIS, Vector3(0.0, 0.01, 9.6))
	_la_tombe(lieu, macon)


static func _le_balcon(macon: Macon, taille: Material, cote: float) -> void:
	var x := cote * (BORD - BALCON_LARGE / 2.0)
	var long := BALCON_Z.y - BALCON_Z.x
	macon.pave(taille, Vector3(x, 0.0, BALCON_Z.x + long / 2.0), Vector3(BALCON_LARGE, BALCON_M, long))
	macon.escalier(taille, Vector3(x, 0.0, BALCON_Z.y + ESCALIER_LONG), Vector3(0, 0, -1), ESCALIER_LONG, BALCON_M, BALCON_LARGE, 13)


# Le cercueil que la foule entoure, sous un rayon froid tombé d'on ne sait où. Sa plaque d'or
# regarde la porte. Dessus, le marteau de celui qui dort dedans : personne ne le lui a repris.
static func _la_tombe(lieu: Node3D, macon: Macon) -> void:
	var ou: Vector3 = lieu.place("tombeau")
	macon.modele(CERCUEIL, ou, PI)
	macon.modele(MARTEAU, ou + Vector3(0.0, 2.58, 1.3), 0.0, 2.4).rotation.x = -PI / 2.0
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
